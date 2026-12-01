<!--
  StepWizard4 -- same config schema/pricing engine as StepWizard3 (both run
  on wizard-core.js, so either can render any given config), but with its
  own distinct presentation: a light-by-default (dark toggle) single-page-
  per-step layout with a live animated SVG preview stage alongside the
  form, styled after sandbox/window-configurator.html. It is NOT a wrapper
  around StepWizard3 -- it renders every field type itself, driven directly
  by wizard-core.js, so a scenario author can pick either component for the
  same config and get a different look, not different behavior.

  The preview geometry is generic "elevation" rendering (a rectangular
  frame + N vertical panes, isometric depth, tweened between states),
  driven entirely by an optional `config.preview` block -- see
  computeDrawing() below. A config with no `preview` block still renders
  (a plain frame, no panes/opening symbol), so this degrades gracefully
  for scenarios that don't opt in.
-->
<template>
  <div class="wizard4-wrapper" :data-theme="theme">
    <header class="wizard4-topbar">
      <div>
        <h1>{{ config.title || config.name || 'Configurator' }}</h1>
        <p v-if="!confirmed">{{ stepProgressText }}</p>
      </div>
      <div class="wizard4-topbar-right">
        <div class="wizard4-step-pips">
          <button
            v-for="(s, i) in activeSteps" :key="s.id" type="button"
            class="wizard4-step-pip"
            :class="{ active: i === stepIndex && !confirmed, done: i < stepIndex || confirmed }"
            :disabled="i > maxReachedStep"
            @click="goToStep(i)"
          >{{ i + 1 }}</button>
        </div>
        <button class="wizard4-theme-btn" type="button" @click="toggleTheme" aria-label="Toggle theme">
          <svg class="sun" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>
          <svg class="moon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M21 12.8A9 9 0 1 1 11.2 3a7 7 0 0 0 9.8 9.8Z"/></svg>
        </button>
      </div>
    </header>

    <div class="wizard4-layout">
      <div class="preview-stage">
        <div class="stage-toolbar">
          <button type="button" @click="zoomBy(0.15)" aria-label="Zoom in">+</button>
          <button type="button" @click="zoomBy(-0.15)" aria-label="Zoom out">&ndash;</button>
          <button type="button" @click="resetView" aria-label="Reset view" style="font-size:12px;">&#x27F2;</button>
        </div>

        <div
          class="stage-svg-holder"
          :class="{ dragging: dragging }"
          @wheel.prevent="onWheel"
          @pointerdown="onPointerDown"
          @pointermove="onPointerMove"
          @pointerup="onPointerUp"
          @pointerleave="onPointerUp"
        >
          <svg viewBox="0 0 400 400">
            <defs>
              <pattern id="wizard4-grid" width="20" height="20" patternUnits="userSpaceOnUse">
                <circle cx="1" cy="1" r="1" fill="var(--w4-stage-grid)" />
              </pattern>
            </defs>
            <rect x="0" y="0" width="400" height="400" fill="url(#wizard4-grid)" />

            <g :style="groupStyle">
              <polygon :points="renderDrawing.outerTop" :fill="shadeLight" :stroke="colorHex" stroke-width="1" />
              <polygon :points="renderDrawing.outerSide" :fill="shadeDark" :stroke="colorHex" stroke-width="1" />
              <template v-for="(m, i) in renderDrawing.mullions" :key="'md' + i">
                <polygon :points="m.top" :fill="shadeLight" :opacity="m.opacity" />
                <polygon :points="m.side" :fill="shadeDark" :opacity="m.opacity" />
              </template>

              <rect
                class="wizard4-anim-rect"
                :x="renderDrawing.outer.x" :y="renderDrawing.outer.y"
                :width="renderDrawing.outer.w" :height="renderDrawing.outer.h"
                fill="none" :stroke="colorHex" :stroke-width="renderDrawing.frameT"
              />

              <g v-for="(pane, i) in renderDrawing.slots" :key="'p' + i">
                <rect
                  class="wizard4-anim-rect"
                  :x="pane.x" :y="pane.y" :width="pane.w" :height="pane.h"
                  :opacity="pane.opacity"
                  fill="var(--w4-glass-fill)" :stroke="colorHex" stroke-width="2.5"
                />
                <g
                  v-if="openingValue"
                  class="wizard4-opening-symbol"
                  :style="{ opacity: pane.opacity * (openingValue !== 'fixed' ? 1 : 0) }"
                  stroke="var(--w4-stage-ink-muted)" stroke-width="1.2" fill="none"
                >
                  <template v-if="openingValue === 'tilt-turn'">
                    <line :x1="pane.x + 6" :y1="pane.y + pane.h - 6" :x2="pane.x + pane.w / 2" :y2="pane.y + 6" />
                    <line :x1="pane.x + pane.w - 6" :y1="pane.y + pane.h - 6" :x2="pane.x + pane.w / 2" :y2="pane.y + 6" />
                  </template>
                  <template v-else-if="openingValue === 'sliding'">
                    <line :x1="pane.x + 10" :y1="pane.y + pane.h / 2" :x2="pane.x + pane.w - 10" :y2="pane.y + pane.h / 2" />
                    <line :x1="pane.x + pane.w - 10" :y1="pane.y + pane.h / 2" :x2="pane.x + pane.w - 16" :y2="pane.y + pane.h / 2 - 5" />
                    <line :x1="pane.x + pane.w - 10" :y1="pane.y + pane.h / 2" :x2="pane.x + pane.w - 16" :y2="pane.y + pane.h / 2 + 5" />
                  </template>
                </g>
              </g>
              <rect
                v-for="(m, i) in renderDrawing.mullions" :key="'mf' + i"
                class="wizard4-anim-rect"
                :x="m.x" :y="m.y" :width="m.w" :height="m.h" :opacity="m.opacity" :fill="colorHex"
              />
            </g>
          </svg>
        </div>

        <div class="stage-hint">Scroll to zoom &middot; drag to pan</div>
        <div v-if="dimsLabel" class="stage-dims">{{ dimsLabel }}</div>
      </div>

      <div class="wizard4-panel">
        <transition name="wizard4-step-fade" mode="out-in">
          <div :key="confirmed ? '__confirmed' : currentStep.id">

            <template v-if="!confirmed">
              <h2 class="wizard4-step-title">{{ currentStep.title }}</h2>
              <p v-if="currentStep.description" class="wizard4-step-sub">{{ currentStep.description }}</p>

              <div v-for="field in fieldsForStep(currentStep)" :key="field.id" class="wizard4-field">
                <label v-if="field.label" class="wizard4-field-label">{{ field.label }}</label>

                <template v-if="field.type === 'radio'">
                  <div
                    v-if="field.layout === 'icon-cards' || field.layout === 'icon-cards-wide' || field.layout === 'icon-cards-slider'"
                    class="wizard4-icon-card-grid" :class="field.cols ? 'cols-' + field.cols : 'cols-3'"
                  >
                    <button
                      v-for="opt in field.options" :key="opt.value" type="button"
                      class="wizard4-icon-card" :class="{ active: answers[field.id] === opt.value }"
                      @click="setField(field.id, opt.value)"
                    >
                      <span class="wizard4-icon-card-check" v-if="answers[field.id] === opt.value">
                        <svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><path d="M20 6 9 17l-4-4"/></svg>
                      </span>
                      <span class="wizard4-icon-card-icon" v-html="opt.icon"></span>
                      <span class="wizard4-icon-card-label">{{ opt.label }}</span>
                    </button>
                  </div>

                  <div v-else-if="field.layout === 'swatch'" class="wizard4-swatch-row">
                    <div class="wizard4-swatch-col" v-for="opt in field.options" :key="opt.value">
                      <button
                        type="button" class="wizard4-swatch" :class="{ active: answers[field.id] === opt.value }"
                        :style="{ background: opt.hex }" @click="setField(field.id, opt.value)" :aria-label="opt.label"
                      ></button>
                      <span class="wizard4-swatch-name">{{ opt.label }}</span>
                    </div>
                  </div>

                  <div v-else class="wizard4-option-cards">
                    <div
                      v-for="opt in field.options" :key="opt.value" class="wizard4-option-card"
                      :class="{ active: answers[field.id] === opt.value }" @click="setField(field.id, opt.value)"
                    >
                      <div class="wizard4-option-row">
                        <span class="wizard4-option-name">{{ opt.label }}</span>
                        <span class="wizard4-option-check" v-if="answers[field.id] === opt.value">&#10003;</span>
                      </div>
                      <div v-if="opt.description" class="wizard4-option-desc">{{ opt.description }}</div>
                    </div>
                  </div>
                </template>

                <template v-else-if="field.type === 'catalog'">
                  <div class="wizard4-option-cards">
                    <div
                      v-for="opt in catalogOptions(field)" :key="opt.value" class="wizard4-option-card"
                      :class="{ active: answers[field.id] === opt.value, unavailable: opt.disabled }"
                      @click="!opt.disabled && setField(field.id, opt.value)"
                    >
                      <div class="wizard4-option-row">
                        <span class="wizard4-option-name">{{ opt.label }}</span>
                        <span class="wizard4-option-price mono">{{ formatCurrency(opt.price) }}</span>
                      </div>
                      <div v-if="opt.description || opt.badge" class="wizard4-option-desc">
                        {{ opt.description }}<span v-if="opt.badge"> &middot; {{ opt.badge }}</span>
                      </div>
                    </div>
                  </div>
                </template>

                <template v-else-if="field.type === 'range'">
                  <div class="wizard4-slider-row">
                    <input type="range" :min="field.min" :max="field.max" v-model.number="answers[field.id]" class="wizard4-range" />
                    <div class="wizard4-slider-value mono">{{ answers[field.id] }}<span v-if="field.unit" class="wizard4-unit">{{ field.unit }}</span></div>
                  </div>
                </template>

                <template v-else-if="field.type === 'number'">
                  <input type="number" class="wizard4-input" v-model.number="answers[field.id]" />
                </template>

                <template v-else-if="field.type === 'text' || field.type === 'email'">
                  <input :type="field.type" class="wizard4-input" v-model="answers[field.id]" :placeholder="field.placeholder || ''" />
                </template>

                <template v-else-if="field.type === 'textarea'">
                  <textarea class="wizard4-input wizard4-textarea" rows="4" v-model="answers[field.id]" :placeholder="field.placeholder || ''"></textarea>
                </template>

                <template v-else-if="field.type === 'select'">
                  <select class="wizard4-select" v-model.number="answers[field.id]" @change="onFieldChange(field.id)">
                    <option :value="null" disabled>{{ labels.selectPlaceholder }}</option>
                    <option v-for="opt in field.options" :key="opt.value" :value="opt.value">{{ opt.label }}</option>
                  </select>
                </template>

                <template v-else-if="field.type === 'dependentSelect'">
                  <select class="wizard4-select" v-model="answers[field.id]" :disabled="!answers[field.dependsOn]">
                    <option :value="null" disabled>{{ labels.selectPlaceholder }}</option>
                    <option v-for="opt in dependentSelectOptions(field)" :key="opt" :value="opt">{{ opt }}</option>
                  </select>
                </template>

                <template v-else-if="field.type === 'boolean'">
                  <div class="wizard4-option-cards wizard4-option-cards-row">
                    <div class="wizard4-option-card" :class="{ active: answers[field.id] === true }" @click="setField(field.id, true)">
                      <span class="wizard4-option-name">{{ field.trueLabel || labels.booleanTrue }}</span>
                    </div>
                    <div class="wizard4-option-card" :class="{ active: answers[field.id] === false }" @click="setField(field.id, false)">
                      <span class="wizard4-option-name">{{ field.falseLabel || labels.booleanFalse }}</span>
                    </div>
                  </div>
                </template>
              </div>

              <div v-if="currentStep.type === 'summary'" class="wizard4-summary">
                <template v-if="currentStep.rows && currentStep.rows.length">
                  <label v-if="currentStep.rowsLabel" class="wizard4-field-label">{{ currentStep.rowsLabel }}</label>
                  <div class="wizard4-summary-card">
                    <div v-for="row in visibleRows(currentStep)" :key="row.field" class="wizard4-summary-row">
                      <span>{{ row.label }}</span><span>{{ fieldDisplayValue(row.field) || '—' }}</span>
                    </div>
                  </div>
                </template>

                <div v-if="pricingFactors.length && currentStep.showPrice !== false" class="wizard4-price-block">
                  <p v-if="currentStep.priceTitle" class="wizard4-price-title">{{ currentStep.priceTitle }}</p>
                  <div v-if="discountAmount" class="wizard4-price-original mono">{{ formatCurrency(subtotal) }}</div>
                  <div class="wizard4-price-final mono">
                    {{ formatCurrency(finalTotal) }}
                    <span v-if="discountAmount" class="wizard4-price-badge">&minus;{{ Math.round(discountRate * 100) }}%</span>
                  </div>

                  <div v-if="currentStep.includes && currentStep.includes.length" class="wizard4-includes">
                    <p class="wizard4-includes-title">{{ currentStep.includesTitle || labels.includesTitle }}</p>
                    <ul class="wizard4-includes-list">
                      <li v-for="item in currentStep.includes" :key="item">{{ item }}</li>
                    </ul>
                  </div>
                </div>

                <template v-if="currentStep.paths && currentStep.paths.length">
                  <label v-if="currentStep.pathsLabel" class="wizard4-field-label">{{ currentStep.pathsLabel }}</label>
                  <div class="wizard4-option-cards">
                    <div
                      v-for="path in currentStep.paths" :key="path.id" class="wizard4-option-card"
                      :class="{ active: selectedPathId === path.id }" @click="selectedPathId = path.id"
                    >
                      <div class="wizard4-option-row">
                        <span class="wizard4-option-name">{{ path.label }}</span>
                        <span class="wizard4-option-price mono">{{ formatCurrency(pathPrice(path)) }}</span>
                      </div>
                      <div v-if="path.description" class="wizard4-option-desc">{{ path.description }}</div>
                    </div>
                  </div>
                </template>
              </div>
            </template>

            <template v-else>
              <div class="wizard4-result">
                <div class="wizard4-result-icon">
                  <svg width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#4caf50" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"><polyline points="20 6 9 17 4 12"></polyline></svg>
                </div>
                <div class="wizard4-result-title">{{ (currentStep.confirmation && currentStep.confirmation.title) || labels.confirmedTitle }}</div>
                <div v-if="confirmationMessage" class="wizard4-result-message">{{ confirmationMessage }}</div>

                <div v-if="currentStep.confirmation && currentStep.confirmation.timeline" class="wizard4-timeline">
                  <div v-for="(item, index) in currentStep.confirmation.timeline" :key="index" class="wizard4-timeline-row">
                    <div class="wizard4-timeline-index">{{ index + 1 }}</div>
                    <div>
                      <div class="wizard4-timeline-label">{{ item.label }}</div>
                      <div class="wizard4-timeline-time">{{ item.time }}</div>
                    </div>
                  </div>
                </div>

                <p v-if="currentStep.confirmation && currentStep.confirmation.note" class="wizard4-note">{{ currentStep.confirmation.note }}</p>

                <div class="wizard4-result-actions">
                  <a v-if="config.returnUrl" :href="config.returnUrl" class="wizard4-cta">{{ labels.returnLabel }}</a>
                  <button class="wizard4-link-btn" type="button" @click="startOver">{{ labels.startOver }}</button>
                </div>
              </div>
            </template>

          </div>
        </transition>

        <div v-if="!confirmed" class="wizard4-footer">
          <button v-if="stepIndex > 0" class="wizard4-back-btn" type="button" @click="prevStep">{{ labels.back }}</button>
          <span v-else></span>
          <div class="wizard4-footer-right">
            <div v-if="pricingFactors.length" class="wizard4-price mono">
              <span class="wizard4-price-cur">{{ labels.totalLabel }}</span>
              {{ formatCurrency(currentStep.type === 'summary' ? finalTotal : subtotal) }}
            </div>
            <button v-if="!isLastStep" class="wizard4-cta" type="button" :disabled="!canProceed" @click="nextStep">{{ labels.continueLabel }}</button>
            <button v-else-if="hasPaths" class="wizard4-cta" type="button" :disabled="!selectedPathId || !canProceed" @click="finishWizard(selectedPath)">{{ labels.confirm }}</button>
            <button v-else class="wizard4-cta" type="button" :disabled="!canProceed" @click="finishWizard(null)">{{ labels.confirm }}</button>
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

