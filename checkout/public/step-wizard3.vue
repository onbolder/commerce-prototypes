<template>
  <div class="wizard-wrapper">
    <div class="wizard-container">
      <div class="wizard-main">
        <div class="wizard-content-wrapper">
          <transition name="step-slide" mode="out-in">
            <div v-if="!confirmed" :key="currentStep.id" class="wizard-content-container">
              <div class="wizard-content-header">
                <h1>{{ currentStep.title }}</h1>
                <h2 v-if="currentStep.description">{{ currentStep.description }}</h2>
              </div>

              <div class="wizard-content-body">
                <transition-group name="field-toggle" tag="div">
                  <div v-for="field in visibleFields(currentStep)" :key="field.id" class="form-group">
                    <label v-if="field.label" class="form-label">{{ field.label }}</label>

                    <div v-if="field.type === 'radio'">
                      <!-- icon-cards grid layout -->
                      <div
                        v-if="field.layout === 'icon-cards' || field.layout === 'icon-cards-wide'"
                        :class="['icon-cards-grid', { 'is-wide': field.layout === 'icon-cards-wide' }, field.cols ? 'cols-' + field.cols : 'cols-4']"
                      >
                        <button
                          v-for="opt in field.options"
                          :key="opt.value"
                          type="button"
                          class="icon-card"
                          :class="{ selected: answers[field.id] === opt.value }"
                          @click="setField(field.id, opt.value)"
                        >
                          <span class="icon-card-check">
                            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M20 6 9 17l-4-4"/></svg>
                          </span>
                          <span class="icon-card-icon" v-html="opt.icon"></span>
                          <span class="icon-card-label">{{ opt.label }}</span>
                        </button>
                      </div>

                      <!-- icon-cards slider layout -->
                      <div v-else-if="field.layout === 'icon-cards-slider'" class="icon-cards-slider">
                        <button
                          v-for="opt in field.options"
                          :key="opt.value"
                          type="button"
                          class="icon-card"
                          :class="{ selected: answers[field.id] === opt.value }"
                          @click="setField(field.id, opt.value)"
                        >
                          <span class="icon-card-check">
                            <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M20 6 9 17l-4-4"/></svg>
                          </span>
                          <span class="icon-card-icon" v-html="opt.icon"></span>
                          <span class="icon-card-label">{{ opt.label }}</span>
                        </button>
                      </div>

                      <!-- default text-card layout -->
                      <div v-else class="option-cards">
                        <div
                          v-for="opt in field.options"
                          :key="opt.value"
                          class="option-card"
                          :class="{ selected: answers[field.id] === opt.value }"
                          @click="setField(field.id, opt.value)"
                        >
                          <div class="option-row">
                            <span class="option-name">{{ opt.label }}</span>
                          </div>
                          <div v-if="opt.description" class="option-description">{{ opt.description }}</div>
                        </div>
                      </div>
                    </div>

                    <div v-else-if="field.type === 'catalog'" class="option-cards">
                      <div
                        v-for="opt in catalogOptions(field)"
                        :key="opt.value"
                        class="option-card"
                        :class="{ selected: answers[field.id] === opt.value, unavailable: opt.disabled }"
                        @click="!opt.disabled && setField(field.id, opt.value)"
                      >
                        <div class="option-row">
                          <span class="option-name">{{ opt.label }}</span>
                          <span class="option-price">{{ formatCurrency(opt.price) }}</span>
                        </div>
                        <div v-if="opt.description || opt.badge" class="option-description">
                          {{ opt.description }}
                          <span v-if="opt.badge" class="option-badge"> · {{ opt.badge }}</span>
                        </div>
                      </div>
                    </div>

                    <div v-else-if="field.type === 'range'" class="range-field">
                      <input
                        type="range"
                        :min="field.min"
                        :max="field.max"
                        v-model.number="answers[field.id]"
                        class="range-input"
                      />
                      <div class="range-value">{{ answers[field.id] }}{{ field.unit ? ' ' + field.unit : '' }}</div>
                    </div>

                    <div v-else-if="field.type === 'number'">
                      <input type="number" class="form-input" v-model.number="answers[field.id]" />
                    </div>

                    <div v-else-if="field.type === 'text' || field.type === 'email'">
                      <input :type="field.type" class="form-input" v-model="answers[field.id]" :placeholder="field.placeholder || ''" />
                    </div>

                    <div v-else-if="field.type === 'textarea'">
                      <textarea class="form-input form-textarea" rows="4" v-model="answers[field.id]" :placeholder="field.placeholder || ''"></textarea>
                    </div>

                    <div v-else-if="field.type === 'select'">
                      <select class="form-select" v-model.number="answers[field.id]" @change="onFieldChange(field.id)">
                        <option :value="null" disabled>{{ labels.selectPlaceholder }}</option>
                        <option v-for="opt in field.options" :key="opt.value" :value="opt.value">{{ opt.label }}</option>
                      </select>
                    </div>

                    <div v-else-if="field.type === 'dependentSelect'">
                      <select class="form-select" v-model="answers[field.id]" :disabled="!answers[field.dependsOn]">
                        <option :value="null" disabled>{{ labels.selectPlaceholder }}</option>
                        <option v-for="opt in dependentSelectOptions(field)" :key="opt" :value="opt">{{ opt }}</option>
                      </select>
                    </div>

                    <div v-else-if="field.type === 'boolean'" class="option-cards option-cards-row">
                      <div class="option-card" :class="{ selected: answers[field.id] === true }" @click="setField(field.id, true)">
                        <span class="option-name">{{ field.trueLabel || labels.booleanTrue }}</span>
                      </div>
                      <div class="option-card" :class="{ selected: answers[field.id] === false }" @click="setField(field.id, false)">
                        <span class="option-name">{{ field.falseLabel || labels.booleanFalse }}</span>
                      </div>
                    </div>
                  </div>
                </transition-group>

                <div v-if="currentStep.type === 'summary'" class="summary-step">
                  <template v-if="currentStep.rows && currentStep.rows.length">
                    <label v-if="currentStep.rowsLabel" class="form-label">{{ currentStep.rowsLabel }}</label>
                    <div class="summary-info-card">
                      <div v-for="row in visibleRows(currentStep)" :key="row.field" class="summary-info-row">
                        <span>{{ row.label }}</span>
                        <span>{{ fieldDisplayValue(row.field) || '—' }}</span>
                      </div>
                    </div>
                  </template>

                  <div v-if="pricingFactors.length && currentStep.showPrice !== false" class="summary-price-block">
                    <div class="summary-price-main">
                      <p v-if="currentStep.priceTitle" class="summary-price-title">{{ currentStep.priceTitle }}</p>
                      <div v-if="discountAmount" class="summary-price-original">{{ formatCurrency(subtotal) }}</div>
                      <div class="summary-price-final">
                        {{ formatCurrency(finalTotal) }}
                        <span v-if="discountAmount" class="summary-price-badge">&minus;{{ Math.round(discountRate * 100) }}%</span>
                      </div>
                    </div>

                    <div v-if="currentStep.includes && currentStep.includes.length" class="summary-includes">
                      <p class="summary-includes-title">{{ currentStep.includesTitle || labels.includesTitle }}</p>
                      <ul class="summary-includes-list">
                        <li v-for="item in currentStep.includes" :key="item">{{ item }}</li>
                      </ul>
                    </div>
                  </div>

                  <template v-if="currentStep.paths && currentStep.paths.length">
                    <label v-if="currentStep.pathsLabel" class="form-label">{{ currentStep.pathsLabel }}</label>
                    <div class="option-cards">
                      <div
                        v-for="path in currentStep.paths"
                        :key="path.id"
                        class="option-card summary-path-card"
                        :class="{ selected: selectedPathId === path.id }"
                        @click="selectedPathId = path.id"
                      >
                        <div class="option-row">
                          <span class="option-name">{{ path.label }}</span>
                          <span class="option-price">{{ formatCurrency(pathPrice(path)) }}</span>
                        </div>
                        <div v-if="path.description" class="option-description">{{ path.description }}</div>
                      </div>
                    </div>
                  </template>
                </div>
              </div>
            </div>

            <div v-else class="wizard-content-container">
              <div class="result-container">
                <div class="result-success">
                  <div class="result-icon success-icon">
                    <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#4caf50" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg>
                  </div>
                  <div class="result-title">{{ (currentStep.confirmation && currentStep.confirmation.title) || labels.confirmedTitle }}</div>
                  <div v-if="confirmationMessage" class="result-message">{{ confirmationMessage }}</div>

                  <div v-if="currentStep.confirmation && currentStep.confirmation.timeline" class="confirmation-timeline">
                    <div v-for="(item, index) in currentStep.confirmation.timeline" :key="index" class="confirmation-timeline-row">
                      <div class="confirmation-timeline-index">{{ index + 1 }}</div>
                      <div class="confirmation-timeline-content">
                        <div class="confirmation-timeline-label">{{ item.label }}</div>
                        <div class="confirmation-timeline-time">{{ item.time }}</div>
                      </div>
                    </div>
                  </div>

                  <p v-if="currentStep.confirmation && currentStep.confirmation.note" class="confirmation-note">
                    {{ currentStep.confirmation.note }}
                  </p>

                  <div class="result-actions">
                    <a v-if="config.returnUrl" :href="config.returnUrl" class="wizard-button primary">{{ labels.returnLabel }}</a>
                    <button class="link-button" @click="startOver">{{ labels.startOver }}</button>
                  </div>
                </div>
              </div>
            </div>
          </transition>

          <div v-if="!confirmed" class="button-row shown">
            <button class="wizard-button secondary" @click="prevStep" :disabled="stepIndex === 0">
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M19 12H5M12 19l-7-7 7-7" /></svg>
              <span>{{ labels.back }}</span>
            </button>

            <button
              v-if="!isLastStep"
              class="wizard-button primary"
              @click="nextStep"
              :disabled="!canProceed"
            >
              <span>{{ labels.continueLabel }}</span>
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 12h14M12 5l7 7-7 7" /></svg>
            </button>

            <button
              v-else-if="hasPaths"
              class="wizard-button primary"
              @click="finishWizard(selectedPath)"
              :disabled="!selectedPathId || !canProceed"
            >
              <span>{{ labels.confirm }}</span>
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 12h14M12 5l7 7-7 7" /></svg>
            </button>

            <button
              v-else
              class="wizard-button primary"
              @click="finishWizard(null)"
              :disabled="!canProceed"
            >
              <span>{{ labels.confirm }}</span>
              <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M5 12h14M12 5l7 7-7 7" /></svg>
            </button>
          </div>
        </div>
      </div>

      <div class="wizard-side" :class="{ collapsed: confirmed }">
        <div class="sidebar-bg-gradient"></div>

        <div class="sidebar-content custom-scrollbar">
          <div class="sidebar-header">
            <div class="side-title">{{ config.title || config.name }}</div>
            <div class="side-description">{{ stepProgressText }}</div>
          </div>

          <div class="steps-list">
            <div
              v-for="(step, index) in activeSteps"
              :key="step.id"
              class="step-item"
              :class="{ active: index === stepIndex, completed: index < stepIndex }"
              @click="index < stepIndex && goToStep(index)"
            >
              <div class="step-indicator">
                <svg v-if="index < stepIndex" xmlns="http://www.w3.org/2000/svg" width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M18 7 10 17l-4-4"></path></svg>
                <span v-else>{{ index + 1 }}</span>
              </div>
              <div class="step-content">
                <div class="step-title">{{ step.title }}</div>
                <div v-if="stepSummary(index)" class="step-description">{{ stepSummary(index) }}</div>
              </div>
            </div>
          </div>

          <div v-if="showTotalsInSidebar && pricingFactors.length" class="sidebar-footer">
            <div v-if="priceBreakdown.length || (currentStep.type === 'summary' && discountAmount)" class="price-breakdown">
              <div v-for="row in priceBreakdown" :key="row.label" class="price-row">
                <span>{{ row.label }}</span>
                <span>{{ formatCurrency(row.amount) }}</span>
              </div>
              <div v-if="currentStep.type === 'summary' && discountAmount" class="price-row price-discount-row">
                <span>{{ labels.discountLabel }}</span>
                <span>&minus; {{ formatCurrency(discountAmount) }}</span>
              </div>
            </div>

            <div class="total-row">
              <span class="total-label">{{ labels.totalLabel }}</span>
              <span class="total-amount">{{ formatCurrency(currentStep.type === 'summary' ? finalTotal : subtotal) }}</span>
            </div>
          </div>
        </div>
      </div>
    </div>
  </div>
