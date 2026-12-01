# Gas cylinder delivery — carousel picker with recurring delivery options.
# Eight cylinder types (four real photos + four "Ultra" black variants
# reusing the same photos with a brightness(0) CSS filter, see gas.erb),
# each a real Bolder product. Three subscription fees are created per
# product (weekly/monthly/bimonthly) so each recurring frequency maps to a
# distinct real Bolder subscription interval.

GAS_CYLINDERS = [
  { key: 'b5',   title: 'Cilindro 5k.',        slug: 'gas-cilindro-5k',        img: '/images/gas-cilindro-5k.png',  normal: 15_990, promo: 13_990 },
  { key: 'b15',  title: 'Cilindro 15k.',       slug: 'gas-cilindro-15k',       img: '/images/gas-cilindro-15k.png', normal: 28_990, promo: 26_490 },
  { key: 'b45',  title: 'Cilindro 45k.',       slug: 'gas-cilindro-45k',       img: '/images/gas-cilindro-45k.png', normal: 74_990, promo: 68_990 },
  { key: 'bgh',  title: 'Balon GH',            slug: 'gas-balon-gh',           img: '/images/gas-balon-gh.png',     normal: 32_990, promo: 29_990 },
  { key: 'b5u',  title: 'Cilindro 5k. Ultra',  slug: 'gas-cilindro-5k-ultra',  img: '/images/gas-cilindro-5k.png',  normal: 18_990, promo: 16_990, black: true },
  { key: 'b15u', title: 'Cilindro 15k. Ultra', slug: 'gas-cilindro-15k-ultra', img: '/images/gas-cilindro-15k.png', normal: 33_990, promo: 30_990, black: true },
  { key: 'b45u', title: 'Cilindro 45k. Ultra', slug: 'gas-cilindro-45k-ultra', img: '/images/gas-cilindro-45k.png', normal: 84_990, promo: 77_990, black: true },
  { key: 'bghu', title: 'Balon GH Ultra',      slug: 'gas-balon-gh-ultra',     img: '/images/gas-balon-gh.png',     normal: 37_990, promo: 34_990, black: true }
].freeze

# frequency value => Bolder payment_interval
GAS_FREQUENCY_INTERVALS = {
  'weekly'    => '1_week',
  'monthly'   => '1_month',
  'bimonthly' => '2_month'
}.freeze

# Volume discount tiers (percentage off the unit price), shared across all
# four cylinder products so a bigger one-time order is always worth more.
# Bolder's pricing only ever applies ONE of {volume discount, subscription
# fee} per line item — OrderItem#cache_prices_from in the api repo branches
# on is_subscription? before it reaches the volume-discount branch, so a
# subscription line item never gets a volume discount. The UI hides
# recurring frequency options once the chosen quantity clears the first
# tier, so price and behavior stay consistent with what Bolder charges.
GAS_VOLUME_TIERS = [
  { from: 3,  value: 5 },
  { from: 6,  value: 10 },
  { from: 10, value: 15 }
].freeze

GAS_VOLUME_DISCOUNT_NAME = 'Gas cylinders volume discount'.freeze

GAS_VOLUME_DISCOUNT_ID = begin
  existing = BOLDER.list_volume_discounts(q: GAS_VOLUME_DISCOUNT_NAME)
  items = existing.dig('_embedded', 'items') || []
  found = items.find { |vd| vd['name'] == GAS_VOLUME_DISCOUNT_NAME }
  (found || BOLDER.create_volume_discount(
    name: GAS_VOLUME_DISCOUNT_NAME,
    discount_type: 'percentage',
    tiers: GAS_VOLUME_TIERS
  ))['id']
rescue BolderClient::Error => e
  warn "[gas] volume discount seed failed: #{e.message}"
  nil
end

# Seeded at boot: { cylinder_key => { variant_id:, fee_ids: { 'weekly' => id, ... } } }
GAS_CATALOG_IDS = {}

# Bolder only lets a buyer choose their monthly renewal day when the fee
# has allow_changing_day: true, and never for weekly intervals (enforced
# API-side in SubscriptionFee#user_can_choose?) — so weekly stays fixed.
def gas_allow_changing_day?(interval)
  interval != '1_week'
end

def gas_find_or_create_fee(product_id:, variant_id:, interval:, renewal_fee:)
  allow_changing_day = gas_allow_changing_day?(interval)
  existing = BOLDER.list_subscription_fees(product_id: product_id, variant_id: variant_id)
  items = existing.dig('_embedded', 'items') || []
  fee = items.find { |f| f['payment_interval'] == interval }

  if fee
    updates = {}
    updates[:setup_fee] = renewal_fee if fee['setup_fee'].to_i != renewal_fee
    updates[:allow_changing_day] = allow_changing_day if fee['allow_changing_day'] != allow_changing_day
    fee = BOLDER.update_subscription_fee(fee['id'], updates) unless updates.empty?
    fee
  else
    BOLDER.create_subscription_fee(
      product_id: product_id,
      variant_id: variant_id,
      payment_interval: interval,
      renewal_fee: renewal_fee,
      setup_fee: renewal_fee,
      allow_changing_day: allow_changing_day
    )
  end