var DEPTH = { dx: 9, dy: -6 };
var DEPTH_MULLION = { dx: 4, dy: -3 };

function shade(hex, percent) {
  var n = parseInt(hex.replace('#', ''), 16);
  var r = (n >> 16) & 0xff, g = (n >> 8) & 0xff, b = n & 0xff;
  var adj = function(c) { return Math.max(0, Math.min(255, Math.round(c + (percent > 0 ? (255 - c) * percent : c * percent)))); };
  r = adj(r); g = adj(g); b = adj(b);
  return '#' + [r, g, b].map(function(c) { return c.toString(16).padStart(2, '0'); }).join('');
}

function poly(pts) { return pts.map(function(p) { return p[0] + ',' + p[1]; }).join(' '); }

// Recursively lerps two "drawing" snapshots so every rect/polygon moves on
// the same clock -- keeps frame, mullions and panes in sync instead of one
// shape "arriving" before another.
function lerpVal(a, b, t) {
  if (typeof a === 'number' && typeof b === 'number') return a + (b - a) * t;
  if (typeof a === 'string' && a.indexOf(',') !== -1) {
    var pa = a.split(' ').map(function(pt) { return pt.split(',').map(Number); });
    var pb = b.split(' ').map(function(pt) { return pt.split(',').map(Number); });
    return pa.map(function(p, i) { return (p[0] + (pb[i][0] - p[0]) * t) + ',' + (p[1] + (pb[i][1] - p[1]) * t); }).join(' ');
  }
  return t < 1 ? a : b;
}
function lerpDeep(a, b, t) {
  if (Array.isArray(a)) return a.map(function(item, i) { return lerpDeep(item, b[i], t); });
  if (a && typeof a === 'object') {
    var out = {};
    for (var k in a) out[k] = lerpDeep(a[k], b[k], t);
    return out;
  }
  return lerpVal(a, b, t);
}
function easeInOutQuad(t) { return t < 0.5 ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2; }