</template>

<script>
import {
  withQuantity, defaultLabels, matches, buildInitialAnswers, allFields, findField,
  catalogOptions, dependentSelectOptions, activeSteps, visibleFields, visibleRows,
  pricingFactors, factorAmount, subtotal, discountRate, discountAmount, finalTotal,
  priceBreakdown, pathPrice, renderMessage, formatCurrency, fieldDisplayValue
} from './wizard-core.js';

function floorOptions() {
  var options = [];
  for (var i = 3; i >= 1; i--) options.push({ value: -i, label: 'Subterráneo ' + i });
  options.push({ value: 0, label: 'Nivel calle' });
  for (var j = 1; j <= 30; j++) options.push({ value: j, label: 'Piso ' + j });
  return options;
}

// Example config: EV charger installation quote wizard.
function defaultConfig() {
  return {
    title: 'Cargadores EV',
    showTotalsInSidebar: false,
    // The EV example hands off to an external payment step after the wizard
    // finishes -- the host listens for the `confirm` event and redirects,
    // so the wizard's own built-in confirmation screen is not needed here.
    showConfirmation: false,
    labels: {
      back: 'Atrás',
      continueLabel: 'Continuar',
      confirm: 'Confirmar',
      selectPlaceholder: 'Elige una opción',
      stepProgress: 'Paso {current} de {total}',
      booleanTrue: 'Sí',
      booleanFalse: 'No',
      totalLabel: 'Total estimado',
      discountLabel: 'Descuento',
      includesTitle: 'Incluye:',
      startOver: 'Empezar de nuevo',
      confirmedTitle: 'Cotización confirmada'
    },
    pricing: {
      locale: 'es-CL',
      currency: 'CLP',
      discountRate: 0.10,
      baseLabel: 'Instalación',
      factors: [
        { type: 'flat', amount: 318000 },
        { type: 'perUnit', field: 'distance', threshold: 5, rate: 8900 },
        { type: 'diff', fields: ['floorLive', 'floorParking'], rate: 22000, when: { field: 'locationType', equals: 'building' } },
        { type: 'flat', amount: 45000, when: [{ field: 'locationType', equals: 'building' }, { field: 'visitorParking', equals: false }] },
        { type: 'catalog', field: 'selectedModel', label: 'Cargador' }
      ]
    },
    steps: [
      {
        id: 'location',
        title: 'Ubicación',
        description: '¿Dónde instalarás tu cargador?',
        fields: [
          {
            id: 'locationType', type: 'radio', required: true,
            options: [
              { value: 'house', label: 'Casa', description: 'Instalación en tu propia vivienda' },
              { value: 'building', label: 'Edificio', description: 'Instalación en un departamento' }
            ]
          },
          {
            id: 'floorLive', type: 'number', label: '¿En qué piso vives?', required: true,
            visibleIf: { field: 'locationType', equals: 'building' }
          },
          {
            id: 'floorParking', type: 'select', label: '¿En qué piso está tu estacionamiento?', required: true,
            visibleIf: { field: 'locationType', equals: 'building' },
            options: floorOptions()
          },
          {
            id: 'visitorParking', type: 'boolean', label: '¿Tu edificio tiene estacionamiento de visitas?', required: true,
            visibleIf: { field: 'locationType', equals: 'building' }
          }
        ]
      },
      {
        id: 'charger',
        title: 'Cargador',
        description: 'Cuéntanos qué necesitas instalar',
        fields: [
          {
            id: 'category', type: 'radio', label: '¿Qué tipo de cargador quieres instalar?', required: true,
            options: [
              { value: 'portable', label: 'Portátil', description: 'Usa un cable de carga, se puede transportar' },
              { value: 'wallbox', label: 'Wallbox', description: 'Se instala fijo en la pared, mayor potencia' }
            ]
          },
          {
            id: 'selectedModel', type: 'catalog', label: 'Elige tu modelo', required: true, groupBy: 'category',
            visibleIf: { field: 'category', notEmpty: true },
            catalog: {
              portable: [
                { value: 'workersbee', label: 'Workersbee 2.2kW a 7kW', description: 'Cable tipo 2 · portátil', price: 251261, badge: 'Sin stock', disabled: true },
                { value: 'voltix', label: 'Voltix 3.6kW a 11kW', description: 'Cable tipo 2 · portátil', price: 329900, badge: '4 unidades' }
              ],
              wallbox: [
                { value: 'mono7', label: 'Mono 7', description: '7.4 kW monofásico', price: 489000 },
                { value: 'trifase22', label: 'Trifase 22', description: '22 kW trifásico', price: 749000 }
              ]
            },
            extraOptions: [
              { value: 'own', label: 'Ya tengo mi cargador', description: 'Solo instalación, sin costo de cargador', price: 0 }
            ]
          },
          {
            id: 'distance', type: 'range', label: '¿A qué distancia está el estacionamiento del tablero eléctrico principal?',
            min: 5, max: 60, default: 10, unit: 'm', required: true,
            visibleIf: { field: 'selectedModel', notEmpty: true }
          }
        ]
      },
      {
        id: 'quote',
        title: 'Confirmar',
        description: 'Revisa tu cotización y elige cómo avanzar',
        type: 'summary',
        showPrice: false,
        fields: [
          { id: 'name', type: 'text', label: 'Nombre completo', required: true, placeholder: 'Tu nombre' },
          { id: 'email', type: 'email', label: 'Correo electrónico', required: true, placeholder: 'tu@email.com' }
        ],
        rowsLabel: 'Resumen de tu cotización',
        rows: [
          { label: 'Ubicación', field: 'locationType' },
          { label: 'Distancia al tablero', field: 'distance' },
          { label: 'Cargador', field: 'selectedModel' }
        ]
      },
      {
        id: 'payment',
        title: 'Pago',
        description: 'Elige cómo quieres avanzar',
        type: 'summary',
        priceTitle: 'Total cotización',
        includes: ['Materiales', 'Mano de obra', 'Trámite ante la SEC', 'Visita técnica'],
        pathsLabel: '¿Cómo te gustaría pagar?',
        paths: [
          {
            id: 'visit', label: 'Solo visita técnica por ahora', price: { type: 'fixed', amount: 9990 },
            description: 'Acreditable al valor final. Visita de un profesional certificado SEC, confirmación en terreno y plan de instalación.',
            resultMessage: 'Reservaste tu visita técnica por {{price}}, acreditable al valor final. Te contactaremos con la próxima fecha disponible.'
          },
          {
            id: 'full', label: 'Pago completo con descuento', price: { type: 'discountedTotal' },
            description: 'Prioridad en la agenda, visita técnica sin costo adicional, y devolución del 100% si hay un impedimento técnico.',
            resultMessage: 'Pagaste {{price}} con descuento. Tu instalación quedó agendada con prioridad.'
          }
        ],
        confirmation: {
          timeline: [
            { label: 'Pago y agenda de la visita', time: 'El mismo día' },
            { label: 'Visita técnica para confirmar distancia y canalización', time: 'Fecha agendada' },
            { label: 'Compra de materiales', time: '2 a 3 días hábiles' },
            { label: 'Instalación del cargador', time: '2 días hábiles' }
          ],
          note: 'Compra protegida: si en la visita técnica se detecta un impedimento para instalar, se devuelve el 100% de lo pagado.'
        }
      }
    ]
  };
}

