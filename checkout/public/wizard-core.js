// Shared schema/pricing/validation engine for the StepWizard* components
// (step-wizard3.vue, step-wizard4.vue, ...). Every wizard renders this same
// data differently, but must compute prices and visibility identically --
// that is what is mirrored server-side per scenario (e.g.
// checkout/scenarios/window_configurator.rb wc_factor_amount).
//
// Vendored from Bolder's wizard component source (real ESM
// there) -- converted to CommonJS here on purpose: vue3-sfc-loader (the
// dev-time runtime SFC compiler used by every .vue-based view in this repo)
// only parses plain .js dependencies as CJS, not ES modules -- a real
// top-level `export` throws a sourceType parse error (confirmed by spike).
// The production Vite build (checkout/wizards/) consumes this same file via
// an explicit CJS interop shim, see checkout/wizards/src/wizard-core.esm.js.
// Keep in sync with the upstream file when re-vendoring after a change there.

function defaultLabels() {
  return {
    back: 'Back',
    continueLabel: 'Continue',
    confirm: 'Confirm',
    selectPlaceholder: 'Choose an option',
    stepProgress: 'Step {current} of {total}',
    booleanTrue: 'Yes',
    booleanFalse: 'No',
    totalLabel: 'Estimated total',
    discountLabel: 'Discount',
    includesTitle: 'Includes',
    startOver: 'Start over',
    confirmedTitle: 'Confirmed',
    returnLabel: 'Done'
  };
}

function conditionMatches(condition, answers) {
  var value = answers[condition.field];
  if ('equals' in condition) return value === condition.equals;
  if ('notEquals' in condition) return value !== condition.notEquals;
  if (condition.notEmpty) return value !== null && value !== undefined && value !== '';
  if (Array.isArray(condition.in)) return condition.in.indexOf(value) !== -1;
  if ('gte' in condition) return parseFloat(value) >= condition.gte;
  if ('lte' in condition) return parseFloat(value) <= condition.lte;
  if ('gt' in condition) return parseFloat(value) > condition.gt;
  if ('lt' in condition) return parseFloat(value) < condition.lt;
  return true;
}

function matches(condition, answers) {
  if (!condition) return true;
  var conditions = Array.isArray(condition) ? condition : [condition];
  return conditions.every(function(c) { return conditionMatches(c, answers); });
}

// Safe arithmetic evaluator for formula factors. Only allows alphanumeric
// identifiers, arithmetic operators, parens, dots, and whitespace.
function formulaEval(expr, ctx) {
  if (!/^[a-zA-Z0-9_.+\-*/()\s]+$/.test(expr)) return 0;
  var keys = Object.keys(ctx);
  var vals = keys.map(function(k) { return ctx[k]; });
  try {
    return new Function(keys, 'return (' + expr + ');').apply(null, vals);
  } catch(e) { return 0; }
}

// `quantity` is reserved: consumers pass it next to the answers so conditions,
// formulas and lookup factors can read it like a field (e.g. volume tiers).
var RESERVED_FIELD_IDS = ['quantity'];

function withQuantity(answers, quantity) {
  return Object.assign({}, answers, { quantity: quantity === undefined || quantity === null ? 1 : quantity });
}

function buildInitialAnswers(steps) {
  var data = {};
  steps.forEach(function(step) {
    (step.fields || []).forEach(function(field) {
      data[field.id] = field.default !== undefined ? field.default : null;
    });
  });
  return data;
}

function allFields(config) {
  var fields = [];
  config.steps.forEach(function(step) {
    (step.fields || []).forEach(function(field) { fields.push(field); });
  });
  return fields;
}

function findField(config, id) {
  return allFields(config).find(function(field) { return field.id === id; });
}

function catalogOptions(config, field, answers) {
  if (field.groupBy && !answers[field.groupBy]) return [];
  var group = field.groupBy ? answers[field.groupBy] : null;
  var base = field.groupBy ? ((field.catalog && field.catalog[group]) || []) : (field.options || []);
  return base.concat(field.extraOptions || []);
}

function dependentSelectOptions(field, answers) {
  var parentValue = answers[field.dependsOn];
  if (!parentValue) return [];
  return (field.optionsMap && field.optionsMap[parentValue]) || [];
}

function activeSteps(config, answers) {
  return config.steps.filter(function(step) { return matches(step.visibleIf, answers); });
}

function visibleFields(step, answers) {
  return (step.fields || []).filter(function(field) { return matches(field.visibleIf, answers); });
}

function visibleRows(step, answers) {
  return (step.rows || []).filter(function(row) {
    return !row.visibleIf || matches(row.visibleIf, answers);
  });
}

function pricingFactors(config) {
  return (config.pricing && config.pricing.factors) || [];
}