// Elevation geometry: a frame + up to 3 vertical panes (always renders 3
// slots so pane-count changes animate as a collapse/expand rather than a
// hard DOM add/remove), with a light isometric extrusion for depth.
// `preview` (config.preview, all optional) maps this generic renderer onto
// whatever field ids a given scenario actually has:
//   widthField / heightField      -- numeric fields driving the box size (required for a non-degenerate preview)
//   paneCountField, paneCountMap  -- e.g. { field: 'layout', map: { single: 1, double: 2, triple: 3 } }; defaults to 1 pane
//   frameThicknessField, frameThicknessMap -- e.g. { field: 'material', map: { pvc: 8, wood: 13, aluminum: 6 } }; defaults to 8
function computeDrawing(answers, preview) {
  var w = Number(answers[preview.widthField]) || 100;
  var h = Number(answers[preview.heightField]) || 100;
  var box = 300, pad = 46;
  var drawW, drawH;
  if (w >= h) { drawW = box; drawH = box * (h / w); }
  else { drawH = box; drawW = box * (w / h); }
  var x0 = pad + (box - drawW) / 2;
  var y0 = pad + (box - drawH) / 2;

  var frameT = (preview.frameThicknessMap && preview.frameThicknessMap[answers[preview.frameThicknessField]]) || preview.defaultFrameThickness || 8;
  var paneCount = (preview.paneCountMap && preview.paneCountMap[answers[preview.paneCountField]]) || 1;
  var mullionT = frameT * 0.8;
  var innerW = drawW - frameT * 2;
  var paneW = (innerW - mullionT * (paneCount - 1)) / paneCount;

  var slots = [];
  for (var i = 0; i < 3; i++) {
    if (i < paneCount) {
      slots.push({ x: x0 + frameT + i * (paneW + mullionT), y: y0 + frameT, w: paneW, h: drawH - frameT * 2, opacity: 1 });
    } else {
      slots.push({ x: x0 + drawW - frameT, y: y0 + frameT, w: 0, h: drawH - frameT * 2, opacity: 0 });
    }
  }
  var mullions = [];
  for (var j = 0; j < 2; j++) {
    var on = j < paneCount - 1;
    var mx = slots[j].x + slots[j].w;
    var my = y0 + frameT, mh = drawH - frameT * 2;
    var mw = on ? mullionT : 0;
    mullions.push({
      x: mx, y: my, w: mw, h: mh, opacity: on ? 1 : 0,
      top: poly([[mx, my], [mx + mw, my], [mx + mw + DEPTH_MULLION.dx, my + DEPTH_MULLION.dy], [mx + DEPTH_MULLION.dx, my + DEPTH_MULLION.dy]]),
      side: poly([[mx + mw, my], [mx + mw, my + mh], [mx + mw + DEPTH_MULLION.dx, my + mh + DEPTH_MULLION.dy], [mx + mw + DEPTH_MULLION.dx, my + DEPTH_MULLION.dy]])
    });
  }

  var TL = [x0, y0], TR = [x0 + drawW, y0], BR = [x0 + drawW, y0 + drawH];
  var off = function(p) { return [p[0] + DEPTH.dx, p[1] + DEPTH.dy]; };
  var outerTop = poly([TL, TR, off(TR), off(TL)]);
  var outerSide = poly([TR, BR, off(BR), off(TR)]);

  return { outer: { x: x0, y: y0, w: drawW, h: drawH }, frameT: frameT, mullionT: mullionT, slots: slots, mullions: mullions, outerTop: outerTop, outerSide: outerSide };
}