export default {
  name: 'StepWizard3',
  props: {
    config: {
      type: Object,
      default: defaultConfig
    },
    // Units of this product; readable as `quantity` in conditions, formulas and lookups.
    quantity: { type: Number, default: 1 }
  },
  emits: ['confirm'],
  data: function() {
    return {
      stepIndex: 0,
      answers: buildInitialAnswers(this.config.steps),
      selectedPathId: null,
      confirmed: false
    };
  },
  watch: {
    activeSteps: function(newSteps) {
      if (this.stepIndex >= newSteps.length) this.stepIndex = newSteps.length - 1;
    }
  },
  computed: {
    context: function() { return withQuantity(this.answers, this.quantity); },
    labels: function() {
      return Object.assign({}, defaultLabels(), this.config.labels || {});
    },
    activeSteps: function() {
      return activeSteps(this.config, this.context);
    },
    currentStep: function() {
      return this.activeSteps[this.stepIndex];
    },
    stepProgressText: function() {
      return this.labels.stepProgress
        .replace('{current}', this.stepIndex + 1)
        .replace('{total}', this.activeSteps.length);
    },
    pricingFactors: function() {
      return pricingFactors(this.config);
    },
    showTotalsInSidebar: function() {
      return this.config.showTotalsInSidebar !== false;
    },
    hasPaths: function() {
      return !!(this.currentStep.paths && this.currentStep.paths.length);
    },
    isLastStep: function() {
      return this.stepIndex === this.activeSteps.length - 1;
    },
    showConfirmation: function() {
      return this.config.showConfirmation !== false;
    },
    discountRate: function() {
      return discountRate(this.config);
    },
    canProceed: function() {
      var self = this;
      return this.visibleFields(this.currentStep).every(function(field) {
        if (!field.required) return true;
        var value = self.answers[field.id];
        return value !== null && value !== undefined && value !== '';
      });
    },
    subtotal: function() {
      return subtotal(this.config, this.context);
    },
    discountAmount: function() {
      return discountAmount(this.config, this.context);
    },
    finalTotal: function() {
      return finalTotal(this.config, this.context);
    },
    priceBreakdown: function() {
      return priceBreakdown(this.config, this.context);
    },
    selectedPath: function() {
      var self = this;
      if (!this.currentStep.paths) return null;
      return this.currentStep.paths.find(function(p) { return p.id === self.selectedPathId; });
    },
    confirmationMessage: function() {
      var template = (this.selectedPath && this.selectedPath.resultMessage) ||
        (this.currentStep.confirmation && this.currentStep.confirmation.message);
      return template ? this.renderMessage(template, this.selectedPath) : '';
    }
  },
  methods: {
    allFields: function() {
      return allFields(this.config);
    },
    findField: function(id) {
      return findField(this.config, id);
    },
    visibleFields: function(step) {
      return visibleFields(step, this.context);
    },
    catalogOptions: function(field) {
      return catalogOptions(this.config, field, this.context);
    },
    setField: function(id, value) {
      this.answers[id] = value;
      this.onFieldChange(id);
    },
    onFieldChange: function(id) {
      var self = this;
      this.allFields().forEach(function(field) {
        if (field.type === 'catalog' && field.groupBy === id) self.answers[field.id] = null;
        if (field.type === 'dependentSelect' && field.dependsOn === id) self.answers[field.id] = null;
      });
    },
    dependentSelectOptions: function(field) {
      return dependentSelectOptions(field, this.context);
    },
    fieldDisplayValue: function(fieldId) {
      return fieldDisplayValue(this.config, fieldId, this.answers, this.labels);
    },
    factorAmount: function(factor) {
      return factorAmount(this.config, factor, this.context);
    },
    pathPrice: function(path) {
      return pathPrice(this.config, path, this.context);
    },
    renderMessage: function(template, path) {
      return renderMessage(this.config, template, path, this.context);
    },
    formatCurrency: function(amount) {
      return formatCurrency(this.config, amount);
    },
    visibleRows: function(step) {
      return visibleRows(step, this.context);
    },
    nextStep: function() {
      if (!this.canProceed) return;
      if (this.stepIndex < this.activeSteps.length - 1) this.stepIndex++;
    },
    prevStep: function() {
      if (this.stepIndex > 0) this.stepIndex--;
    },
    goToStep: function(index) {
      this.stepIndex = index;
    },
    stepSummary: function(index) {
      var self = this;
      var step = this.activeSteps[index];
      if (step.type === 'summary') return '';
      var parts = this.visibleFields(step)
        .map(function(field) { return self.fieldDisplayValue(field.id); })
        .filter(function(value) { return value !== null; });
      return parts.join(' · ');
    },
    finishWizard: function(path) {
      var payload = { answers: this.answers, quantity: this.quantity };
      if (path) {
        payload.pathId = path.id;
        payload.path = path;
        payload.price = this.pathPrice(path);
      }
      this.$emit('confirm', payload);
      // Skip our own confirmed screen when a real payment follows (host
      // opens Bolder checkout) -- only show it for free/no-path finishes.
      if (this.showConfirmation && (!path || payload.price === 0)) this.confirmed = true;
    },
    startOver: function() {
      this.stepIndex = 0;
      this.answers = buildInitialAnswers(this.config.steps);
      this.selectedPathId = null;
      this.confirmed = false;
    }
  }
};
</script>

