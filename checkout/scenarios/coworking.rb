# Coworking space — two ways to access the same desks:
#
#   - a day pass: a real stock-tracked product (stock == desks available).
#   - a monthly membership: a real Bolder *subscription*. This is built
#     against a subscription_fees API that doesn't exist yet (see
#     README.md) -- being implemented in parallel. Until it lands,
#     create_subscription_fee below will fail at boot and the monthly
#     option is hidden, but the day-pass path (and the rest of the app)
#     works today.

COWORKING_DAY_PASS_SKU = 'cw-day'
COWORKING_DAY_PASS_PRICE = 8_000
COWORKING_DAY_PASS_STOCK = 12

COWORKING_MEMBERSHIP_SKU = 'cw-monthly'
COWORKING_MEMBERSHIP_PRICE = 65_000

COWORKING_EXTRAS_DEF = [
  { slug: 'locker-rental',          sku: 'cw-locker', title: 'Locker rental',          price: 5_000,  stock: 10 },
  { slug: 'standing-desk-upgrade',  sku: 'cw-desk',    title: 'Standing desk upgrade', price: 15_000, stock: 5 }
].freeze

COWORKING_SUBSCRIPTION_FEE_ID = begin
  membership_product = BOLDER.get_product('coworking-membership') || BOLDER.create_product(
    shop_id: BOLDER_SHOP_ID,
    attrs: {
      name: 'Coworking Membership',
      slug: 'coworking-membership',
      status: 'visible',
      variants: [{ option1: 'Monthly Membership', sku: COWORKING_MEMBERSHIP_SKU, regular_price: COWORKING_MEMBERSHIP_PRICE }]
    }
  )
  membership_variant = membership_product.dig('_embedded', 'variants')&.first

  existing_fees = BOLDER.list_subscription_fees(product_id: membership_product['id'], variant_id: membership_variant['id'])
  fee = existing_fees.dig('_embedded', 'items')&.first || BOLDER.create_subscription_fee(
    product_id: membership_product['id'],
    variant_id: membership_variant['id'],
    payment_interval: '1_month',
    renewal_fee: COWORKING_MEMBERSHIP_PRICE
  )
  puts '[coworking] subscription fee ready'
  fee['id']
rescue BolderClient::Error => e
  warn "[coworking] subscription_fees seeding failed, monthly membership disabled (#{e.message})"
  nil
end

def seed_coworking_catalog!
  BOLDER.get_product('coworking-day-pass') || BOLDER.create_product(
    shop_id: BOLDER_SHOP_ID,
    attrs: {
      name: 'Coworking Day Pass',
      slug: 'coworking-day-pass',
      status: 'visible',
      tracks_stock: true,
      variants: [{ option1: 'Day Pass', sku: COWORKING_DAY_PASS_SKU, regular_price: COWORKING_DAY_PASS_PRICE, online_stock: COWORKING_DAY_PASS_STOCK }]
    }
  )

  COWORKING_EXTRAS_DEF.each do |e|
    BOLDER.get_product(e[:slug]) || BOLDER.create_product(
      shop_id: BOLDER_SHOP_ID,
      attrs: {
        name: e[:title],
        slug: e[:slug],
        status: 'visible',
        tracks_stock: true,
        variants: [{ option1: e[:title], sku: e[:sku], regular_price: e[:price], online_stock: e[:stock] }]
      }
    )
  end

  puts '[coworking] catalog ready'
rescue BolderClient::Error => e
  warn "[coworking] catalog seed failed: #{e.message}"
end

seed_coworking_catalog!

def coworking_catalog
  day_pass_product = BOLDER.get_product('coworking-day-pass')
  day_pass_variant = day_pass_product&.dig('_embedded', 'variants')&.first || {}

  membership_product = BOLDER.get_product('coworking-membership')
  membership_variant = membership_product&.dig('_embedded', 'variants')&.first || {}

  extras = COWORKING_EXTRAS_DEF.map do |e|
    product = BOLDER.get_product(e[:slug])
    v = product&.dig('_embedded', 'variants')&.first || {}
    { slug: e[:slug], title: e[:title], price: v['regular_price'] || e[:price], stock: v['online_stock'] || 0, variant_id: v['id'] }
  end

  {
    day_pass: { price: day_pass_variant['regular_price'] || COWORKING_DAY_PASS_PRICE, stock: day_pass_variant['online_stock'] || 0, variant_id: day_pass_variant['id'] },
    membership: { price: membership_variant['regular_price'] || COWORKING_MEMBERSHIP_PRICE, variant_id: membership_variant['id'], available: !COWORKING_SUBSCRIPTION_FEE_ID.nil? },
    extras: extras
  }
end

COWORKING_BOOKINGS = {}
register_booking_store(COWORKING_BOOKINGS)

class CheckoutApp < Sinatra::Base
  get '/coworking' do
    erb :coworking, locals: coworking_catalog
  rescue BolderClient::Error => e
    halt 502, t('coworking.errors.api_unreachable', message: e.message)
  end

  post '/coworking/bookings' do
    payload = JSON.parse(request.body.read)
    catalog = coworking_catalog

    contact = payload['contact'] || {}
    halt 422, json(error: t('coworking.errors.name_email_required')) if contact['name'].to_s.empty? || contact['email'].to_s.empty?

    plan_item = case payload['plan']
    when 'day'
      { variant_id: catalog[:day_pass][:variant_id], units: 1 }
    when 'monthly'
      halt 422, json(error: t('coworking.errors.monthly_unavailable')) unless catalog[:membership][:available]
      { variant_id: catalog[:membership][:variant_id], subscription_fee_id: COWORKING_SUBSCRIPTION_FEE_ID, units: 1 }
    else
      halt 422, json(error: t('coworking.errors.unknown_plan'))
    end

    extra_ids = Array(payload['extra_variant_ids'])
    extras = catalog[:extras].select { |e| extra_ids.include?(e[:variant_id]) }
    line_items = [plan_item] + extras.map { |e| { variant_id: e[:variant_id], units: 1 } }

    order = begin
      BOLDER.create_order(
        shop_id: BOLDER_SHOP_ID,
        contact: { name: contact['name'], email: contact['email'] },
        line_items: line_items
      )
    rescue BolderClient::Error => e
      halt 422, json(error: e.message)
    end

    booking_id = SecureRandom.hex(6)
    COWORKING_BOOKINGS[booking_id] = { order_id: order['id'], plan: payload['plan'], extras: extras, contact: contact }

    json(booking_id: booking_id, checkout_url: order['checkout_url'])
  end

  get '/coworking/bookings/:id/status' do
    booking = COWORKING_BOOKINGS[params[:id]]
    halt 404, json(error: t('coworking.errors.unknown_booking')) unless booking

    order = begin
      BOLDER.get_order(booking[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    json(status: order['status'])
  end
end
