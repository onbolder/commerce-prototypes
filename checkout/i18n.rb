require 'yaml'

# Shared i18n for the checkout scenarios. English is the default.
#
# Strings live in checkout/locales/<scope>.yml (one file per scenario plus
# common.yml), each with top-level `en:` and `es:` trees. `t('tours.hero.title')`
# reads locales/tours.yml -> <lang>.hero.title; a missing `es` key falls back to `en`.
module CheckoutI18n
  LANGS = %w[en es].freeze
  DEFAULT_LANG = 'en'.freeze
  LOCALE_DIR = File.join(__dir__, 'locales').freeze
  NUMBER_LOCALES = { 'en' => 'en-US', 'es' => 'es-CL' }.freeze
  # Display-only: catalogs and orders stay in CLP (the shop currency); English
  # shows USD at this fixed rate, Spanish shows CLP.
  CLP_PER_USD = 1000

  @files = {}

  class << self
    def tree(scope)
      @files[scope] ||= YAML.load_file(File.join(LOCALE_DIR, "#{scope}.yml"))
    end

    # Subtree for one scope+language, falling back to en per key (deep merge).
    def scope_tree(scope, lang)
      en = tree(scope)['en'] || {}
      return en if lang == 'en'

      deep_merge(en, tree(scope)[lang] || {})
    end

    def lookup(scope, lang, path, vars = {})
      value = path.split('.').reduce(scope_tree(scope, lang)) { |node, k| node.is_a?(Hash) ? node[k] : nil }
      return "[#{scope}.#{path}]" if value.nil?
      return value unless value.is_a?(String)

      vars.reduce(value) { |s, (k, v)| s.gsub("%{#{k}}", v.to_s) }
    end

    private

    def deep_merge(a, b)
      a.merge(b) { |_, x, y| x.is_a?(Hash) && y.is_a?(Hash) ? deep_merge(x, y) : y }
    end
  end

  module Helpers
    # Language for this request: ?lang= (remembered in a cookie), else the
    # cookie, else English.
    def lang
      @lang ||= begin
        if CheckoutI18n::LANGS.include?(params[:lang])
          response.set_cookie('lang', value: params[:lang], path: '/', max_age: 31_536_000, same_site: :lax)
          params[:lang]
        elsif CheckoutI18n::LANGS.include?(request.cookies['lang'])
          request.cookies['lang']
        else
          CheckoutI18n::DEFAULT_LANG
        end
      end
    end

    # t('scope.dotted.path', name: 'x') replaces %{name} in the string.
    def t(key, **vars)
      scope, path = key.split('.', 2)
      CheckoutI18n.lookup(scope, lang, path, vars)
    end

    # Whole subtree for a scope, for handing to client-side code as JSON.
    def i18n_tree(scope)
      CheckoutI18n.scope_tree(scope, lang)
    end

    # BCP-47 tag for Intl.NumberFormat / toLocaleString.
    def number_locale
      CheckoutI18n::NUMBER_LOCALES[lang]
    end

    # JS defining `fmtMoney(clp)`: USD in English, CLP in Spanish.
    def money_js
      usd = lang == 'en'
      opts = { style: 'currency', currency: usd ? 'USD' : 'CLP', minimumFractionDigits: 0, maximumFractionDigits: usd ? 2 : 0 }
      "const fmtMoney = (clp) => new Intl.NumberFormat(#{number_locale.to_json}, #{opts.to_json}).format(clp / #{usd ? CheckoutI18n::CLP_PER_USD : 1});"
    end

    # Current URL with ?lang= swapped, other params kept.
    def lang_url(code)
      q = request.GET.merge('lang' => code)
      "#{request.path}?#{Rack::Utils.build_query(q)}"
    end
  end
end
