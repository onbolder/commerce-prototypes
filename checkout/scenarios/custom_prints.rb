# Custom Prints Configurator — demonstrates formula + perUnit + lookup factors.
#
# Pricing: width × height (cm) × medium rate / 10 000 gives price per print (m²-based).
# Multiplied by quantity. Frame is a catalog charge. Quantity-tier discount via
# a lookup factor (negative amount). Ruby mirrors the full factor engine.

# Display text comes from locales/custom_prints.yml; ids, dimensions, rates
# and prices don't vary by lang, so the pricing mirror below can use any language.
PRINT_SIZES = [
  { value: 'a4',     width: 21,   height: 29.7 },
  { value: 'a3',     width: 29.7, height: 42 },
  { value: 'a2',     width: 42,   height: 59.4 },
  { value: 'a1',     width: 59.4, height: 84.1 },
  { value: 'a0',     width: 84.1, height: 118.9 },
  { value: 'custom', width: 0,    height: 0 }
].freeze

PRINT_MEDIUMS = [
  { value: 'paper',   rate: 4_200 },
  { value: 'canvas',  rate: 7_800 },
  { value: 'foam',    rate: 5_500 },
  { value: 'acrylic', rate: 18_500 }
].freeze

PRINT_FINISHES = [
  { value: 'matte', price: 0 },
  { value: 'gloss', price: 0 },
  { value: 'satin', price: 0 }
].freeze

PRINT_FRAMES = [
  { value: 'none',    price: 0 },
  { value: 'basic',   price: 4_900 },
  { value: 'wood',    price: 9_800 },
  { value: 'premium', price: 18_500 }
].freeze

def custom_prints_config(lang)
  t = ->(key, vars = {}) { CheckoutI18n.lookup('custom_prints', lang, key, vars) }
  labeled = ->(opts, group) { opts.map { |o| o.merge(label: t.("#{group}.#{o[:value]}")) } }

  {
    title: t.('config.title'),
    showTotalsInSidebar: true,
    showConfirmation: true,
    labels: t.('labels'),
    pricing: {
      locale: CheckoutI18n::NUMBER_LOCALES[lang],
      currency: 'CLP',
      baseLabel: t.('config.base_label'),
      factors: [
        # Price per unit: size area (cm²) × medium rate / 10 000 → CLP/m²
        # For preset sizes, width/height come from size__width and size__height;
        # for custom, from the custom_width / custom_height fields.
        { type: 'formula',
          expression: 'size__width * size__height * medium__rate / 10000',
          label: t.('factors.print_unit'),
          when: { field: 'size', notEquals: 'custom' } },
        { type: 'formula',
          expression: 'custom_width * custom_height * medium__rate / 10000',
          label: t.('factors.print_unit'),
          when: { field: 'size', equals: 'custom' } },
        # Multiply by quantity
        { type: 'formula',
          expression: 'size__width * size__height * medium__rate / 10000 * (quantity - 1)',
          label: t.('factors.extra_copies'),
          when: { field: 'size', notEquals: 'custom' } },
        { type: 'formula',
          expression: 'custom_width * custom_height * medium__rate / 10000 * (quantity - 1)',
          label: t.('factors.extra_copies'),
          when: { field: 'size', equals: 'custom' } },
        # Frame charge per unit
        { type: 'formula',
          expression: 'frame__price * quantity',
          label: t.('factors.frame') },
        # Quantity discount via lookup (negative amount = discount)
        { type: 'lookup', field: 'quantity', label: t.('factors.quantity_discount'),
          ranges: [
            { upTo: 4,   amount: 0 },
            { upTo: 9,   amount: -5_000 },
            { upTo: 24,  amount: -12_000 },
            { upTo: 49,  amount: -25_000 },
            { amount: -45_000 }
          ] }
      ]
    },
    steps: [
      {
        id: 'size',
        title: t.('steps.size.title'),
        description: t.('steps.size.description'),
        fields: [
          { id: 'size', type: 'radio', label: t.('steps.size.format'), required: true, options: labeled.(PRINT_SIZES, 'sizes') },
          { id: 'custom_width',  type: 'number', label: t.('steps.size.custom_width'),  required: true, placeholder: t.('steps.size.custom_width_placeholder'),
            visibleIf: { field: 'size', equals: 'custom' } },
          { id: 'custom_height', type: 'number', label: t.('steps.size.custom_height'), required: true, placeholder: t.('steps.size.custom_height_placeholder'),
            visibleIf: { field: 'size', equals: 'custom' } }
        ]
      },
      {
        id: 'medium',
        title: t.('steps.medium.title'),
        description: t.('steps.medium.description'),
        fields: [
          { id: 'medium', type: 'radio', label: t.('steps.medium.medium'), required: true, options: labeled.(PRINT_MEDIUMS, 'mediums') },
          { id: 'finish', type: 'radio', label: t.('steps.medium.finish'), required: true, options: labeled.(PRINT_FINISHES, 'finishes'),
            visibleIf: { field: 'medium', notEmpty: true } }
        ]
      },
      {
        id: 'options',
        title: t.('steps.options.title'),
        description: t.('steps.options.description'),
        fields: [
          { id: 'quantity', type: 'range', label: t.('steps.options.quantity'), min: 1, max: 50, default: 1, required: true },
          { id: 'frame',    type: 'radio', label: t.('steps.options.frame'), required: true, options: labeled.(PRINT_FRAMES, 'frames'),
            visibleIf: { field: 'quantity', gte: 1 } }
        ]
      },
      {
        id: 'summary',
        title: t.('steps.summary.title'),
        description: t.('steps.summary.description'),
        type: 'summary',
        fields: [
          { id: 'name',  type: 'text',  label: t.('steps.summary.name'),  required: true, placeholder: t.('steps.summary.name_placeholder') },
          { id: 'email', type: 'email', label: t.('steps.summary.email'), required: true, placeholder: t.('steps.summary.email_placeholder') }
        ],
        includes: t.('steps.summary.includes'),
        rowsLabel: t.('steps.summary.rows_label'),
        rows: %w[size medium finish frame quantity].map do |f|
          { label: t.("steps.summary.rows.#{f}"), field: f }
        end,
        pathsLabel: t.('steps.summary.paths_label'),
        paths: [
          { id: 'full', label: t.('steps.summary.paths.full.label'), price: { type: 'total' },
            description: t.('steps.summary.paths.full.description'),
            resultMessage: t.('steps.summary.paths.full.result') }
        ]
      }
    ]
  }