var EMPTY_PREVIEW = { widthField: null, heightField: null };

export default {
  name: 'StepWizard4',
  props: {
    config: { type: Object, required: true },
    // Units of this product; readable as `quantity` in conditions, formulas and lookups.
    quantity: { type: Number, default: 1 }
  },
  emits: ['confirm'],
  data: function() {
    return {
      stepIndex: 0,
      maxReachedStep: 0,
      answers: buildInitialAnswers(this.config.steps),
      selectedPathId: null,
      confirmed: false,
      theme: 'light',
      renderDrawing: computeDrawing(buildInitialAnswers(this.config.steps), this.config.preview || EMPTY_PREVIEW),
      _raf: null,
      zoom: 1,
      pan: { x: 0, y: 0 },
      dragging: false,
      dragStart: { x: 0, y: 0 },
      panStart: { x: 0, y: 0 }
    };
  },
  watch: {
    activeSteps: function(newSteps) {
      if (this.stepIndex >= newSteps.length) this.stepIndex = newSteps.length - 1;
    },
    targetDrawing: function(to, from) { this.startTween(from, to); }
  },
  computed: {
    context: function() { return withQuantity(this.answers, this.quantity); },
    labels: function() { return Object.assign({}, defaultLabels(), this.config.labels || {}); },
    activeSteps: function() { return activeSteps(this.config, this.context); },
    currentStep: function() { return this.activeSteps[this.stepIndex]; },
    stepProgressText: function() {
      return this.labels.stepProgress
        .replace('{current}', this.stepIndex + 1)
        .replace('{total}', this.activeSteps.length);
    },
    pricingFactors: function() { return pricingFactors(this.config); },
    hasPaths: function() { return !!(this.currentStep.paths && this.currentStep.paths.length); },
    isLastStep: function() { return this.stepIndex === this.activeSteps.length - 1; },
    showConfirmation: function() { return this.config.showConfirmation !== false; },
    discountRate: function() { return discountRate(this.config); },
    canProceed: function() {
      var self = this;
      return this.fieldsForStep(this.currentStep).every(function(field) {
        if (!field.required) return true;
        var value = self.answers[field.id];
        return value !== null && value !== undefined && value !== '';
      });
    },
    subtotal: function() { return subtotal(this.config, this.context); },
    discountAmount: function() { return discountAmount(this.config, this.context); },
    finalTotal: function() { return finalTotal(this.config, this.context); },
    priceBreakdown: function() { return priceBreakdown(this.config, this.context); },
    selectedPath: function() {
      var self = this;
      if (!this.currentStep.paths) return null;
      return this.currentStep.paths.find(function(p) { return p.id === self.selectedPathId; });
    },
    confirmationMessage: function() {
      var template = (this.selectedPath && this.selectedPath.resultMessage) ||
        (this.currentStep.confirmation && this.currentStep.confirmation.message);
      return template ? this.renderMessage(template, this.selectedPath) : '';
    },
    preview: function() { return this.config.preview || EMPTY_PREVIEW; },
    openingValue: function() { return this.preview.openingField ? this.answers[this.preview.openingField] : null; },
    colorHex: function() {
      var map = this.preview.colorHexMap;
      var val = this.preview.colorField ? this.answers[this.preview.colorField] : null;
      return (map && map[val]) || this.preview.defaultColorHex || '#F2F1EE';
    },
    shadeLight: function() { return shade(this.colorHex, 0.35); },
    shadeDark: function() { return shade(this.colorHex, -0.35); },
    groupStyle: function() {
      return {
        transform: 'translate(' + this.pan.x + 'px, ' + this.pan.y + 'px) scale(' + this.zoom + ')',
        transformOrigin: '200px 210px',
        transition: 'transform .25s ease-out'
      };
    },
    targetDrawing: function() { return computeDrawing(this.answers, this.preview); },
    dimsLabel: function() {
      if (!this.preview.widthField || !this.preview.heightField) return '';
      var w = this.answers[this.preview.widthField], h = this.answers[this.preview.heightField];
      return (w && h) ? (w + ' × ' + h + (this.preview.unit ? (' ' + this.preview.unit) : '')) : '';
    }
  },
  methods: {
    allFields: function() { return allFields(this.config); },
    findField: function(id) { return findField(this.config, id); },
    fieldsForStep: function(step) { return visibleFields(step, this.context); },
    catalogOptions: function(field) { return catalogOptions(this.config, field, this.context); },
    dependentSelectOptions: function(field) { return dependentSelectOptions(field, this.context); },
    fieldDisplayValue: function(fieldId) { return fieldDisplayValue(this.config, fieldId, this.answers, this.labels); },
    pathPrice: function(path) { return pathPrice(this.config, path, this.context); },
    renderMessage: function(template, path) { return renderMessage(this.config, template, path, this.context); },
    formatCurrency: function(amount) { return formatCurrency(this.config, amount); },
    visibleRows: function(step) { return visibleRows(step, this.context); },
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
    goToStep: function(i) { if (i <= this.maxReachedStep) this.stepIndex = i; },
    nextStep: function() {
      if (!this.canProceed) return;
      if (this.stepIndex < this.activeSteps.length - 1) {
        this.stepIndex++;
        this.maxReachedStep = Math.max(this.maxReachedStep, this.stepIndex);
      }
    },
    prevStep: function() { if (this.stepIndex > 0) this.stepIndex--; },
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
      this.maxReachedStep = 0;
      this.answers = buildInitialAnswers(this.config.steps);
      this.selectedPathId = null;
      this.confirmed = false;
    },
    toggleTheme: function() { this.theme = this.theme === 'dark' ? 'light' : 'dark'; },
    startTween: function(from, to) {
      var self = this;
      cancelAnimationFrame(this._raf);
      var duration = 450;
      var start = performance.now();
      var step = function(now) {
        var t = Math.min(1, (now - start) / duration);
        self.renderDrawing = lerpDeep(from, to, easeInOutQuad(t));
        if (t < 1) self._raf = requestAnimationFrame(step);
      };
      this._raf = requestAnimationFrame(step);
    },
    zoomBy: function(delta) { this.zoom = Math.min(3, Math.max(0.6, +(this.zoom + delta).toFixed(2))); },
    resetView: function() { this.zoom = 1; this.pan = { x: 0, y: 0 }; },
    onWheel: function(e) {
      var delta = e.deltaY > 0 ? -0.1 : 0.1;
      this.zoom = Math.min(3, Math.max(0.6, +(this.zoom + delta).toFixed(2)));
    },
    onPointerDown: function(e) {
      this.dragging = true;
      this.dragStart = { x: e.clientX, y: e.clientY };
      this.panStart = { x: this.pan.x, y: this.pan.y };
    },
    onPointerMove: function(e) {
      if (!this.dragging) return;
      this.pan = { x: this.panStart.x + (e.clientX - this.dragStart.x), y: this.panStart.y + (e.clientY - this.dragStart.y) };
    },
    onPointerUp: function() { this.dragging = false; }
  },
  unmounted: function() {
    cancelAnimationFrame(this._raf);
  }
};
</script>

