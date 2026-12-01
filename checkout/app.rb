require 'sinatra/base'
require 'dotenv/load'
require 'net/http'
require 'json'
require 'securerandom'
require_relative 'i18n'

# A multi-scenario reference integration for headless checkout against
# Bolder's V2 API. Each scenario in scenarios/*.rb plays the role of a
# different kind of merchant backend (a tour agency, a conference
# organizer, a coworking space, a utility company) and shows a different
# facet of what Bolder's API can do beyond "just charge an amount":
#
#   - tours       — the boring baseline: detached line items, no catalog.
#   - conference  — real stock-tracked products/variants, multi-item orders.
#   - coworking   — real stock (day pass) + real subscriptions (membership).
#   - utility     — account lookup + plan swap + real automatic promotions.
#
# The Bolder personal access token (PAT) never reaches the browser — only
# this server holds it and uses it to call Bolder on the shopper's behalf.
#
# See README.md for how to mint a PAT and configure .env.
#
# Mounted as CheckoutApp (Sinatra::Base) under /checkout by the top-level
# config.ru — routes below are defined unprefixed and get /checkout for
# free from the Rack mount, so nothing here needs path changes.

BOLDER_API_BASE     = ENV.fetch('BOLDER_API_BASE', 'https://api.onbolder.com/v2')
BOLDER_ACCESS_TOKEN = ENV.fetch('BOLDER_ACCESS_TOKEN')
BOLDER_SHOP_ID      = ENV.fetch('BOLDER_SHOP_ID', 'test')

# Optional: if set, the webhook endpoint requires HTTP Basic auth with these
# credentials, matching the `auth: { type: "basic", ... }` block passed when
# creating the webhook subscription (see README.md). Leave both unset to
# skip auth — fine for local testing, not for anything internet-reachable.
WEBHOOK_BASIC_AUTH_USER = ENV['WEBHOOK_BASIC_AUTH_USER']
WEBHOOK_BASIC_AUTH_PASS = ENV['WEBHOOK_BASIC_AUTH_PASS']

class BolderClient
  Error = Class.new(StandardError)
  NotFound = Class.new(Error)

  def initialize(base_url:, access_token:)
    @base_url = base_url
    @access_token = access_token
  end

  # Creates a real catalog product. `attrs` follows the V2 ProductInput
  # shape: name, tracks_stock, variant_options, variants: [{ sku, option1,
  # regular_price, online_stock, ... }], etc.
  def create_product(shop_id:, attrs:)
    post('/products', attrs.merge(shop_id: shop_id))
  end

  # Looks up a product by slug or numeric id. Returns nil on 404 instead
  # of raising, so seed code reads as a plain find_or_create.
  def get_product(slug_or_id)
    get("/products/#{slug_or_id}")
  rescue NotFound
    nil
  end

  def update_product(product_id, attrs)
    put("/products/#{product_id}", attrs)
  end

  def list_volume_discounts(q:)
    get("/volume_discounts?q=#{URI.encode_www_form_component(q)}")
  end

  def create_volume_discount(attrs)
    post('/volume_discounts', attrs)
  end

  def create_subscription_fee(product_id:, variant_id:, payment_interval:, renewal_fee:, setup_fee: 0, allow_changing_day: false)
    post('/subscription_fees',
         product_id: product_id, variant_id: variant_id,
         payment_interval: payment_interval, renewal_fee: renewal_fee, setup_fee: setup_fee,
         allow_changing_day: allow_changing_day)
  end

  def update_subscription_fee(fee_id, attrs)
    put("/subscription_fees/#{fee_id}", attrs)
  end

  def list_subscription_fees(product_id:, variant_id: nil)
    query = { product_id: product_id, variant_id: variant_id }.compact
    get("/subscription_fees?#{URI.encode_www_form(query)}")
  end

  def list_promotions(shop_id:, q:)
    get("/promotions?shop_id=#{shop_id}&q=#{URI.encode_www_form_component(q)}")
  end

  def create_promotion(shop_id:, attrs:)
    post('/promotions', attrs.merge(shop_id: shop_id))
  end

  # line_items may mix linked items ({ variant_id:, units: }, optionally
  # with subscription_fee_id) and detached items ({ product_name:,
  # variant_sku:, price:, units: }). `policies` maps to the order's
  # _policies flags (allow_no_stock, decrement_stock, etc).
  def create_order(shop_id:, line_items:, contact: nil, policies: nil, partial_payment_offered: nil, partial_payment_due_on: nil)
    body = { shop_id: shop_id, line_items: line_items }
    body[:contact] = contact if contact
    body[:_policies] = policies if policies
    body[:partial_payment_offered] = true if partial_payment_offered
    body[:partial_payment_due_on] = partial_payment_due_on if partial_payment_due_on
    post('/orders', body)
  end

  def list_products(shop_id:, collection: nil, per_page: 1)
    query = { shop_id: shop_id, per_page: per_page }
    query[:collections] = collection if collection
    get("/products?#{URI.encode_www_form(query)}")
  end

  def get_order(order_id)
    get("/orders/#{order_id}")
  end

  def update_order(order_id, attrs)
    put("/orders/#{order_id}", attrs)
  end

  private

  def post(path, body) = request(Net::HTTP::Post, path, body)
  def put(path, body) = request(Net::HTTP::Put, path, body)
  def get(path) = request(Net::HTTP::Get, path)

  def request(klass, path, body = nil)
    uri = URI("#{@base_url}#{path}")
    req = klass.new(uri)
    req['Authorization'] = "Bearer #{@access_token}"
    req['Content-Type'] = 'application/json'
    req.body = body.to_json if body

    res = begin
      Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https') { |http| http.request(req) }
    rescue SystemCallError, SocketError, Timeout::Error => e
      raise Error, "Could not reach Bolder API at #{@base_url}: #{e.message}"
    end

    payload = begin
      JSON.parse(res.body)
    rescue JSON::ParserError
      {}
    end

    raise NotFound, "#{res.code}: #{payload['message'] || res.body}" if res.is_a?(Net::HTTPNotFound)
    raise Error, "#{res.code}: #{payload['message'] || res.body}" unless res.is_a?(Net::HTTPSuccess)

    payload
  end