end

CUSTOM_PRINTS_CONFIG = custom_prints_config('en').freeze

# ----- Ruby pricing mirror -----

def cp_condition_matches?(condition, form_data)
  return true unless condition
  conditions = condition.is_a?(Array) ? condition : [condition]
  conditions.all? do |c|
    value = form_data[c[:field]]
    if c.key?(:equals)       then value == c[:equals]
    elsif c.key?(:notEquals) then value != c[:notEquals]
    elsif c[:notEmpty]       then !value.nil? && value != ''
    elsif c[:in]             then Array(c[:in]).include?(value)
    elsif c.key?(:gte)       then value.to_f >= c[:gte]
    elsif c.key?(:lte)       then value.to_f <= c[:lte]
    elsif c.key?(:gt)        then value.to_f > c[:gt]
    elsif c.key?(:lt)        then value.to_f < c[:lt]
    else true
    end
  end
end

def cp_formula_eval(expr, ctx)
  return 0 unless expr.match?(/\A[a-zA-Z0-9_.+\-*\/()\s]+\z/)
  safe = expr.gsub(/[a-zA-Z_][a-zA-Z0-9_]*/) { |m| ctx.key?(m) ? ctx[m].to_s : '0' }
  return 0 unless safe.match?(/\A[\d.+\-*\/()\s]+\z/)
  eval(safe).to_f.round
rescue
  0
end

def cp_find_field(id)
  CUSTOM_PRINTS_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.find { |f| f[:id] == id }
end