// Mirrors prototypes' checkout/scenarios/*.rb *_factor_amount Ruby
// implementations -- keep both in sync when adding a factor type.
function factorAmount(config, factor, answers) {
  if (!matches(factor.when, answers)) return 0;

  if (factor.type === 'flat') return factor.amount;
  if (factor.type === 'perUnit') return Math.max((answers[factor.field] || 0) - (factor.threshold || 0), 0) * factor.rate;
  if (factor.type === 'diff') return Math.abs((answers[factor.fields[0]] || 0) - (answers[factor.fields[1]] || 0)) * factor.rate;
  if (factor.type === 'catalog') {
    var field = findField(config, factor.field);
    if (!field) return 0;
    var value = answers[factor.field];
    var opt = catalogOptions(config, field, answers).find(function(o) { return o.value === value; });
    return opt ? (opt.price || 0) : 0;
  }
  if (factor.type === 'formula') {
    var ctx = {};
    // Raw numeric form values
    Object.keys(answers).forEach(function(k) {
      var v = answers[k];
      ctx[k] = typeof v === 'number' ? v : parseFloat(v) || 0;
    });
    // Option properties via {fieldId}__{propName} convention
    allFields(config).forEach(function(field) {
      var val = answers[field.id];
      if (val === null || val === undefined) return;
      var opts = (field.type === 'catalog') ? catalogOptions(config, field, answers) : (field.options || []);
      var opt = opts.find(function(o) { return o.value === val; });
      if (!opt) return;
      Object.keys(opt).forEach(function(prop) {
        if (prop !== 'value' && typeof opt[prop] === 'number') {
          ctx[field.id + '__' + prop] = opt[prop];
        }
      });
    });
    var result = formulaEval(factor.expression, ctx);
    return Math.round(typeof result === 'number' ? result : 0);
  }
  if (factor.type === 'lookup') {
    var lookupVal = parseFloat(answers[factor.field]) || 0;
    var ranges = factor.ranges || [];
    for (var i = 0; i < ranges.length; i++) {
      if (ranges[i].upTo === undefined || lookupVal <= ranges[i].upTo) return ranges[i].amount || 0;
    }
    return 0;
  }
  return 0;
}

function subtotal(config, answers) {
  return pricingFactors(config).reduce(function(sum, factor) { return sum + factorAmount(config, factor, answers); }, 0);
}

function discountRate(config) {
  return (config.pricing && config.pricing.discountRate) || 0;
}

function discountAmount(config, answers) {
  return Math.round(subtotal(config, answers) * discountRate(config));
}

function finalTotal(config, answers) {
  return subtotal(config, answers) - discountAmount(config, answers);
}

function priceBreakdown(config, answers) {
  var labeledTotals = {};
  var labelOrder = [];
  var unlabeled = 0;

  pricingFactors(config).forEach(function(factor) {
    var amount = factorAmount(config, factor, answers);
    if (factor.label) {
      if (!(factor.label in labeledTotals)) labelOrder.push(factor.label);
      labeledTotals[factor.label] = (labeledTotals[factor.label] || 0) + amount;
    } else {
      unlabeled += amount;
    }
  });

  var rows = [];
  var baseLabel = config.pricing && config.pricing.baseLabel;
  if (baseLabel && unlabeled) rows.push({ label: baseLabel, amount: unlabeled });
  labelOrder.forEach(function(label) {
    if (labeledTotals[label]) rows.push({ label: label, amount: labeledTotals[label] });
  });
  return rows;
}

function pathPrice(config, path, answers) {
  if (path.price.type === 'fixed') return path.price.amount;
  if (path.price.type === 'total') return Math.round(subtotal(config, answers) * (path.price.multiplier || 1));
  if (path.price.type === 'discountedTotal') return Math.round(finalTotal(config, answers) * (path.price.multiplier || 1));
  return 0;
}

function renderMessage(config, template, path, answers) {
  var price = path ? pathPrice(config, path, answers) : finalTotal(config, answers);
  return template
    .replace('{{price}}', formatCurrency(config, price))
    .replace('{{total}}', formatCurrency(config, subtotal(config, answers)))
    .replace('{{discount}}', formatCurrency(config, discountAmount(config, answers)));
}

function formatCurrency(config, amount) {
  var pricing = config.pricing || {};
  return new Intl.NumberFormat(pricing.locale || 'en-US', {
    style: 'currency',
    currency: pricing.currency || 'USD',
    maximumFractionDigits: 0
  }).format(amount || 0);
}

function fieldDisplayValue(config, fieldId, answers, labels) {
  var field = findField(config, fieldId);
  var value = answers[fieldId];
  if (value === null || value === undefined || value === '') return null;
  if (!field) return String(value);

  if (field.type === 'radio' || field.type === 'select') {
    var opt = (field.options || []).find(function(o) { return o.value === value; });
    return opt ? opt.label : value;
  }
  if (field.type === 'catalog') {
    var catOpt = catalogOptions(config, field, answers).find(function(o) { return o.value === value; });
    return catOpt ? catOpt.label : value;
  }
  if (field.type === 'boolean') {
    return value ? (field.trueLabel || labels.booleanTrue) : (field.falseLabel || labels.booleanFalse);
  }
  if (field.type === 'range' || field.type === 'number') {
    return field.unit ? (value + ' ' + field.unit) : value;
  }
  return value;
}

module.exports = {
  defaultLabels: defaultLabels,
  matches: matches,
  formulaEval: formulaEval,
  RESERVED_FIELD_IDS: RESERVED_FIELD_IDS,
  withQuantity: withQuantity,
  buildInitialAnswers: buildInitialAnswers,
  allFields: allFields,
  findField: findField,
  catalogOptions: catalogOptions,
  dependentSelectOptions: dependentSelectOptions,
  activeSteps: activeSteps,
  visibleFields: visibleFields,
  visibleRows: visibleRows,
  pricingFactors: pricingFactors,
  factorAmount: factorAmount,
  subtotal: subtotal,
  discountRate: discountRate,
  discountAmount: discountAmount,
  finalTotal: finalTotal,
  priceBreakdown: priceBreakdown,
  pathPrice: pathPrice,
  renderMessage: renderMessage,
  formatCurrency: formatCurrency,
  fieldDisplayValue: fieldDisplayValue
};
