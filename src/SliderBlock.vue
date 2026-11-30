<template>
  <!--
    Collapsed block preview. Registered via blocks: { slider } which Kirby
    wraps as `k-block-type-slider` extending `k-block-type-default`, so the
    block chrome (toolbar, drawer, content prop) is inherited — this component
    only renders the preview. Do NOT wrap <k-block> here: that re-resolves
    k-block-type-slider and recurses infinitely.
  -->
  <div class="k-slider-block-preview" @dblclick="open">
    <div class="k-slider-block-preview__thumbs">
      <template v-if="hasThumbs">
        <div
          v-for="(slide, i) in previewSlides"
          :key="i"
          class="k-slider-block-preview__thumb"
          :style="thumbStyle(slide)"
        >
          <span v-if="slide.heading" class="k-slider-block-preview__label">
            {{ slide.heading }}
          </span>
        </div>
      </template>
      <div v-else class="k-slider-block-preview__empty">
        <k-icon type="image" />
        <span>No slides yet</span>
      </div>
    </div>
    <div class="k-slider-block-preview__meta">
      <k-icon type="loader" />
      {{ slideCount }} slide{{ slideCount !== 1 ? 's' : '' }}
      &middot; {{ heightLabel }}
      &middot; {{ effectLabel }}
      <template v-if="content.autoplay"> &middot; Autoplay</template>
    </div>
  </div>
</template>

<script>
export default {
  data() {
    return {
      fileUrls: {}, // file UUID → image url (or null when it can't be found)
    };
  },

  computed: {
    slides() {
      return Array.isArray(this.content?.slides) ? this.content.slides : [];
    },

    slideCount() {
      return this.slides.length;
    },

    hasThumbs() {
      return this.slides.some((s) => s.image?.length > 0);
    },

    // Show up to 5 thumbs in the collapsed preview
    previewSlides() {
      return this.slides.slice(0, 5);
    },

    // Kirby 6 hands a files field nested in a structure to the Panel as UUID
    // strings ("file://…"), not as file objects with a url, so the preview has
    // to look its images up. One string key, so the watcher only fires when
    // the set of images actually changes.
    unresolvedKey() {
      return this.previewSlides
        .map((slide) => slide?.image?.[0])
        .filter((file) => typeof file === 'string' && !(file in this.fileUrls))
        .join(',');
    },

    effectLabel() {
      const map = {
        slide: 'Slide',
        fade: 'Fade',
        creative: 'Creative',
        coverflow: 'Coverflow',
      };
      return map[this.content?.effect] ?? 'Slide';
    },

    // Fixed Height replaced the old Aspect Ratio field: 0 means each slide
    // follows its image's native ratio, anything else is an explicit container
    // height in the chosen unit. `slider_height` / `slider_height_unit` are the
    // v1 keys, still read here so blocks saved before 2.0.0 label correctly —
    // the same fallback SliderBlock::heightValue() applies on the PHP side.
    heightLabel() {
      const raw = this.content?.height ?? this.content?.slider_height;
      const height = Number(raw) || 0;
      if (height <= 0) return 'Auto height';
      const unit = this.content?.height_unit || this.content?.slider_height_unit || 'px';
      return `${height}${unit}`;
    },
  },

  watch: {
    unresolvedKey: {
      immediate: true,
      handler(key) {
        if (key) this.resolveFiles(key.split(','));
      },
    },
  },

  methods: {
    /**
     * Look up file UUIDs through the Panel's own `items/files` request, the
     * one Kirby's files field preview uses. One request for all thumbs; a
     * file that no longer exists (or a failed request) caches as null, so it
     * isn't asked for again and its thumb stays blank.
     */
    async resolveFiles(ids) {
      let items = [];
      try {
        ({ items = [] } = await this.$panel.get('items/files', {
          query: { items: ids.join(',') },
        }));
      } catch (e) {
        // fall through: every id resolves to null below
      }
      const urls = { ...this.fileUrls };
      ids.forEach((id, i) => {
        urls[id] = items[i]?.image?.url ?? items[i]?.url ?? null;
      });
      this.fileUrls = urls;
    },

    // The first image of a slide: a UUID to look up, or a file object (the
    // shape blocks carry when the value comes from somewhere already resolved).
    imageUrl(slide) {
      const file = slide?.image?.[0];
      if (!file) return null;
      if (typeof file === 'string') return this.fileUrls[file] ?? null;
      return file.url ?? file.image?.url ?? null;
    },

    /**
     * Build an inline background-image style for the preview thumbnail.
     * Uses the first file in the image structure field.
     */
    thumbStyle(slide) {
      const url = this.imageUrl(slide);
      if (!url) return {};
      return {
        backgroundImage: `url(${JSON.stringify(url)})`,
        backgroundSize: 'cover',
        backgroundPosition: 'center',
      };
    },
  },
};
</script>

<style>
/* ── Panel preview styles ─────────────────────────────────────────────────── */
.k-slider-block-preview {
  padding: var(--spacing-2);
  cursor: pointer;
}

.k-slider-block-preview__thumbs {
  display: flex;
  gap: 4px;
  border-radius: var(--rounded);
  overflow: hidden;
  height: 80px;
  margin-bottom: var(--spacing-2);
}

.k-slider-block-preview__thumb {
  flex: 1;
  min-width: 0;
  border-radius: var(--rounded-sm);
  background-color: var(--color-gray-300);
  position: relative;
  overflow: hidden;
}

.k-slider-block-preview__label {
  position: absolute;
  bottom: 0;
  left: 0;
  right: 0;
  padding: 2px 4px;
  font-size: 9px;
  line-height: 1.2;
  background: rgba(0, 0, 0, .5);
  color: #fff;
  white-space: nowrap;
  overflow: hidden;
  text-overflow: ellipsis;
}

.k-slider-block-preview__empty {
  flex: 1;
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 4px;
  color: var(--color-gray-500);
  font-size: var(--text-xs);
  background: var(--color-gray-100);
  border-radius: var(--rounded);
}

.k-slider-block-preview__meta {
  display: flex;
  align-items: center;
  gap: var(--spacing-1);
  font-size: var(--text-xs);
  color: var(--color-gray-600);
}

.k-slider-block-preview__meta .k-icon {
  color: var(--color-blue-600);
}
</style>