def cp_factor_amount(factor, form_data)
  return 0 unless cp_condition_matches?(factor[:when], form_data)

  case factor[:type]
  when 'flat'    then factor[:amount]
  when 'perUnit'
    [form_data[factor[:field]].to_f - (factor[:threshold] || 0), 0].max * factor[:rate]
  when 'catalog'
    field = cp_find_field(factor[:field])
    return 0 unless field
    value = form_data[factor[:field]]
    opt = (field[:options] || []).find { |o| o[:value] == value }
    opt ? (opt[:price] || 0) : 0
  when 'formula'
    ctx = {}
    # Mirrors the JS side's `typeof v === 'number' ? v : parseFloat(v) || 0`
    # -- non-numeric values (e.g. a future boolean field) fall back to 0
    # instead of raising (booleans don't respond to to_f in Ruby).
    form_data.each { |k, v| ctx[k.to_s] = v.respond_to?(:to_f) ? v.to_f : 0 }
    CUSTOM_PRINTS_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.each do |field|
      val = form_data[field[:id]]
      next if val.nil?
      opts = field[:options] || []
      opt = opts.find { |o| o[:value] == val }
      next unless opt
      opt.each { |prop, pval| ctx["#{field[:id]}__#{prop}"] = pval.to_f if pval.is_a?(Numeric) && prop != :value }
    end
    cp_formula_eval(factor[:expression].to_s, ctx)
  when 'lookup'
    lookup_val = form_data[factor[:field]].to_f
    (factor[:ranges] || []).each do |r|
      return r[:amount] || 0 if r[:upTo].nil? || lookup_val <= r[:upTo]
    end
    0
  else 0
  end
end

def cp_calc_price(form_data)
  subtotal = CUSTOM_PRINTS_CONFIG.dig(:pricing, :factors).sum { |f| cp_factor_amount(f, form_data) }
  { subtotal: subtotal, final_total: subtotal }
end

def cp_path_price(path_id, form_data)
  summary_step = CUSTOM_PRINTS_CONFIG[:steps].find { |s| s[:paths] }
  path = summary_step[:paths].find { |p| p[:id] == path_id }
  return nil unless path
  prices = cp_calc_price(form_data)
  case path[:price][:type]
  when 'fixed'           then path[:price][:amount]
  when 'total'           then (prices[:subtotal] * (path[:price][:multiplier] || 1)).round
  when 'discountedTotal' then prices[:final_total]
  else 0
  end
end

CUSTOM_PRINTS_ORDERS = {}
register_booking_store(CUSTOM_PRINTS_ORDERS)

class CheckoutApp < Sinatra::Base
  get '/prints' do
    erb :custom_prints, locals: { config: custom_prints_config(lang) }
  end

  post '/prints/orders' do
    payload   = JSON.parse(request.body.read)
    # Deliberately NOT symbolized: CUSTOM_PRINTS_CONFIG's field ids are
    # strings, and cp_factor_amount's 'lookup'/'formula' option lookups
    # (form_data[factor[:field]] / form_data[field[:id]]) need that same
    # string-keyed shape to find a value -- symbolizing here silently
    # broke every option-property lookup used by the formula factors.
    form_data = payload['form_data'] || {}
    path_id   = payload['path']
    contact   = { name: form_data['name'].to_s, email: form_data['email'].to_s }

    l = CheckoutI18n::LANGS.include?(payload['lang']) ? payload['lang'] : lang

    amount = cp_path_price(path_id, form_data)
    halt 422, json(error: CheckoutI18n.lookup('custom_prints', l, 'errors.unknown_path')) unless amount
    halt 422, json(error: CheckoutI18n.lookup('custom_prints', l, 'errors.contact_required')) if contact[:name].empty? || contact[:email].empty?

    qty = form_data['quantity'].to_i
    line_item = {
      product_name: CheckoutI18n.lookup('custom_prints', l, 'order.name', size: form_data['size'], qty: qty),
      variant_sku:  "print-#{form_data['size']}-#{form_data['medium']}",
      price:        [amount, 0].max,
      units:        1
    }

    order = begin
      BOLDER.create_order(shop_id: BOLDER_SHOP_ID, contact: contact, line_items: [line_item])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    order_id = SecureRandom.hex(6)
    CUSTOM_PRINTS_ORDERS[order_id] = { order_id: order['id'], path: path_id, form_data: form_data, contact: contact }
    json(order_id: order_id, checkout_url: order['checkout_url'])
  end

  get '/prints/orders/:id/status' do
    record = CUSTOM_PRINTS_ORDERS[params[:id]]
    halt 404, json(error: 'Unknown order') unless record
    order = begin
      BOLDER.get_order(record[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end
    json(status: order['status'])
  end
end