<style scoped>
* {
  box-sizing: border-box;
}

.wizard-wrapper {
  font-family: 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', system-ui, sans-serif;
  display: flex;
  align-items: center;
  justify-content: center;
}

.wizard-container {
  display: flex;
  gap: 0;
  max-width: 960px;
  width: 100%;
  background: white;
  border-radius: 24px;
  box-shadow: 0 20px 60px rgba(0, 0, 0, 0.15);
  background: #fafafa;
}

.wizard-main {
  flex: 1;
  padding: 48px;
  display: flex;
  flex-direction: column;
  position: relative;
}

@media (max-width: 600px) {
  .wizard-main {
    padding: 32px;
  }
}

.wizard-content-wrapper {
  position: relative;
  flex: 1;
  display: flex;
  flex-direction: column;
  justify-content: space-between;
}

.wizard-content-header {
  margin-bottom: 32px;
}

.wizard-content-header h1 {
  font-size: 16px;
  font-weight: 500;
  color: #999;
  letter-spacing: -0.015em;
  margin: 0;
}

.wizard-content-header h2 {
  margin-top: 2px;
  font-size: 16px;
  font-weight: 500;
  color: #1a1a1a;
  letter-spacing: -0.015em;
}

.form-group {
  width: 100%;
  margin-bottom: 20px;
}

