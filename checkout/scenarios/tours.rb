# Tours — the "boring" baseline. The agency's own catalog, with no Bolder
# product/variant behind it: each tour is created as a *detached* line item
# (product_name/variant_sku/price, no variant_id), since Bolder doesn't need
# to know about the agency's catalog, only about the charge. This is the
# Stripe-style "just charge an amount" integration the other scenarios
# contrast with.
# Titles/descriptions live in locales/tours.yml (items.<id>).
TOURS = [
  { id: 'patagonia', price: 480_000 },
  { id: 'banff',     price: 520_000 },
  { id: 'amalfi',    price: 640_000 },
  { id: 'serengeti', price: 890_000 },
  { id: 'kyoto',     price: 710_000 },
  { id: 'queenstown', price: 760_000 }
].freeze

# In-memory store for this demo. A real backend would persist this; Bolder
# only ever sees the order (one line item, a total, a contact) — the
# traveler manifest stays in the merchant's own system of record.
TOUR_BOOKINGS = {}
register_booking_store(TOUR_BOOKINGS)

class CheckoutApp < Sinatra::Base
  get '/tours' do
    erb :tours, locals: { tours: TOURS }
  end

  # Called once the shopper has picked a tour and filled in their contact
  # info. Creates the real Bolder order and returns its checkout_url, which
  # the frontend loads in an iframe.
  post '/bookings' do
    payload = JSON.parse(request.body.read)

    tour = TOURS.find { |t| t[:id] == payload['tour_id'] }
    halt 422, json(error: t('tours.errors.unknown_tour')) unless tour

    contact = payload['contact'] || {}
    halt 422, json(error: t('tours.errors.name_email_required')) if contact['name'].to_s.empty? || contact['email'].to_s.empty?

    order = begin
      BOLDER.create_order(
        shop_id: BOLDER_SHOP_ID,
        contact: { name: contact['name'], email: contact['email'] },
        line_items: [{
          product_name: t("tours.items.#{tour[:id]}.title"),
          variant_sku: "tour-#{tour[:id]}",
          price: tour[:price],
          units: 1
        }]
      )
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    booking_id = SecureRandom.hex(6)
    TOUR_BOOKINGS[booking_id] = { order_id: order['id'], tour: tour, contact: contact }

    json(booking_id: booking_id, checkout_url: order['checkout_url'])
  end

  # Polled by the frontend while the checkout slideout is open, so it knows
  # when to close it. A checkout that posts a message to its parent window on
  # payment success would let the frontend drop this in favor of an instant
  # event instead — see README.md.
  get '/bookings/:id/status' do
    booking = TOUR_BOOKINGS[params[:id]]
    halt 404, json(error: t('tours.errors.unknown_booking')) unless booking

    order = begin
      BOLDER.get_order(booking[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    json(status: order['status'])
  end
end
