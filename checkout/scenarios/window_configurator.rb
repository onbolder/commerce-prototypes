# Window Configurator — demonstrates the `formula` factor type.
#
# Pricing is area-based: width × height (in cm) × material rate / 10_000 gives
# price per window in CLP. Glass type adds another area-based layer. Frame color
# and installation are flat catalog charges. Ruby mirrors the JS factor engine
# via formula_eval / wc_calc_price so the server never trusts the client total.

WINDOW_LAYOUT_ICONS = {
  single: '<svg viewBox="0 0 28 28" fill="none"><rect x="6" y="4" width="16" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/></svg>',
  double: '<svg viewBox="0 0 28 28" fill="none"><rect x="4" y="4" width="9" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/><rect x="15" y="4" width="9" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/></svg>',
  triple: '<svg viewBox="0 0 28 28" fill="none"><rect x="2" y="4" width="7" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/><rect x="10.5" y="4" width="7" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/><rect x="19" y="4" width="7" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/></svg>'
}.freeze

WINDOW_OPENING_ICONS = {
  fixed: '<svg viewBox="0 0 28 28" fill="none"><rect x="4" y="4" width="20" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/></svg>',
  tilt_turn: '<svg viewBox="0 0 28 28" fill="none"><rect x="4" y="4" width="20" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/><path d="M6 22L14 6" stroke="currentColor" stroke-width="1.2" opacity="0.6"/><path d="M22 22L14 6" stroke="currentColor" stroke-width="1.2" opacity="0.6"/></svg>',
  sliding: '<svg viewBox="0 0 28 28" fill="none"><rect x="4" y="4" width="20" height="20" rx="1" stroke="currentColor" stroke-width="1.6"/><path d="M8 14H20" stroke="currentColor" stroke-width="1.2" opacity="0.6"/><path d="M20 14L16 10.5" stroke="currentColor" stroke-width="1.2" opacity="0.6"/><path d="M20 14L16 17.5" stroke="currentColor" stroke-width="1.2" opacity="0.6"/></svg>'
}.freeze