.form-label {
  display: block;
  font-size: 12px;
  font-weight: 500;
  color: #525157;
  margin-bottom: 7px;
}

.form-select,
.form-input {
  box-sizing: border-box;
  width: 100%;
  line-height: 1;
  height: 42px;
  padding: 0 16px;
  border-radius: 10px;
  font-size: 13px;
  transition: all 0.2s ease;
  background: white;
  border: none;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.2) 0px 1px 3px -1px, rgba(27, 32, 35, 0.05) 0px 0px 0px 1px;
}

.form-textarea {
  height: auto;
  min-height: 96px;
  padding: 12px 16px;
  line-height: 1.4;
  font-family: inherit;
  resize: vertical;
}

.form-select {
  -webkit-appearance: none;
  appearance: none;
  padding-right: 36px;
  background-image: url("data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='42' height='12'><path d='M14,4 L18,8 L22,4' stroke='%23aaaaaa' stroke-width='1' fill='none' /></svg>");
  background-repeat: no-repeat;
  background-position: right center;
}

.form-select:hover,
.form-input:hover {
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.4) 0px 1px 3px -1px, rgba(27, 32, 35, 0.2) 0px 0px 0px 1px;
  background-color: #fafafa;
}

.form-select:focus,
.form-input:focus {
  outline: none;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 1) 0px 1px 3px -1px, rgba(27, 32, 35, 0.5) 0px 0px 0px 1px;
  background-color: #fff;
}

