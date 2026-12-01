# Kitchen Counter Configurator — demonstrates formula + perUnit + catalog factors.
#
# Pricing: length (cm) x material rate / 100 gives price per linear meter.
# Edge type and sink cutouts are additional charges.
#
# Display text comes from locales/kitchen_counter.yml; ids, values and prices
# don't vary by lang, so the pricing mirror below can use any language.

def kitchen_counter_config(lang)
  t = ->(key, vars = {}) { CheckoutI18n.lookup('kitchen_counter', lang, key, vars) }
  labeled = ->(opts, group) { opts.map { |o| o.merge(label: t.("#{group}.#{o[:value]}")) } }

  materials = labeled.([
    { value: 'laminate', rate: 32_000 },
    { value: 'quartz',   rate: 78_000 },
    { value: 'granite',  rate: 95_000 },
    { value: 'marble',   rate: 128_000 }
  ], 'materials')

  edges = labeled.([
    { value: 'square',    price: 0 },
    { value: 'beveled',   price: 12_000 },
    { value: 'bullnose',  price: 18_000 },
    { value: 'waterfall', price: 85_000 }
  ], 'edges')

  finishes = labeled.([
    { value: 'polished',  price: 0 },
    { value: 'honed',     price: 8_000 },
    { value: 'leathered', price: 14_000 }
  ], 'finishes')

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
        # Length (cm) x material rate / 100 = price per linear meter in CLP
        { type: 'formula', expression: 'length * material__rate / 100', label: t.('factors.material') },
        # Edge type flat surcharge
        { type: 'catalog', field: 'edge', label: t.('factors.edge') },
        # Finish type flat surcharge
        { type: 'catalog', field: 'finish', label: t.('factors.finish') },
        # Cutouts: $38 000 per cutout
        { type: 'perUnit', field: 'cutouts', rate: 38_000, label: t.('factors.cutouts') },
        # Backsplash: 15 cm strip = length x 0.15 m x material rate
        { type: 'formula', expression: 'length * material__rate * 0.15 / 100',
          label: t.('factors.backsplash'),
          when: { field: 'backsplash', equals: true } }
      ]
    },
    steps: [
      {
        id: 'material',
        title: t.('steps.material.title'),
        description: t.('steps.material.description'),
        fields: [
          { id: 'material', type: 'radio', label: t.('steps.material.material'), required: true, options: materials }
        ]
      },
      {
        id: 'dimensions',
        title: t.('steps.dimensions.title'),
        description: t.('steps.dimensions.description'),
        fields: [
          { id: 'length',  type: 'range', label: t.('steps.dimensions.length'), min: 60, max: 600, default: 200, unit: 'cm', required: true },
          { id: 'cutouts', type: 'number', label: t.('steps.dimensions.cutouts'), min: 0, max: 5, default: 1, required: true },
          { id: 'backsplash', type: 'boolean', label: t.('steps.dimensions.backsplash'), required: true,
            visibleIf: { field: 'length', gt: 0 } }
        ]
      },
      {
        id: 'finish',
        title: t.('steps.finish.title'),
        description: t.('steps.finish.description'),
        fields: [
          { id: 'edge',   type: 'radio', label: t.('steps.finish.edge'), required: true, options: edges },
          { id: 'finish', type: 'radio', label: t.('steps.finish.finish'), required: true, options: finishes,
            visibleIf: { field: 'edge', notEmpty: true } }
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
        rows: %w[material length cutouts backsplash edge finish].map do |f|
          { label: t.("steps.summary.rows.#{f}"), field: f }
        end,
        pathsLabel: t.('steps.summary.paths_label'),
        paths: [
          { id: 'quote', label: t.('steps.summary.paths.quote.label'), price: { type: 'fixed', amount: 0 },
            description: t.('steps.summary.paths.quote.description'),
            resultMessage: t.('steps.summary.paths.quote.result') },
          { id: 'full', label: t.('steps.summary.paths.full.label'), price: { type: 'total' },
            description: t.('steps.summary.paths.full.description'),
            resultMessage: t.('steps.summary.paths.full.result') }
        ]
      }
    ]
  }
end

# Language-independent: used by the pricing mirror below.
KITCHEN_COUNTER_CONFIG = kitchen_counter_config('en').freeze

# ----- Ruby pricing mirror -----

def kc_condition_matches?(condition, form_data)
  return true unless condition
  conditions = condition.is_a?(Array) ? condition : [condition]
  conditions.all? do |c|
    value = form_data[c[:field]]
    if c.key?(:equals)      then value == c[:equals]
    elsif c.key?(:notEquals) then value != c[:notEquals]
    elsif c[:notEmpty]      then !value.nil? && value != ''
    elsif c[:in]            then Array(c[:in]).include?(value)
    elsif c.key?(:gte)      then value.to_f >= c[:gte]
    elsif c.key?(:lte)      then value.to_f <= c[:lte]
    elsif c.key?(:gt)       then value.to_f > c[:gt]
    elsif c.key?(:lt)       then value.to_f < c[:lt]
    else true
    end
  end
end

