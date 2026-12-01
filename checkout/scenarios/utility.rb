# Utility bill — the account-lookup-and-pay flow is intentionally the
# "boring" case (look up a balance, charge it, detached line item, no
# different from Stripe). What makes it interesting is the second path:
# switching plans pulls in a real catalog product (the new plan), real
# stocked extras (router rental, static IP), and a real, automatically
# evaluated Bolder promotion -- none of that needs subscriptions, so it's
# fully real today.

UTILITY_ACCOUNTS = {
  '1001-AA' => { name: 'Jane Smith',  plan: 'Fiber 200',  balance_due: 28_990 },
  '1002-BB' => { name: 'Carlos Pena', plan: 'Fiber 500',  balance_due: 34_990 },
  '1003-CC' => { name: 'Mei Lin',     plan: 'Fiber 1000', balance_due: 41_990 }
}.freeze

UTILITY_PLANS_DEF = [
  { slug: 'plan-fiber-200',  sku: 'ut-plan-200',  title: 'Fiber 200',  price: 28_990 },
  { slug: 'plan-fiber-500',  sku: 'ut-plan-500',  title: 'Fiber 500',  price: 34_990 },
  { slug: 'plan-fiber-1000', sku: 'ut-plan-1000', title: 'Fiber 1000', price: 41_990 }
].freeze

UTILITY_EXTRAS_DEF = [
  { slug: 'router-rental', sku: 'ut-router',     title: 'Router rental',     price: 9_990, stock: 20 },
  { slug: 'static-ip',     sku: 'ut-static-ip',  title: 'Static IP address', price: 4_990, stock: 5 }
].freeze

UTILITY_SWITCH_PROMO_NAME = 'SWITCH10'

def seed_utility_catalog!
  UTILITY_PLANS_DEF.each do |p|
    BOLDER.get_product(p[:slug]) || BOLDER.create_product(
      shop_id: BOLDER_SHOP_ID,
      attrs: { name: p[:title], slug: p[:slug], status: 'visible', variants: [{ option1: p[:title], sku: p[:sku], regular_price: p[:price] }] }
    )
  end

  UTILITY_EXTRAS_DEF.each do |e|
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

  existing = BOLDER.list_promotions(shop_id: BOLDER_SHOP_ID, q: UTILITY_SWITCH_PROMO_NAME)
  if (existing['total_items'] || 0).zero?
    # Automatic (no code) so it applies via the order's normal promo
    # evaluation (POST /v2/orders has no field to submit a promo code
    # today) -- scoped to roughly this scenario's order totals via
    # price_range so it doesn't leak into the other demos on this shop.
    BOLDER.create_promotion(
      shop_id: BOLDER_SHOP_ID,
      attrs: {
        name: UTILITY_SWITCH_PROMO_NAME,
        status: 'active',
        discount_type: 'percentage',
        discount: '10',
        activation_mode: 'auto',
        price_range_from: 20_000,
        price_range_to: 300_000
      }
    )
  end

  puts '[utility] catalog ready'
rescue BolderClient::Error => e
  warn "[utility] catalog seed failed: #{e.message}"
end

seed_utility_catalog!

def utility_catalog
  plans = UTILITY_PLANS_DEF.map do |p|
    product = BOLDER.get_product(p[:slug])
    v = product&.dig('_embedded', 'variants')&.first || {}
    { slug: p[:slug], title: p[:title], price: v['regular_price'] || p[:price], variant_id: v['id'] }
  end

  extras = UTILITY_EXTRAS_DEF.map do |e|
    product = BOLDER.get_product(e[:slug])
    v = product&.dig('_embedded', 'variants')&.first || {}
    { slug: e[:slug], title: t("utility.extras.#{e[:slug]}"), price: v['regular_price'] || e[:price], stock: v['online_stock'] || 0, variant_id: v['id'] }
  end

  { plans: plans, extras: extras }
end

UTILITY_BOOKINGS = {}
register_booking_store(UTILITY_BOOKINGS)

class CheckoutApp < Sinatra::Base
  get '/utility' do
    erb :utility
  end

  get '/utility/accounts/:number' do
    account = UTILITY_ACCOUNTS[params[:number]]
    halt 404, json(error: t('utility.errors.no_account')) unless account

    json(account: account.merge(account_number: params[:number]), catalog: utility_catalog)
  end

  post '/utility/bookings' do
    payload = JSON.parse(request.body.read)

    account_number = payload['account_number']
    account = UTILITY_ACCOUNTS[account_number]
    halt 422, json(error: t('utility.errors.unknown_account')) unless account

    contact = payload['contact'] || {}
    halt 422, json(error: t('utility.errors.name_email')) if contact['name'].to_s.empty? || contact['email'].to_s.empty?

    bill_item = {
      product_name: t('utility.bill_item', account: account_number),
      variant_sku: "bill-#{account_number}",
      price: account[:balance_due],
      units: 1
    }

    line_items = case payload['action']
    when 'pay'
      [bill_item]
    when 'switch'
      catalog = utility_catalog
      plan = catalog[:plans].find { |p| p[:variant_id] == payload['plan_variant_id'] }
      halt 422, json(error: t('utility.errors.unknown_plan')) unless plan

      extra_ids = Array(payload['extra_variant_ids'])
      extras = catalog[:extras].select { |e| extra_ids.include?(e[:variant_id]) }

      [bill_item, { variant_id: plan[:variant_id], units: 1 }] + extras.map { |e| { variant_id: e[:variant_id], units: 1 } }
    else
      halt 422, json(error: t('utility.errors.unknown_action'))
    end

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
    UTILITY_BOOKINGS[booking_id] = { order_id: order['id'], account_number: account_number, action: payload['action'], contact: contact }

    json(booking_id: booking_id, checkout_url: order['checkout_url'])
  end

  get '/utility/bookings/:id/status' do
    booking = UTILITY_BOOKINGS[params[:id]]
    halt 404, json(error: t('utility.errors.unknown_booking')) unless booking

    order = begin
      BOLDER.get_order(booking[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    json(status: order['status'])
  end
end