.range-field {
  padding-top: 4px;
}

.range-input {
  width: 100%;
  accent-color: #2a2a2a;
}

.range-value {
  margin-top: 8px;
  font-size: 14px;
  font-weight: 500;
  color: #2a2a2a;
}

.option-cards {
  display: flex;
  flex-direction: column;
  gap: 12px;
}

.option-cards-row {
  flex-direction: row;
}

.option-card {
  padding: 16px 18px;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.2) 0px 1px 3px -1px, rgba(27, 32, 35, 0.05) 0px 0px 0px 1px;
  border-radius: 12px;
  cursor: pointer;
  transition: all 0.2s ease;
  flex: 1;
}

.option-card:hover {
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.4) 0px 1px 3px -1px, rgba(27, 32, 35, 0.2) 0px 0px 0px 1px;
  background: #f9f9f9;
}

.option-card.selected {
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.4) 0px 1px 3px -1px, rgba(27, 32, 35, 0.2) 0px 0px 0px 1px;
  background: #2a2a2a;
}

.option-card.unavailable {
  opacity: 0.5;
  cursor: not-allowed;
}

.option-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 12px;
}

.option-name,
.option-price {
  font-size: 14px;
  font-weight: 500;
  color: #2a2a2a;
}

.option-description {
  font-size: 13px;
  color: #666;
  margin-top: 4px;
  line-height: 1.3;
}

.selected .option-name,
.selected .option-price {
  color: white;
}

.selected .option-description {
  color: rgba(255, 255, 255, 0.8);
}

.option-badge {
  font-size: 12px;
  color: #999;
  font-weight: 600;
}

.selected .option-badge {
  color: rgba(255, 255, 255, 0.8);
}

.summary-info-card {
  background: white;
  border-radius: 12px;
  padding: 2px 18px;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.2) 0px 1px 3px -1px, rgba(27, 32, 35, 0.05) 0px 0px 0px 1px;
  margin-bottom: 20px;
}

.summary-info-row {
  display: flex;
  justify-content: space-between;
  font-size: 13px;
  color: #666;
  padding: 12px 0;
}

.summary-info-row + .summary-info-row {
  border-top: 1px solid #f0f0f0;
}

.summary-price-block {
  display: grid;
  grid-template-columns: 1fr 1fr;
  justify-content: space-between;
  align-items: flex-start;
  gap: 24px;
  margin-bottom: 32px;
}

.summary-price-main {
  height: 100%;
  display: flex;
  flex-direction: column;
}

.summary-price-title {
  font-size: 13px;
  font-weight: 500;
  color: #666;
  margin-top: 0;
  margin-bottom: auto;
}

.summary-price-original {
  font-size: 14px;
  color: #999;
  text-decoration: line-through;
}

.summary-price-final {
  font-size: 32px;
  font-weight: 600;
  color: #1a1a1a;
  letter-spacing: -0.025em;
  display: flex;
  align-items: center;
  gap: 10px;
}

.summary-price-badge {
  font-size: 13px;
  font-weight: 600;
  color: #4caf50;
  background: #e8f5e9;
  padding: 3px 10px;
  border-radius: 20px;
}

.summary-includes {
  flex: 1;
  min-width: 180px;
}

.summary-includes-title {
  font-size: 13px;
  font-weight: 500;
  color: #2a2a2a;
  margin-top: 0;
  margin-bottom: 6px;
}

.summary-includes-list {
  list-style: none;
  padding: 0;
  margin: 0;
  font-size: 13px;
  color: #666;
  display: flex;
  flex-direction: column;
  gap: 4px;
}

.summary-includes-list li::before {
  content: '✓ ';
  color: #4caf50;
}

.summary-path-card {
  margin-bottom: 0;
}

.link-button {
  background: none;
  border: none;
  color: #2a2a2a;
  font-size: 13px;
  font-weight: 500;
  cursor: pointer;
  padding: 0;
  text-decoration: underline;
  transition: all 0.2s ease;
}

.link-button:hover {
  color: #1a1a1a;
  text-decoration: none;
}

.confirmation-timeline {
  width: 100%;
  max-width: 440px;
  display: flex;
  flex-direction: column;
  gap: 14px;
  margin-bottom: 20px;
  text-align: left;
}