<style scoped>
:root { color-scheme: light dark; }

.wizard4-wrapper {
  --w4-bg: #F5F4F0;
  --w4-bg2: #fcfbf9;
  --w4-surface: #FFFFFF;
  --w4-border: #E1DFD9;
  --w4-border-strong: #C9C6BD;
  --w4-text: #18181B;
  --w4-text-muted: #6C6A65;
  --w4-pill-active-bg: #18181B;
  --w4-pill-active-text: #F5F4F0;
  --w4-pill-hover: #EFEDE8;
  --w4-glass-fill: rgba(92,151,168,0.16);
  --w4-focus: #5C97A8;
  --w4-stage-bg: #EBE9E3;
  --w4-stage-grid: #DCD9D1;
  --w4-stage-ink: #18181B;
  --w4-stage-ink-muted: rgba(24,24,27,0.5);
  --w4-stage-toolbar-bg: rgba(0,0,0,0.05);
  --w4-stage-toolbar-border: rgba(0,0,0,0.12);

  font-family: 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', system-ui, sans-serif;
  background: var(--w4-bg);
  color: var(--w4-text);
  min-height: 100vh;
  display: flex;
  flex-direction: column;
}
.wizard4-wrapper[data-theme="dark"] {
  --w4-bg: #0B0B0C;
  --w4-bg2: #282828;
  --w4-surface: #141416;
  --w4-border: #2A2A2E;
  --w4-border-strong: #3B3B40;
  --w4-text: #F2F1EE;
  --w4-text-muted: #8C8B90;
  --w4-pill-active-bg: #F2F1EE;
  --w4-pill-active-text: #0B0B0C;
  --w4-pill-hover: #1F1F23;
  --w4-glass-fill: rgba(134,184,199,0.12);
  --w4-focus: #86B8C7;
  --w4-stage-bg: #0B0B0C;
  --w4-stage-grid: #1D1D21;
  --w4-stage-ink: #F2F1EE;
  --w4-stage-ink-muted: rgba(242,241,238,0.55);
  --w4-stage-toolbar-bg: rgba(255,255,255,0.06);
  --w4-stage-toolbar-border: rgba(255,255,255,0.14);
}

