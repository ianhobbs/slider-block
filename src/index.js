/**
 * Kirby Panel — Slider Block component registration
 *
 * Compiled by kirbyup into index.js / index.css in the plugin root,
 * which Kirby auto-loads when the plugin is active.
 */
import SliderBlock from './SliderBlock.vue';

window.panel.plugin('ianhobbs/slider-block', {

  blocks: {
    slider: SliderBlock,
  },
});