.confirmation-timeline-row {
  display: flex;
  gap: 12px;
  align-items: flex-start;
}

.confirmation-timeline-index {
  flex-shrink: 0;
  width: 24px;
  height: 24px;
  border-radius: 50%;
  background: #f0f0f0;
  color: #2a2a2a;
  font-size: 12px;
  font-weight: 600;
  display: flex;
  align-items: center;
  justify-content: center;
}

.confirmation-timeline-label {
  font-size: 14px;
  color: #2a2a2a;
  font-weight: 500;
}

.confirmation-timeline-time {
  font-size: 13px;
  color: #999;
  margin-top: 3px;
}

.confirmation-note {
  font-size: 13px;
  color: #666;
  line-height: 1.4;
  max-width: 440px;
  margin-bottom: 16px;
}

.wizard-button {
  padding: 14px 24px;
  height: 46px;
  line-height: 1;
  background: linear-gradient(135deg, #2a2a2a 0%, #1a1a1a 100%);
  color: rgba(255, 255, 255, 0.9);
  border: 1px solid transparent;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 1) 0px 1px 3px -1px, rgba(27, 32, 35, 0.5) 0px 0px 0px 1px;
  border-radius: 10px;
  font-size: 14px;
  font-weight: 500;
  cursor: pointer;
  transition: all 0.2s ease;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 6px;
  min-width: 100px;
}