end

GAS_CYLINDERS.each do |cyl|
  begin
    product_attrs = {
      name: cyl[:title],
      slug: cyl[:slug],
      status: 'visible',
      has_prices_per_variant: true,
      variants: [{ option1: cyl[:title], sku: "gas-#{cyl[:key]}", regular_price: cyl[:promo] }]
    }
    product_attrs[:volume_discount_id] = GAS_VOLUME_DISCOUNT_ID if GAS_VOLUME_DISCOUNT_ID

    product = BOLDER.get_product(cyl[:slug]) || BOLDER.create_product(shop_id: BOLDER_SHOP_ID, attrs: product_attrs)

    if GAS_VOLUME_DISCOUNT_ID && product.dig('_embedded', 'volume_discount', 'id') != GAS_VOLUME_DISCOUNT_ID
      product = BOLDER.update_product(product['id'], volume_discount_id: GAS_VOLUME_DISCOUNT_ID)
    end

    variant = product.dig('_embedded', 'variants')&.first
    raise BolderClient::Error, 'no variant returned' unless variant

    fee_ids = GAS_FREQUENCY_INTERVALS.transform_values do |interval|
      gas_find_or_create_fee(
        product_id: product['id'],
        variant_id: variant['id'],
        interval: interval,
        renewal_fee: cyl[:promo]
      )['id']
    end

    GAS_CATALOG_IDS[cyl[:key]] = { variant_id: variant['id'], fee_ids: fee_ids }
    puts "[gas] #{cyl[:title]} ready (variant #{variant['id']}, fees: #{fee_ids})"
  rescue BolderClient::Error => e
    warn "[gas] #{cyl[:title]} seed failed: #{e.message}"
    GAS_CATALOG_IDS[cyl[:key]] = { variant_id: nil, fee_ids: {} }
  end
end

GAS_ORDERS = {}
register_booking_store(GAS_ORDERS)

class CheckoutApp < Sinatra::Base
  get '/gas' do
    cylinders = GAS_CYLINDERS.map do |cyl|
      ids = GAS_CATALOG_IDS[cyl[:key]] || {}
      cyl.merge(title: t("gas.cylinders.#{cyl[:key]}"), variant_id: ids[:variant_id], fee_ids: ids[:fee_ids] || {})
    end
    erb :gas, locals: { cylinders: cylinders, volume_tiers: GAS_VOLUME_TIERS }
  end

  post '/gas/orders' do
    payload  = JSON.parse(request.body.read)
    cyl_key  = payload['cylinder_key']
    frequency = payload['frequency']
    units    = payload['units'].to_i
    units    = 1 if units < 1
    contact  = payload['contact'] || {}

    cyl = GAS_CYLINDERS.find { |c| c[:key] == cyl_key }
    halt 422, json(error: t('gas.errors.unknown_cylinder')) unless cyl

    ids = GAS_CATALOG_IDS[cyl_key] || {}
    halt 422, json(error: t('gas.errors.unavailable')) unless ids[:variant_id]
    halt 422, json(error: t('gas.errors.name_email')) if contact['name'].to_s.empty? || contact['email'].to_s.empty?

    line_item = { variant_id: ids[:variant_id], units: units }
    if frequency != 'once' && (fee_id = ids.dig(:fee_ids, frequency))
      line_item[:subscription_fee_id] = fee_id
    end

    # payment_day is only accepted by the API when the line item has a
    # subscription_fee_id whose fee allows it (non-weekly intervals, see
    # gas_allow_changing_day?) — validated server-side, ignored here
    # otherwise so a stray value from the client can't 422 the whole order.
    interval = GAS_FREQUENCY_INTERVALS[frequency]
    if interval && gas_allow_changing_day?(interval) && line_item[:subscription_fee_id]
      payment_day = payload['payment_day'].to_i
      line_item[:payment_day] = payment_day if payment_day.between?(1, 28)
    end

    order = begin
      BOLDER.create_order(
        shop_id: BOLDER_SHOP_ID,
        contact: { name: contact['name'], email: contact['email'] },
        line_items: [line_item]
      )
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    order_ref = SecureRandom.hex(6)
    GAS_ORDERS[order_ref] = { order_id: order['id'], cylinder: cyl, frequency: frequency, units: units, contact: contact }

    json(order_ref: order_ref, checkout_url: order['checkout_url'])
  end

  get '/gas/orders/:id/status' do
    gas_order = GAS_ORDERS[params[:id]]
    halt 404, json(error: t('gas.errors.unknown_order')) unless gas_order

    order = begin
      BOLDER.get_order(gas_order[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    json(status: order['status'])
  end
end