# Display text comes from locales/window_configurator.yml; ids, values, rates
# and prices don't vary by lang, so the pricing mirror below can use any language.
def window_config(lang)
  t = ->(key, vars = {}) { CheckoutI18n.lookup('window_configurator', lang, key, vars) }
  labeled = ->(opts, group) { opts.map { |o| o.merge(label: t.("#{group}.#{o[:value]}")) } }

  layouts = labeled.([
    { value: 'single', price: 0,      icon: WINDOW_LAYOUT_ICONS[:single] },
    { value: 'double', price: 35_000, icon: WINDOW_LAYOUT_ICONS[:double] },
    { value: 'triple', price: 68_000, icon: WINDOW_LAYOUT_ICONS[:triple] }
  ], 'layouts')

  openings = labeled.([
    { value: 'fixed',     price: 0,      icon: WINDOW_OPENING_ICONS[:fixed] },
    { value: 'tilt-turn', price: 45_000, icon: WINDOW_OPENING_ICONS[:tilt_turn] },
    { value: 'sliding',   price: 65_000, icon: WINDOW_OPENING_ICONS[:sliding] }
  ], 'openings')

  materials = labeled.([
    { value: 'pvc',      rate: 18_500 },
    { value: 'aluminum', rate: 24_000 },
    { value: 'wood',     rate: 42_000 }
  ], 'materials')

  glass = labeled.([
    { value: 'simple', rate: 4_200 },
    { value: 'dv',     rate: 9_800 },
    { value: 'tv',     rate: 15_600 }
  ], 'glass')

  colors = labeled.([
    { value: 'white',    price: 0,      hex: '#F2F1EE' },
    { value: 'black',    price: 28_000, hex: '#131314' },
    { value: 'wood_fin', price: 42_000, hex: '#B4864B' },
    { value: 'custom',   price: 65_000, hex: '#5C97A8' }
  ], 'colors')

  installation = labeled.([
    { value: 'none',    price: 0 },
    { value: 'basic',   price: 38_000 },
    { value: 'premium', price: 58_000 }
  ], 'installation')

  {
    title: t.('config.title'),
    showTotalsInSidebar: true,
    # The host page shows its own success-card once the order/checkout truly
    # completes; the built-in one would be redundant (free quote) or premature.
    showConfirmation: false,
    labels: t.('labels'),
    pricing: {
      locale: CheckoutI18n::NUMBER_LOCALES[lang],
      currency: 'CLP',
      baseLabel: t.('config.base_label'),
      factors: [
        # Area x material rate (cm2 / 10 000 = m2)
        { type: 'formula', expression: 'width * height * material__rate / 10000', label: t.('factors.frame') },
        # Area x glass rate
        { type: 'formula', expression: 'width * height * glass__rate / 10000', label: t.('factors.glass') },
        # Extra panes (mullions) and opening hardware, flat per window
        { type: 'catalog', field: 'layout', label: t.('factors.layout') },
        { type: 'catalog', field: 'opening', label: t.('factors.opening') },
        # Frame color surcharge (flat per window)
        { type: 'catalog', field: 'color', label: t.('factors.color') },
        { type: 'catalog', field: 'installation', label: t.('factors.installation') }
      ]
    },
    # Metadata read only by StepWizard4's live SVG preview (see public/step-wizard4.vue).
    preview: {
      widthField: 'width', heightField: 'height', unit: 'cm',
      paneCountField: 'layout', paneCountMap: { single: 1, double: 2, triple: 3 },
      frameThicknessField: 'material', frameThicknessMap: { pvc: 8, wood: 13, aluminum: 6 },
      openingField: 'opening',
      colorField: 'color',
      colorHexMap: { white: '#F2F1EE', black: '#131314', wood_fin: '#B4864B', custom: '#5C97A8' }
    },
    steps: [
      {
        id: 'dimensions',
        title: t.('steps.dimensions.title'),
        description: t.('steps.dimensions.description'),
        fields: [
          { id: 'width',  type: 'range', label: t.('steps.dimensions.width'),  min: 40, max: 300, default: 100, unit: 'cm', required: true },
          { id: 'height', type: 'range', label: t.('steps.dimensions.height'), min: 40, max: 250, default: 120, unit: 'cm', required: true }
        ]
      },
      {
        id: 'panels',
        title: t.('steps.panels.title'),
        description: t.('steps.panels.description'),
        fields: [
          { id: 'layout',  type: 'radio', layout: 'icon-cards', cols: 3, label: t.('steps.panels.layout'), required: true, options: layouts },
          { id: 'opening', type: 'radio', layout: 'icon-cards', cols: 3, label: t.('steps.panels.opening'), required: true, options: openings,
            visibleIf: { field: 'layout', notEmpty: true } }
        ]
      },
      {
        id: 'materials',
        title: t.('steps.materials.title'),
        description: t.('steps.materials.description'),
        fields: [
          { id: 'material', type: 'radio', label: t.('steps.materials.material'), required: true, options: materials },
          { id: 'glass',    type: 'radio', label: t.('steps.materials.glass'),    required: true, options: glass,
            visibleIf: { field: 'material', notEmpty: true } }
        ]
      },
      {
        id: 'finish',
        title: t.('steps.finish.title'),
        description: t.('steps.finish.description'),
        fields: [
          { id: 'color',        type: 'radio', layout: 'swatch', label: t.('steps.finish.color'), required: true, options: colors },
          { id: 'installation', type: 'radio', label: t.('steps.finish.installation'), required: true, options: installation,
            visibleIf: { field: 'color', notEmpty: true } }
        ]
      },
      {
        id: 'summary',
        title: t.('steps.summary.title'),
        description: t.('steps.summary.description'),
        type: 'summary',
        showPrice: false,
        fields: [
          { id: 'name',  type: 'text',  label: t.('steps.summary.name'),  required: true, placeholder: t.('steps.summary.name_placeholder') },
          { id: 'email', type: 'email', label: t.('steps.summary.email'), required: true, placeholder: t.('steps.summary.email_placeholder') }
        ],
        rowsLabel: t.('steps.summary.rows_label'),
        rows: %w[width height layout opening material glass color installation].map do |f|
          { label: t.("steps.summary.rows.#{f}"), field: f }
        end
      },
      {
        id: 'payment',
        title: t.('steps.payment.title'),
        description: t.('steps.payment.description'),
        type: 'summary',
        priceTitle: t.('steps.payment.price_title'),
        includes: t.('steps.payment.includes'),
        pathsLabel: t.('steps.payment.paths_label'),
        paths: [
          { id: 'quote', label: t.('steps.payment.paths.quote.label'), price: { type: 'fixed', amount: 0 },
            description: t.('steps.payment.paths.quote.description'),
            resultMessage: t.('steps.payment.paths.quote.result') },
          { id: 'deposit', label: t.('steps.payment.paths.deposit.label'), price: { type: 'total', multiplier: 0.5 },
            description: t.('steps.payment.paths.deposit.description'),
            resultMessage: t.('steps.payment.paths.deposit.result') }
        ]
      }
    ]
  }