.wizard4-wrapper *{ box-sizing: border-box; }
.mono { font-family: 'IBM Plex Mono', 'SF Mono', ui-monospace, monospace; }

.wizard4-topbar {
  display: flex; align-items: flex-start; justify-content: space-between;
  padding: 24px 28px 16px; border-bottom: 1px solid var(--w4-border); gap: 20px;
}
.wizard4-topbar h1 { margin: 0 0 4px; font-size: 22px; font-weight: 700; letter-spacing: -0.01em; }
.wizard4-topbar p { margin: 0; color: var(--w4-text-muted); font-size: 13px; }
.wizard4-topbar-right { display: flex; align-items: center; gap: 14px; }

.wizard4-step-pips { display: flex; align-items: center; gap: 6px; }
.wizard4-step-pip {
  width: 26px; height: 26px; border-radius: 999px; border: 1px solid var(--w4-border-strong);
  display: flex; align-items: center; justify-content: center; font-size: 11px;
  color: var(--w4-text-muted); cursor: pointer; font-family: 'IBM Plex Mono', monospace; background: none;
  transition: background .15s ease, color .15s ease, border-color .15s ease;
}
.wizard4-step-pip.active { border-color: var(--w4-text); color: var(--w4-pill-active-text); background: var(--w4-pill-active-bg); }
.wizard4-step-pip.done { border-color: var(--w4-text); color: var(--w4-text); }
.wizard4-step-pip:disabled { cursor: default; opacity: 0.5; }

.wizard4-theme-btn {
  width: 34px; height: 34px; border-radius: 999px; border: 1px solid var(--w4-border);
  background: var(--w4-surface); color: var(--w4-text); display: flex; align-items: center; justify-content: center;
  cursor: pointer; position: relative; overflow: hidden;
}
.wizard4-theme-btn svg { width: 15px; height: 15px; position: absolute; transition: transform .3s ease, opacity .3s ease; }
.wizard4-theme-btn .sun { opacity: 0; transform: rotate(-60deg) scale(0.6); }
.wizard4-theme-btn .moon { opacity: 1; transform: rotate(0) scale(1); }
.wizard4-wrapper[data-theme="light"] .wizard4-theme-btn .sun { opacity: 1; transform: rotate(0) scale(1); }
.wizard4-wrapper[data-theme="light"] .wizard4-theme-btn .moon { opacity: 0; transform: rotate(60deg) scale(0.6); }

