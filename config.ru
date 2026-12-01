require_relative 'checkout/app'

map('/checkout') { run CheckoutApp }
map('/') { run ->(_) { [302, { 'Location' => '/checkout/tours' }, []] } }