end

WINDOW_CONFIG = window_config('en').freeze

# Ruby mirror of the JS conditionMatches / matches helpers
def wc_condition_matches?(condition, form_data)
  return true unless condition
  conditions = condition.is_a?(Array) ? condition : [condition]
  conditions.all? do |c|
    value = form_data[c[:field]]
    if c.key?(:equals)    then value == c[:equals]
    elsif c.key?(:notEquals) then value != c[:notEquals]
    elsif c[:notEmpty]    then !value.nil? && value != ''
    elsif c[:in]          then Array(c[:in]).include?(value)
    elsif c.key?(:gte)    then value.to_f >= c[:gte]
    elsif c.key?(:lte)    then value.to_f <= c[:lte]
    elsif c.key?(:gt)     then value.to_f > c[:gt]
    elsif c.key?(:lt)     then value.to_f < c[:lt]
    else true
    end
  end
end

# Safe arithmetic evaluator: substitutes identifiers, then evals only
# numeric-operator expressions. Seller-authored config only, not user input.
def wc_formula_eval(expr, ctx)
  return 0 unless expr.match?(/\A[a-zA-Z0-9_.+\-*\/()\s]+\z/)
  safe = expr.gsub(/[a-zA-Z_][a-zA-Z0-9_]*/) { |m| ctx.key?(m) ? ctx[m].to_s : '0' }
  return 0 unless safe.match?(/\A[\d.+\-*\/()\s]+\z/)
  eval(safe).to_f.round
rescue
  0
end

def wc_find_field(id)
  WINDOW_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.find { |f| f[:id] == id }
end

def wc_catalog_options(field)
  field[:options] || []
end

# Mirrors factorAmount JS — supports flat, perUnit, diff, catalog, formula, lookup.
def wc_factor_amount(factor, form_data)
  return 0 unless wc_condition_matches?(factor[:when], form_data)

  case factor[:type]
  when 'flat'
    factor[:amount]
  when 'perUnit'
    [form_data[factor[:field]].to_f - (factor[:threshold] || 0), 0].max * factor[:rate]
  when 'diff'
    (form_data[factor[:fields][0]].to_f - form_data[factor[:fields][1]].to_f).abs * factor[:rate]
  when 'catalog'
    field = wc_find_field(factor[:field])
    return 0 unless field
    value = form_data[factor[:field]]
    opt = wc_catalog_options(field).find { |o| o[:value] == value }
    opt ? (opt[:price] || 0) : 0
  when 'formula'
    ctx = {}
    # Mirrors the JS side's `typeof v === 'number' ? v : parseFloat(v) || 0`
    # -- non-numeric values (e.g. a future boolean field) fall back to 0
    # instead of raising (booleans don't respond to to_f in Ruby).
    form_data.each { |k, v| ctx[k.to_s] = v.respond_to?(:to_f) ? v.to_f : 0 }
    # Expose option numeric properties via {fieldId}__{propName}
    WINDOW_CONFIG[:steps].flat_map { |s| s[:fields] || [] }.each do |field|
      val = form_data[field[:id]]
      next if val.nil?
      opts = (field[:type] == 'catalog') ? wc_catalog_options(field) : (field[:options] || [])
      opt = opts.find { |o| o[:value] == val }
      next unless opt
      opt.each do |prop, pval|
        ctx["#{field[:id]}__#{prop}"] = pval.to_f if pval.is_a?(Numeric) && prop != :value
      end
    end
    wc_formula_eval(factor[:expression].to_s, ctx)
  when 'lookup'
    lookup_val = form_data[factor[:field]].to_f
    (factor[:ranges] || []).each do |r|
      return r[:amount] || 0 if r[:upTo].nil? || lookup_val <= r[:upTo]
    end
    0
  else
    0
  end