.wizard4-layout { flex: 1; display: grid; grid-template-columns: 1.1fr 1fr; gap: 0; min-height: 480px; }
@media (max-width: 860px) { .wizard4-layout { grid-template-columns: 1fr; } }

.preview-stage { position: relative; background: var(--w4-stage-bg); display: flex; flex-direction: column; min-height: 420px; transition: background .3s ease; }
.stage-toolbar { position: absolute; top: 16px; left: 16px; display: flex; gap: 6px; z-index: 2; }
.stage-toolbar button {
  width: 32px; height: 32px; border-radius: 8px; border: 1px solid var(--w4-stage-toolbar-border);
  background: var(--w4-stage-toolbar-bg); color: var(--w4-stage-ink); cursor: pointer;
  display: flex; align-items: center; justify-content: center; font-size: 16px; line-height: 1;
}
.stage-toolbar button:hover { filter: brightness(1.2); }
.stage-hint { position: absolute; bottom: 16px; left: 16px; color: var(--w4-stage-ink-muted); font-size: 11px; z-index: 2; }
.stage-dims { position: absolute; bottom: 16px; right: 16px; color: var(--w4-stage-ink); opacity: 0.85; font-size: 12px; z-index: 2; text-align: right; font-family: monospace; }
.stage-svg-holder { flex: 1; display: flex; align-items: center; justify-content: center; overflow: hidden; touch-action: none; cursor: grab; }
.stage-svg-holder.dragging { cursor: grabbing; }
.stage-svg-holder svg { width: min(76%, 460px); height: auto; display: block; overflow: visible; }
.wizard4-anim-rect { transition: fill .3s ease, stroke .3s ease; }
.wizard4-opening-symbol { transition: opacity .3s ease; }

.wizard4-panel { padding: 24px 28px 28px; overflow-y: auto; display: flex; flex-direction: column; }
.wizard4-step-title { font-size: 19px; font-weight: 600; margin: 0 0 4px; }
.wizard4-step-sub { font-size: 13px; color: var(--w4-text-muted); margin: 0 0 20px; }
.wizard4-field { margin-bottom: 22px; }
.wizard4-field-label { display: block; font-size: 13px; font-weight: 500; margin: 0 0 10px; }

.wizard4-option-cards { display: flex; flex-direction: column; gap: 10px; }
.wizard4-option-cards-row { flex-direction: row; }
.wizard4-option-card {
  border: 1px solid var(--w4-border-strong); background: var(--w4-surface); border-radius: 12px;
  padding: 12px 14px; cursor: pointer; transition: border-color .15s ease, background .15s ease; flex: 1;
}
.wizard4-option-card:hover { background: var(--w4-pill-hover); }
.wizard4-option-card.active { border-color: var(--w4-text); border-width: 1.5px; }
.wizard4-option-card.unavailable { opacity: 0.5; cursor: not-allowed; }
.wizard4-option-row { display: flex; align-items: center; justify-content: space-between; gap: 10px; }
.wizard4-option-name { font-size: 14px; font-weight: 600; }
.wizard4-option-price { font-size: 12px; color: var(--w4-text-muted); }
.wizard4-option-check { font-size: 13px; }
.wizard4-option-desc { font-size: 12px; color: var(--w4-text-muted); line-height: 1.4; margin-top: 4px; }

.wizard4-icon-card-grid { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; }
.wizard4-icon-card-grid.cols-2 { grid-template-columns: repeat(2, 1fr); }
.wizard4-icon-card-grid.cols-4 { grid-template-columns: repeat(4, 1fr); }
@media (max-width: 520px) { .wizard4-icon-card-grid { grid-template-columns: 1fr 1fr; } }
.wizard4-icon-card {
  position: relative; text-align: center; border: 1px solid var(--w4-border-strong); background: var(--w4-surface);
  border-radius: 14px; padding: 14px 10px; cursor: pointer; display: flex; flex-direction: column; align-items: center; gap: 8px;
  transition: border-color .15s ease, background .15s ease; font-family: inherit;
}
.wizard4-icon-card:hover { background: var(--w4-pill-hover); }
.wizard4-icon-card.active { border-color: var(--w4-text); border-width: 1.5px; }
.wizard4-icon-card-icon { width: 28px; height: 28px; color: var(--w4-text); }
.wizard4-icon-card-icon svg { width: 100%; height: 100%; }
.wizard4-icon-card-label { font-size: 12.5px; font-weight: 500; }
.wizard4-icon-card-check {
  position: absolute; top: 8px; right: 8px; width: 16px; height: 16px; border-radius: 999px;
  background: var(--w4-text); color: var(--w4-bg); display: flex; align-items: center; justify-content: center;
}
.wizard4-icon-card-check svg { width: 10px; height: 10px; }

.wizard4-swatch-row { display: flex; flex-wrap: wrap; gap: 14px; }
.wizard4-swatch { width: 44px; height: 44px; border-radius: 999px; border: 1px solid var(--w4-border-strong); cursor: pointer; position: relative; }
.wizard4-swatch.active { box-shadow: 0 0 0 2px var(--w4-stage-bg), 0 0 0 4px var(--w4-focus); }
.wizard4-swatch-col { display: flex; flex-direction: column; align-items: center; gap: 6px; }
.wizard4-swatch-name { font-size: 11px; color: var(--w4-text-muted); }