end

BOLDER = BolderClient.new(base_url: BOLDER_API_BASE, access_token: BOLDER_ACCESS_TOKEN)

# Lets each scenario register its own in-memory booking store so the
# shared webhook handler below can route a closed order back to whichever
# scenario created it, without scenarios touching the webhook route
# directly. `on_closed` (optional) lets a scenario react to closure, e.g.
# coworking flips local membership state.
SCENARIOS = []

def register_booking_store(store, &on_closed)
  SCENARIOS << { store: store, on_closed: on_closed }
end

# Sinatra::Base infers :root/:views/:public_folder from the file where it's
# first subclassed (this one) via caller-location detection in the
# `inherited` hook, so this resolves to checkout/views and checkout/public
# even though it's require_relative'd from the top-level app.rb. Scenario
# files below reopen this same class for their routes.
class CheckoutApp < Sinatra::Base
  helpers CheckoutI18n::Helpers

  helpers do
    def json(payload)
      content_type :json
      payload.to_json
    end
  end

  get '/' do
    erb :index
  end

  # Bolder calls this server-to-server when a subscribed event fires — see
  # README.md for how to create the subscription. Two things happen here:
  #
  # 1. Activation handshake: when a webhook is first created (or reactivated),
  #    Bolder sends a verification request carrying an X-Hook-Ping header and
  #    expects the exact same value echoed back as X-Hook-Pong. No body to
  #    parse in that case.
  # 2. Real event delivery: a JSON body holding the order (the resource the
  #    `orders.updated.closed` topic fires for). We find which scenario's
  #    booking store owns this order and update it there.
  post '/webhooks/bolder/orders' do
    if WEBHOOK_BASIC_AUTH_USER
      creds = Rack::Auth::Basic::Request.new(request.env)
      unless creds.provided? && creds.credentials == [WEBHOOK_BASIC_AUTH_USER, WEBHOOK_BASIC_AUTH_PASS]
        headers 'WWW-Authenticate' => 'Basic realm="webhook"'
        halt 401
      end
    end

    if (ping = request.env['HTTP_X_HOOK_PING'])
      headers 'X-Hook-Pong' => ping
      halt 200
    end

    order = JSON.parse(request.body.read)

    scenario = SCENARIOS.find { |s| s[:store].any? { |_, b| b[:order_id] == order['id'] } }
    if scenario
      booking_id, booking = scenario[:store].find { |_, b| b[:order_id] == order['id'] }
      booking[:status] = order['status']
      scenario[:on_closed]&.call(booking_id, booking, order) if order['status'] == 'closed'
      puts "[webhook] booking #{booking_id} (order #{order['code']}) -> #{order['status']}"
    else
      puts "[webhook] received event for unknown order #{order['id']} (#{order['code']})"
    end

    status 200
  end
end

require_relative 'scenarios/tours'
require_relative 'scenarios/conference'
require_relative 'scenarios/coworking'
require_relative 'scenarios/utility'
require_relative 'scenarios/gas'
require_relative 'scenarios/window_configurator'
require_relative 'scenarios/kitchen_counter'
require_relative 'scenarios/custom_prints'