def kc_formula_eval(expr, ctx)
  return 0 unless expr.match?(/\A[a-zA-Z0-9_.+\-*\/()\s]+\z/)
  safe = expr.gsub(/[a-zA-Z_][a-zA-Z0-9_]*/) { |m| ctx.key?(m) ? ctx[m].to_s : '0' }
  return 0 unless safe.match?(/\A[\d.+\-*\/()\s]+\z/)
  eval(safe).to_f.round
rescue
  0
end

def kc_find_field(id)
  KITCHEN_COUNTER_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.find { |f| f[:id] == id }
end

def kc_factor_amount(factor, form_data)
  return 0 unless kc_condition_matches?(factor[:when], form_data)

  case factor[:type]
  when 'flat'    then factor[:amount]
  when 'perUnit'
    [form_data[factor[:field]].to_f - (factor[:threshold] || 0), 0].max * factor[:rate]
  when 'catalog'
    field = kc_find_field(factor[:field])
    return 0 unless field
    value = form_data[factor[:field]]
    opt = (field[:options] || []).find { |o| o[:value] == value }
    opt ? (opt[:price] || 0) : 0
  when 'formula'
    ctx = {}
    # Mirrors the JS side's `typeof v === 'number' ? v : parseFloat(v) || 0`:
    # booleans (e.g. the backsplash field) don't respond to to_f in Ruby and
    # would otherwise raise NoMethodError -- they're not used inside formula
    # expressions anyway (only via `when: { equals: true/false }`), so 0 is
    # the correct fallback, not a crash.
    form_data.each { |k, v| ctx[k.to_s] = v.respond_to?(:to_f) ? v.to_f : 0 }
    KITCHEN_COUNTER_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.each do |field|
      val = form_data[field[:id]]
      next if val.nil?
      opts = field[:options] || []
      opt = opts.find { |o| o[:value] == val }
      next unless opt
      opt.each { |prop, pval| ctx["#{field[:id]}__#{prop}"] = pval.to_f if pval.is_a?(Numeric) && prop != :value }
    end
    kc_formula_eval(factor[:expression].to_s, ctx)
  else 0
  end
end

def kc_calc_price(form_data)
  subtotal = KITCHEN_COUNTER_CONFIG.dig(:pricing, :factors).sum { |f| kc_factor_amount(f, form_data) }
  { subtotal: subtotal, final_total: subtotal }
end

def kc_path_price(path_id, form_data)
  summary_step = KITCHEN_COUNTER_CONFIG[:steps].find { |s| s[:paths] }
  path = summary_step[:paths].find { |p| p[:id] == path_id }
  return nil unless path
  prices = kc_calc_price(form_data)
  case path[:price][:type]
  when 'fixed'           then path[:price][:amount]
  when 'total'           then (prices[:subtotal] * (path[:price][:multiplier] || 1)).round
  when 'discountedTotal' then prices[:final_total]
  else 0
  end
end

KITCHEN_COUNTER_QUOTES = {}
register_booking_store(KITCHEN_COUNTER_QUOTES)

class CheckoutApp < Sinatra::Base
  get '/counters' do
    erb :kitchen_counter, locals: { config: kitchen_counter_config(lang) }
  end

  post '/counters/quotes' do
    payload   = JSON.parse(request.body.read)
    # Deliberately NOT symbolized: KITCHEN_COUNTER_CONFIG's field ids are
    # strings, and kc_factor_amount's 'catalog'/'perUnit' lookups
    # (form_data[factor[:field]]) need that same string-keyed shape to find
    # a value -- symbolizing here silently zeroed every catalog/perUnit factor.
    form_data = payload['form_data'] || {}
    path_id   = payload['path']
    contact   = { name: form_data['name'].to_s, email: form_data['email'].to_s }

    l = CheckoutI18n::LANGS.include?(payload['lang']) ? payload['lang'] : lang

    amount = kc_path_price(path_id, form_data)
    halt 422, json(error: CheckoutI18n.lookup('kitchen_counter', l, 'errors.unknown_path')) unless amount
    halt 422, json(error: CheckoutI18n.lookup('kitchen_counter', l, 'errors.contact_required')) if contact[:name].empty? || contact[:email].empty?

    product_name = CheckoutI18n.lookup('kitchen_counter', l, path_id == 'full' ? 'order.full' : 'order.quote')
    line_item = { product_name: product_name, variant_sku: "counter-#{path_id}", price: [amount, 0].max, units: 1 }

    order = begin
      BOLDER.create_order(shop_id: BOLDER_SHOP_ID, contact: contact, line_items: [line_item])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    quote_id = SecureRandom.hex(6)
    KITCHEN_COUNTER_QUOTES[quote_id] = { order_id: order['id'], path: path_id, form_data: form_data, contact: contact }
    json(quote_id: quote_id, checkout_url: order['checkout_url'])
  end

  get '/counters/quotes/:id/status' do
    quote = KITCHEN_COUNTER_QUOTES[params[:id]]
    halt 404, json(error: 'Unknown quote') unless quote
    order = begin
      BOLDER.get_order(quote[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end
    json(status: order['status'])
  end
end