.wizard4-slider-row { display: flex; align-items: center; gap: 14px; }
.wizard4-range { flex: 1; -webkit-appearance: none; appearance: none; height: 4px; border-radius: 999px; background: var(--w4-border-strong); }
.wizard4-range::-webkit-slider-thumb {
  -webkit-appearance: none; width: 18px; height: 18px; border-radius: 999px; background: var(--w4-pill-active-bg);
  border: 2px solid var(--w4-bg); box-shadow: 0 0 0 1px var(--w4-border-strong); cursor: pointer; margin-top: 0px;
}
.wizard4-range::-moz-range-track { height: 4px; border-radius: 999px; background: var(--w4-border-strong); }
.wizard4-range::-moz-range-thumb {
  width: 18px; height: 18px; border-radius: 999px; border: 2px solid var(--w4-bg);
  background: var(--w4-pill-active-bg); box-shadow: 0 0 0 1px var(--w4-border-strong); cursor: pointer;
}
.wizard4-slider-value { min-width: 64px; text-align: right; font-size: 13px; }
.wizard4-unit { font-size: 11px; color: var(--w4-text-muted); margin-left: 3px; }

.wizard4-input, .wizard4-select {
  width: 100%; font-size: 14px; padding: 10px 12px; border-radius: 10px; border: 1px solid var(--w4-border-strong);
  background: var(--w4-surface); color: var(--w4-text); font-family: inherit;
}
.wizard4-textarea { min-height: 96px; resize: vertical; }
.wizard4-input::-webkit-outer-spin-button, .wizard4-input::-webkit-inner-spin-button { -webkit-appearance: none; margin: 0; }

.wizard4-summary { margin-top: 4px; }
.wizard4-summary-card { background: var(--w4-bg2); border: 1px solid var(--w4-border); border-radius: 12px; overflow: hidden; margin-bottom: 20px; }
.wizard4-summary-row { display: flex; justify-content: space-between; padding: 11px 14px; border-bottom: 1px solid var(--w4-border); font-size: 13px; }
.wizard4-summary-row:last-child { border-bottom: none; }
.wizard4-summary-row span:first-child { color: var(--w4-text-muted); }

.wizard4-price-block { margin-bottom: 20px; }
.wizard4-price-title { font-size: 13px; color: var(--w4-text-muted); margin: 0 0 4px; }
.wizard4-price-original { font-size: 13px; color: var(--w4-text-muted); text-decoration: line-through; }
.wizard4-price-final { font-size: 22px; font-weight: 700; display: flex; align-items: center; gap: 8px; }
.wizard4-price-badge { font-size: 11px; font-weight: 600; background: var(--w4-pill-active-bg); color: var(--w4-pill-active-text); padding: 2px 8px; border-radius: 999px; }
.wizard4-includes { margin-top: 14px; }
.wizard4-includes-title { font-size: 12px; font-weight: 600; margin: 0 0 6px; }
.wizard4-includes-list { margin: 0; padding-left: 18px; font-size: 12.5px; color: var(--w4-text-muted); line-height: 1.6; }

.wizard4-result { text-align: center; padding: 12px 0; }
.wizard4-result-icon {
  width: 64px; height: 64px; border-radius: 50%; background: rgba(76,175,80,0.14);
  display: flex; align-items: center; justify-content: center; margin: 0 auto 18px;
}
.wizard4-result-title { font-size: 19px; font-weight: 700; margin-bottom: 8px; }
.wizard4-result-message { font-size: 13px; color: var(--w4-text-muted); line-height: 1.5; margin-bottom: 18px; }
.wizard4-timeline { display: flex; flex-direction: column; gap: 12px; margin-bottom: 18px; text-align: left; }
.wizard4-timeline-row { display: flex; gap: 12px; align-items: flex-start; }
.wizard4-timeline-index {
  flex-shrink: 0; width: 22px; height: 22px; border-radius: 50%; background: var(--w4-pill-hover);
  color: var(--w4-text); font-size: 11px; font-weight: 600; display: flex; align-items: center; justify-content: center;
}
.wizard4-timeline-label { font-size: 13px; font-weight: 500; }
.wizard4-timeline-time { font-size: 12px; color: var(--w4-text-muted); }
.wizard4-note { font-size: 12.5px; color: var(--w4-text-muted); line-height: 1.5; margin-bottom: 18px; }
.wizard4-result-actions { display: flex; flex-direction: column; gap: 8px; }
.wizard4-link-btn { background: none; border: none; color: var(--w4-text-muted); font-size: 13px; cursor: pointer; padding: 6px; text-decoration: underline; }

.wizard4-footer {
  border-top: 1px solid var(--w4-border); padding-top: 16px; margin-top: 20px;
  display: flex; align-items: center; justify-content: space-between; gap: 12px;
}
.wizard4-back-btn { background: none; border: 1px solid var(--w4-border-strong); color: var(--w4-text); border-radius: 999px; padding: 10px 16px; font-size: 13px; cursor: pointer; }
.wizard4-back-btn:hover { background: var(--w4-pill-hover); }
.wizard4-footer-right { display: flex; align-items: center; gap: 16px; }
.wizard4-price { font-size: 15px; }
.wizard4-price-cur { color: var(--w4-text-muted); font-size: 11px; margin-right: 6px; }
.wizard4-cta {
  background: var(--w4-pill-active-bg); color: var(--w4-pill-active-text); border: none; border-radius: 999px;
  padding: 11px 20px; font-size: 13px; font-weight: 600; cursor: pointer; text-decoration: none; display: inline-flex; align-items: center;
}
.wizard4-cta:hover { opacity: 0.88; }
.wizard4-cta:disabled { opacity: 0.4; cursor: not-allowed; }

.wizard4-step-fade-enter-active, .wizard4-step-fade-leave-active { transition: opacity .18s ease, transform .18s ease; }
.wizard4-step-fade-enter-from { opacity: 0; transform: translateY(6px); }
.wizard4-step-fade-leave-to { opacity: 0; transform: translateY(-6px); }
</style>