end

def wc_calc_price(form_data)
  pricing = WINDOW_CONFIG[:pricing]
  subtotal = pricing[:factors].sum { |f| wc_factor_amount(f, form_data) }
  { subtotal: subtotal, final_total: subtotal }
end

def wc_path_price(path_id, form_data)
  summary_step = WINDOW_CONFIG[:steps].find { |s| s[:paths] }
  path = summary_step[:paths].find { |p| p[:id] == path_id }
  return nil unless path

  prices = wc_calc_price(form_data)
  case path[:price][:type]
  when 'fixed'  then path[:price][:amount]
  when 'total'
    multiplier = path[:price][:multiplier] || 1
    (prices[:subtotal] * multiplier).round
  when 'discountedTotal' then prices[:final_total]
  else 0
  end
end

WINDOW_QUOTES = {}
register_booking_store(WINDOW_QUOTES)

class CheckoutApp < Sinatra::Base
  get '/windows' do
    erb :window_configurator, locals: { config: window_config(lang) }
  end

  post '/windows/quotes' do
    payload   = JSON.parse(request.body.read)
    # Deliberately NOT symbolized: WINDOW_CONFIG's field ids are strings
    # (matching the JS side's string keys), and wc_factor_amount's 'catalog'
    # lookups (form_data[factor[:field]]) need that same string-keyed shape
    # to actually find a value -- symbolizing here silently zeroed every
    # catalog-type factor (color, installation, layout, opening).
    form_data = payload['form_data'] || {}
    path_id   = payload['path']
    contact   = { name: form_data['name'].to_s, email: form_data['email'].to_s }
    l = CheckoutI18n::LANGS.include?(payload['lang']) ? payload['lang'] : lang

    amount = wc_path_price(path_id, form_data)
    halt 422, json(error: CheckoutI18n.lookup('window_configurator', l, 'errors.unknown_path')) unless amount
    halt 422, json(error: CheckoutI18n.lookup('window_configurator', l, 'errors.contact_required')) if contact[:name].empty? || contact[:email].empty?

    product_name = CheckoutI18n.lookup('window_configurator', l, path_id == 'deposit' ? 'order.deposit' : 'order.quote')

    line_item = { product_name: product_name, variant_sku: "window-#{path_id}", price: [amount, 0].max, units: 1 }

    order = begin
      BOLDER.create_order(shop_id: BOLDER_SHOP_ID, contact: contact, line_items: [line_item])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end

    quote_id = SecureRandom.hex(6)
    WINDOW_QUOTES[quote_id] = { order_id: order['id'], path: path_id, form_data: form_data, contact: contact }

    json(quote_id: quote_id, checkout_url: order['checkout_url'])
  end

  get '/windows/quotes/:id/status' do
    quote = WINDOW_QUOTES[params[:id]]
    halt 404, json(error: 'Unknown quote') unless quote
    order = begin
      BOLDER.get_order(quote[:order_id])
    rescue BolderClient::Error => e
      halt 502, json(error: e.message)
    end
    json(status: order['status'])
  end
end