.wizard-button.primary:hover:not(:disabled) {
  background: linear-gradient(135deg, #1a1a1a 0%, #0a0a0a 100%);
  color: white;
}

.wizard-button:active {
  transform: scale(98%, 99%);
}

.wizard-button:disabled {
  opacity: 0.6;
  cursor: not-allowed;
}

.wizard-button.primary {
  flex-grow: 1;
}

.wizard-button.secondary {
  background: white;
  color: #2a2a2a;
  border: 1px solid #e0e0e0;
}

.wizard-button.secondary:hover {
  background: #f9f9f9;
  border-color: #2a2a2a;
}

.wizard-button svg {
  width: 15px;
  height: 15px;
  transform: translateY(1px);
}

.button-row {
  display: flex;
  flex-direction: column;
  gap: 12px;
  margin-top: 32px;
}

@media (min-width: 600px) {
  .button-row {
    flex-direction: row;
  }
}

.result-container {
  padding: 40px 0;
  text-align: center;
}

.result-success {
  display: flex;
  flex-direction: column;
  align-items: center;
}

.result-icon {
  width: 80px;
  height: 80px;
  border-radius: 50%;
  display: flex;
  align-items: center;
  justify-content: center;
  margin-bottom: 20px;
  background: #e8f5e9;
}

.result-title {
  font-size: 22px;
  font-weight: 500;
  letter-spacing: -0.03em;
  color: #2a2a2a;
  margin-bottom: 12px;
}

.result-message {
  font-size: 15px;
  color: #6e6c74;
  line-height: 1.6;
  max-width: 440px;
  margin-bottom: 28px;
}

.result-actions {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 12px;
  margin-top: 8px;
}

/* Sidebar */

.wizard-side {
  position: relative;
  background: linear-gradient(135deg, #2a2a2a 0%, #1a1a1a 100%);
  color: white;
  display: flex;
  flex-direction: column;
  border-radius: 16px;
  margin: 8px 8px 8px 0;
  flex-basis: 340px;
  overflow: hidden;
  transition: all 0.5s cubic-bezier(0.4, 0, 0.2, 1);
}

.wizard-side.collapsed {
  opacity: 0;
  flex-basis: 0;
  padding: 48px 0;
  margin: 0;
}

.sidebar-bg-gradient {
  position: absolute;
  top: 0;
  left: 0;
  width: 100%;
  height: 100%;
  background: radial-gradient(ellipse at top left, rgb(78 78 85 / 35%), #4e4e5529, #18181b);
  pointer-events: none;
}

.sidebar-content {
  position: relative;
  z-index: 10;
  padding: 40px;
  display: flex;
  flex-direction: column;
  height: 100%;
  overflow-y: auto;
  overflow-x: hidden;
}

.collapsed .sidebar-content {
  display: none;
}

.custom-scrollbar::-webkit-scrollbar { width: 6px; }
.custom-scrollbar::-webkit-scrollbar-track { background: transparent; }
.custom-scrollbar::-webkit-scrollbar-thumb { background: #e4e4e7; border-radius: 3px; }
.custom-scrollbar::-webkit-scrollbar-thumb:hover { background: #d4d4d8; }

.sidebar-header {
  margin-bottom: 32px;
  align-items: center;
  gap: 8px;
  color: #ffffff;
  flex-shrink: 0;
}

.side-title,
.side-description {
  font-weight: 500;
  font-size: 16px;
  letter-spacing: -0.015em;
}

.side-description {
  color: #999;
}

.steps-list {
  display: flex;
  flex-direction: column;
  white-space: nowrap;
  margin-bottom: 24px;
  margin-left: -12px;
}

.step-item {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 9px 12px;
  border-radius: 12px;
  cursor: pointer;
  transition: all 0.3s ease;
  line-height: 20px;
}

.step-item.completed:hover {
  background: rgba(255, 255, 255, 0.08);
}

.step-indicator {
  width: 18px;
  height: 18px;
  border-radius: 50%;
  background: rgba(255, 255, 255, 0.1);
  display: flex;
  align-items: center;
  justify-content: center;
  font-size: 11px;
  font-weight: 600;
  flex-shrink: 0;
  transition: all 0.3s ease;
}

.step-item.active .step-indicator {
  background: white;
  color: #1a1a1a;
}

.step-item.completed .step-indicator {
  color: white;
}

.step-content {
  flex: 1;
  line-height: 17px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.step-title {
  font-size: 13px;
  font-weight: 500;
  color: #ccc;
  transition: all 0.3s ease;
}

.step-item.active .step-title {
  color: white;
}

.step-description {
  font-size: 13px;
  color: #888;
}

.sidebar-footer {
  margin-top: auto;
  padding-top: 12px;
  border-top: 1px solid #27272a;
  flex-shrink: 0;
}

.price-breakdown {
  display: flex;
  flex-direction: column;
  gap: 8px;
  margin-bottom: 10px;
}

.price-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  font-size: 12px;
  color: #a1a1aa;
}

.price-discount-row {
  color: #34d399;
}

.total-row {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding-top: 8px;
  border-top: 1px solid rgb(70 70 75 / 50%);
}

.total-label {
  font-size: 14px;
  color: #d4d4d8;
  font-weight: 500;
}

.total-amount {
  font-size: 22px;
  font-weight: 600;
  color: #ffffff;
  letter-spacing: -0.025em;
}

/* Icon-card layouts */

.icon-cards-grid {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 10px;
}

.icon-cards-grid.cols-2 { grid-template-columns: repeat(2, 1fr); }
.icon-cards-grid.cols-3 { grid-template-columns: repeat(3, 1fr); }

.icon-cards-slider {
  display: flex;
  gap: 10px;
  overflow-x: auto;
  scroll-snap-type: x mandatory;
  -webkit-overflow-scrolling: touch;
  padding: 4px 0;
  scrollbar-width: thin;
  scrollbar-color: #d0d0d0 transparent;
}

.icon-cards-slider::-webkit-scrollbar { height: 4px; }
.icon-cards-slider::-webkit-scrollbar-track { background: transparent; }
.icon-cards-slider::-webkit-scrollbar-thumb { background: #d0d0d0; border-radius: 2px; }

.icon-cards-slider .icon-card {
  scroll-snap-align: start;
  flex-shrink: 0;
  width: calc((100% - 20px) / 4.5);
}

.icon-card {
  position: relative;
  border: none;
  background: white;
  border-radius: 12px;
  cursor: pointer;
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.2) 0px 1px 3px -1px, rgba(27, 32, 35, 0.05) 0px 0px 0px 1px;
  overflow: hidden;
  display: flex;
  flex-direction: column;
  align-items: stretch;
  transition: box-shadow 0.15s ease, background 0.15s ease;
  padding: 0;
}

.icon-card:hover {
  box-shadow: rgba(27, 32, 35, 0.02) 0px 0px 0px 1px, rgba(27, 32, 35, 0.4) 0px 1px 3px -1px, rgba(27, 32, 35, 0.2) 0px 0px 0px 1px;
  background: #f9f9f9;
}

.icon-card.selected {
  box-shadow: 0 0 0 2px #2a2a2a;
  background: white;
}

.icon-card-check {
  position: absolute;
  top: 6px;
  right: 6px;
  width: 17px;
  height: 17px;
  border-radius: 50%;
  background: #2a2a2a;
  display: flex;
  align-items: center;
  justify-content: center;
  opacity: 0;
  transform: scale(0.7);
  transition: opacity 0.15s ease, transform 0.15s ease;
  z-index: 1;
}

.icon-card.selected .icon-card-check {
  opacity: 1;
  transform: scale(1);
}

.icon-card-check svg {
  width: 10px;
  height: 10px;
  color: white;
}

.icon-card-icon {
  height: 64px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: #f4f4f5;
  color: #1a1a1a;
  flex-shrink: 0;
}

.icon-card-icon :deep(svg) {
  width: 36px;
  height: 36px;
}

.icon-card-label {
  font-size: 12px;
  font-weight: 500;
  padding: 9px 8px;
  text-align: center;
  border-top: 1px solid #e4e4e7;
  color: #1a1a1a;
  letter-spacing: -0.005em;
  line-height: 1.3;
}

/* Wide variant — icon left, label left-aligned */

.is-wide .icon-card {
  padding: 14px 12px;
  flex-direction: column;
  gap: 8px;
  align-items: flex-start;
  overflow: visible;
}

.is-wide .icon-card-icon {
  height: auto;
  width: 28px;
  background: transparent;
  justify-content: flex-start;
}

.is-wide .icon-card-icon :deep(svg) {
  width: 22px;
  height: 22px;
}

.is-wide .icon-card-label {
  padding: 0;
  border-top: none;
  text-align: left;
  font-size: 12.5px;
}

/* transitions */

.step-slide-enter-active,
.step-slide-leave-active {
  transition: all 0.3s ease;
}

.step-slide-enter-from {
  opacity: 0;
  transform: translateX(20px);
}

.step-slide-leave-to {
  opacity: 0;
  transform: translateX(-20px);
}

.field-toggle-enter-active,
.field-toggle-leave-active,
.field-toggle-move {
  transition: opacity 0.3s ease, transform 0.3s ease;
}

.field-toggle-enter-from,
.field-toggle-leave-to {
  opacity: 0;
  transform: translateY(-8px);
}
</style>
