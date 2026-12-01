# Conference tickets — unlike tours, this catalog lives in Bolder for
# real: pass tiers are variants of a single stock-tracked product, and
# extras are separate stock-tracked products. Orders use linked
# (variant_id) line items, so Bolder decrements real inventory and can
# reject a sale once a tier sells out (the default _policies.allow_no_stock
# is false) — exactly the logistics a Stripe-style "just charge an amount"
# integration can't show.

CONFERENCE_PASS_TIERS = [
  { sku: 'cf-general', label: 'General',  price: 45_000,  stock: 50 },
  { sku: 'cf-vip',      label: 'VIP',      price: 120_000, stock: 15 },
  { sku: 'cf-sponsor',  label: 'Sponsor',  price: 350_000, stock: 5 }
].freeze

CONFERENCE_EXTRAS_DEF = [
  { slug: 'workshop-seat',     sku: 'cf-workshop', title: 'Hands-on workshop seat', price: 25_000, stock: 8 },
  { slug: 'conference-dinner', sku: 'cf-dinner',   title: 'Speaker dinner',         price: 18_000, stock: 30 },
  { slug: 'conference-tshirt', sku: 'cf-tshirt',   title: 'Conference t-shirt',     price: 12_000, stock: 40 }
].freeze

def seed_conference_catalog!
  BOLDER.get_product('conference-pass') || BOLDER.create_product(
    shop_id: BOLDER_SHOP_ID,
    attrs: {
      name: 'Conference Pass',
      slug: 'conference-pass',
      status: 'visible',
      tracks_stock: true,
      deliverable: false,
      has_prices_per_variant: true,
      variant_options: { option1: 'Pass type' },
      variants: CONFERENCE_PASS_TIERS.map { |t| { title: t[:label], sku: t[:sku], option1: t[:label], regular_price: t[:price], online_stock: t[:stock] } }
    }
  )

  CONFERENCE_EXTRAS_DEF.each do |e|
    BOLDER.get_product(e[:slug]) || BOLDER.create_product(
      shop_id: BOLDER_SHOP_ID,
      attrs: {
        name: e[:title],
        slug: e[:slug],
        status: 'visible',
        tracks_stock: true,
        deliverable: false,
        variants: [{ option1: e[:title], sku: e[:sku], regular_price: e[:price], online_stock: e[:stock] }]
      }
    )
  end

  puts '[conference] catalog ready'
rescue BolderClient::Error => e
  warn "[conference] catalog seed failed: #{e.message}"
end

seed_conference_catalog!

# Builds the live view of the catalog (current stock) by re-fetching each
# product, so the booking page always reflects real, current inventory.
def conference_catalog
  pass_product = BOLDER.get_product('conference-pass')
  pass_variants = pass_product&.dig('_embedded', 'variants') || []

  tiers = CONFERENCE_PASS_TIERS.map do |t|
    v = pass_variants.find { |va| va['sku'] == t[:sku] } || {}
    { sku: t[:sku], label: t[:label], price: v['regular_price'] || t[:price], stock: v['online_stock'] || 0, variant_id: v['id'] }
  end

  extras = CONFERENCE_EXTRAS_DEF.map do |e|
    product = BOLDER.get_product(e[:slug])
    v = product&.dig('_embedded', 'variants')&.first || {}
    { slug: e[:slug], title: e[:title], price: v['regular_price'] || e[:price], stock: v['online_stock'] || 0, variant_id: v['id'] }
  end

  { tiers: tiers, extras: extras }
end

CONFERENCE_BOOKINGS = {}
register_booking_store(CONFERENCE_BOOKINGS)

class CheckoutApp < Sinatra::Base
  get '/conference' do
    erb :conference, locals: conference_catalog
  rescue BolderClient::Error => e
    halt 502, t('conference.errors.api_unreachable', message: e.message)
  end

  post '/conference/bookings' do
    payload = JSON.parse(request.body.read)
    catalog = conference_catalog

    # Bolder's order API only knows "N units of this variant" -- it has no
    # concept of a named attendee per seat. So each pass carries its own
    # attendees list, validated here and kept only in CONFERENCE_BOOKINGS;
    # Bolder itself only ever sees the aggregate `units` per line item.
    passes_payload = Array(payload['passes'])
    halt 422, json(error: t('conference.errors.no_passes')) if passes_payload.empty?

    passes = passes_payload.map do |p|
      tier = catalog[:tiers].find { |t| t[:variant_id] == p['variant_id'] }
      halt 422, json(error: t('conference.errors.unknown_pass')) unless tier

      units = p['units'].to_i
      label = t("conference.tiers.#{tier[:sku]}.label")
      halt 422, json(error: t('conference.errors.min_units', label: label)) if units < 1

      attendees = Array(p['attendees']).map { |a| { 'name' => a['name'].to_s.strip, 'email' => a['email'].to_s.strip } }
      if attendees.size != units
        key = units == 1 ? 'one' : 'other'
        halt 422, json(error: t("conference.errors.attendee_count_#{key}", label: label, units: units, got: attendees.size))
      end
      if attendees.any? { |a| a['name'].empty? || a['email'].empty? }
        halt 422, json(error: t('conference.errors.attendee_required'))
      end

      { tier: tier, units: units, attendees: attendees }
    end

    extra_ids = Array(payload['extra_variant_ids'])
    extras = catalog[:extras].select { |e| extra_ids.include?(e[:variant_id]) }

    # No separate "your details" step in this flow -- the first attendee
    # entered is the order's contact/buyer.
    buyer = passes.first[:attendees].first

    line_items = passes.map { |p| { variant_id: p[:tier][:variant_id], units: p[:units] } } +
                 extras.map { |e| { variant_id: e[:variant_id], units: 1 } }

    order = begin
      BOLDER.create_order(
        shop_id: BOLDER_SHOP_ID,
        contact: { name: buyer['name'], email: buyer['email'] },
        line_items: line_items
      )
    rescue BolderClient::Error => e
      # Most commonly a 422 because a tier/extra just sold out between page
      # load and submit — surface Bolder's own message instead of a raw 502.
      halt 422, json(error: e.message)
    end

    booking_id = SecureRandom.hex(6)
    CONFERENCE_BOOKINGS[booking_id] = { order_id: order['id'], passes: passes, extras: extras, contact: buyer }

    json(booking_id: booking_id, checkout_url: order['checkout_url'])
  end

  get '/conference/bookings/:id/status' do
    booking = CONFERENCE_BOOKINGS[params[:id]]
    halt 404, json(error: t('conference.errors.unknown_booking')) unless booking

    order = begin
      BOLDER.get_order(booking[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    json(status: order['status'])
  end
end
