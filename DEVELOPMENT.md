# Development Guide — slider-block

This guide covers the **3.x line** (Kirby 6, Vue 3 Panel) on `main`. **For a release, work
through [`maintenance/CHECKLIST.md`](maintenance/CHECKLIST.md).**

## Branches

- `main` is the **3.x line** (Kirby 6, Vue 3 Panel), not released yet. The port is done (see
  [Kirby 6 port](#kirby-6-port-3x) below); 3.0.0 is still to be tagged. Run `composer update`
  in `dev/` after switching to `main` from the 2.x worktree's setup, so it installs Kirby 6.
- `2.x` is the **Kirby 5 line**, cut from `v2.0.1` on 2026-11-30: bug and security fixes only,
  tagged `v2.0.x` on that branch. Its DEVELOPMENT.md covers releasing from it.
- Branches are named after the plugin's major version, not Kirby's. Composer reads `2.x` as
  `2.x-dev`, so `^2.0@dev` finds it with no `branch-alias`. The Kirby version goes in the
  README table and release titles instead.
- One Panel bundle can't serve both Vue 2 and Vue 3, so no release spans Kirby 5 and 6.
  **Never merge one branch into the other.** A fix both lines need goes in twice: commit it
  on one branch, then `git cherry-pick` it onto the other.
- Work on 2.x in a second worktree, so each checkout keeps its own `dev/vendor`:

  ```bash
  git worktree add ../2026-sliderPlugin-2x 2.x
  ```

- `.github/dependabot.yml` covers both lines, because Dependabot reads it from `main` only.
  Each line ignores the other's majors.

## How this repo is laid out

The repo root is **only the plugin** — the files Kirby loads and the files a consumer
downloads. It has no test suite, no dev dependencies and no build scripts in its
`composer.json`.

Everything needed to develop the plugin lives in **`dev/`**: its own Composer project, its own
Kirby install, and the Pest suite. That folder is a normal Kirby project layout (`kirby/`,
`vendor/`, and optionally `site/` and `content/` at its root), so nothing site-shaped leaks
into the plugin.

```text
slider-block/
├── index.php  index.js  index.css     ← plugin entry + built Panel bundle
├── assets/dist/                      ← built frontend bundle (committed)
├── assets/  blueprints/  classes/  snippets/
├── src/                              ← Panel Vue source (built into index.js)
├── src/frontend/                     ← frontend source (built into assets/dist)
├── composer.json                     ← plugin manifest only, no dev tooling
└── dev/                              ← the whole development environment
    ├── composer.json                 ← getkirby/cms + pestphp/pest
    ├── phpunit.xml
    ├── tests/
    ├── index.php  site/              ← visual test site scaffold (tracked)
    ├── kirby/  vendor/               ← generated, gitignored
    └── content/  media/              ← your images + Panel data, gitignored
```

`dev/` is tracked so the suite is versioned alongside the code it tests, but
`.gitattributes` marks it `export-ignore`, so consumers who `composer require` the plugin
never receive it.

---

## Prerequisites

- PHP ≥ 8.3
- Composer
- Node ≥ 24 (`nvm use` reads `.nvmrc`) — only if you are changing the Panel component (`src/`). kirbyup 4 needs it

---

## Setup

```bash
git clone https://github.com/ianhobbs/slider-block.git slider-block
cd slider-block/dev
composer install
```

That installs Kirby into `dev/kirby/` (Kirby depends on `getkirby/composer-installer`, which
places `type: kirby-cms` packages there) and Pest into `dev/vendor/`.

**The plugin root needs no `composer install`.** Its only dependency is the installer that
consumers use to place the plugin in `site/plugins/`.

### Kirby MCP (agent tooling)

`bnomei/kirby-mcp` is a dev dependency of `dev/`. It lets an agent (Claude Code, Cursor, Codex)
inspect and **run** the dev site — read blueprints, render a page, eval in a live Kirby context —
instead of reasoning about the plugin from source alone. It is not part of the test suite: Pest
can't call MCP, and the plugin never ships it (`dev/` is `export-ignore`d).

`composer install` pulls the package; one command generates the rest:

```bash
cd dev
vendor/bin/kirby-mcp install --project=.
```

That writes `dev/.kirby-mcp/mcp.json` and 24 runtime commands into `dev/site/commands/mcp/`.
Both are generated and gitignored — rerun the installer after updating the package.

The server itself is already registered for Claude Code in the repo-root `.mcp.json`:

```json
{ "mcpServers": { "kirby": { "command": "dev/vendor/bin/kirby-mcp", "args": ["--project=dev"] } } }
```

Paths are relative to the repo root, so run your agent from there, not from `dev/`.

> Eval and CLI tools reach a real runtime. `.kirby-mcp/mcp.json` ships with an empty CLI
> allow-list and eval gated behind `KIRBY_MCP_ENABLE_EVAL=1` — leave it that way unless you
> need it for a specific debugging session.

## Run the tests

```bash
cd dev
composer test              # 87 tests
composer test:coverage     # requires xdebug or pcov
```

The suite never touches a real Kirby site. `dev/tests/bootstrap.php` loads Kirby from
`dev/kirby/`, registers the plugin by requiring the repo root's `index.php` directly, and
boots Kirby against the fixture roots in `dev/tests/fixtures/`. No symlink, no content, no
Panel account.

### What is tested

| Suite | File | Covers |
|---|---|---|
| Plugin | `tests/Feature/PluginTest.php` | Registration, version, blueprints, snippets, icon; guards against re-adding a `thumbs` extension or a custom field type |
| Blueprint | `tests/Feature/BlueprintTest.php` | YAML validity, tabs, field types, conditional `when:` logic |
| Block model | `tests/Feature/BlockModelTest.php` | `jsConfig`, `imgSizes`, `aspectStyle`, `sliderHeight`, native-mode thumbs, `uid` |
| Snippet | `tests/Feature/SnippetTest.php` | HTML output, aria roles, JS config JSON, fixed height, nav/pagination, caption colour/placement/type |
| Layout | `tests/Feature/LayoutTest.php` | The block **in its real host**: a layout field. Column detection, column-aware `sizes`, the one-block-per-row rule, blocks down a page, id collisions, once-per-page asset injection, themed wrappers |

### The layout fixture

`dev/tests/fixtures/site/blueprints/fields/layout.yml` is a copy of a typical host site's
layout field — themes in `settings`, the column ratios editors actually pick, and `slider`
among its `fieldsets`. The fixture page blueprint extends it, so `LayoutTest` can resolve the
block's blueprint the way the Panel does and render blocks from inside real `LayoutColumn`
objects rather than in isolation.

Keep it in step with the host site's field if that changes shape — it's the only place the
suite sees the block in context.

### Test helpers

`dev/tests/Pest.php` provides these global helpers:

```php
// Create a block with default slider content — override any field
$block = makeBlock(['effect' => 'fade', 'loop' => 'true']);

// Render the snippet and return HTML
$html = renderBlock($block);

// Build one layout row: columns of the given widths, each holding slider blocks
$layouts = makeLayout([
    ['width' => '1/3', 'blocks' => [['effect' => 'fade', 'slides' => [...]]]],
    ['width' => '2/3', 'blocks' => []],
], theme: 'card-blocks');

// Several rows — the supported "blocks down a page" arrangement
$layouts = makeLayoutRows([
    sliderRow('Hero'),                 // one row, one full-width block
    sliderRow('Feature', '8/12'),      // …in an 8/12 column
]);

// Render it the way a host layout template does (themed row → columns → blocks)
$html = renderLayout($layouts);

// The first block as a model, for computed values that never reach the markup
expect(firstSlider($layouts)->columnSpan())->toBe(8);
```

Structure fields (like `slides`) are passed as PHP arrays — the helpers YAML-encode them
automatically, matching how Kirby stores content on disk.

`makeLayout()` / `makeLayoutRows()` build the layouts **through a content field**, not through
`Layouts::factory()` directly. That matters: the field is how a block finds its own column
again (`SliderBlock::layoutContext()`), and without it every block looks full-width.

Two per-request caches need clearing between tests that touch them — asset injection
(`SliderBlock::forgetAssets()`) and the layout scan (`SliderBlock::forgetLayoutScans()`).
`LayoutTest` does both in `beforeEach`.

### The visual dev site

`dev/site/` renders the layout field with a minimal 12-column grid and the four themes from the
field's settings, so column widths, stacking and the one-per-row rule are all visible in a
browser at `localhost:8000`. The grid CSS lives in the dev template only — **the plugin ships no
layout CSS**; the host site owns that. The dev grid stacks at `768px`, matching the plugin's
default `stackBreakpoint`, so the `sizes` hint and the CSS agree.

Keep the `makeBlock()` defaults in sync with the blueprint. Fields left in there after being
removed from `blueprints/blocks/slider.yml` will silently keep dead code paths alive and make
tests pass against behaviour that can no longer be reached.

### Notes on `Plugin::version()`

Kirby's `Plugin::version()` reads from the plugin's `composer.json` or Composer's
`installed.json`. We intentionally omit a `"version"` field from `composer.json` (Packagist
reads versions from git tags only), so `Plugin::version()` returns `null` in development.

In production — when someone installs via `composer require ianhobbs/slider-block` —
Composer writes the resolved tag version to `installed.json` and the Panel displays it.

Tests assert the version via `$plugin->extends()['version']`, which reads the `'version'` key
set in `index.php`'s `Kirby::plugin()` call.

---

## The visual test site

The automated suite covers logic and markup. For Panel UI, real images and Swiper behaviour in
a browser, `dev/` doubles as a working Kirby site. Its scaffold is tracked, so there is nothing
to create:

```bash
cd dev
composer install
composer start          # php -S localhost:8000 kirby/router.php
```

Open `http://localhost:8000/panel` and create an account.

On a fresh clone the frontend returns 404 until a page exists — `content/` is gitignored, so
no page ships with the repo. In the Panel, add a page from the site's Pages section (template
**Dev Home**), then add a Slider block and upload images. `/` renders it from then on.

Content is deliberately not tracked: Kirby rewrites the page's `.txt` on every Panel edit, so
a committed seed page would show as permanently modified — and uploaded images would follow it
into the repo.

What's tracked: `index.php`, `site/blueprints/`, `site/templates/`, `site/config/` and the
`site/plugins/slider-block` symlink. What never is: `content/`, `media/`,
`site/accounts/`, `site/sessions/`, `site/cache/` — your images and Panel credentials stay on
your machine.

The symlink target is relative (`../../..` → the repo root), so the plugin loads exactly the
way it will on a real site, asset injection and media publishing included. Git stores it as a
symlink and recreates it on clone. (On Windows, symlinks need Developer Mode or an elevated
shell.)

`composer start` uses **Kirby's own `router.php`** — it sets
`$_SERVER['SCRIPT_NAME'] = '/index.php'`, which Kirby needs to parse request paths. A
hand-rolled router that omits this serves `/` fine but 404s every `/media/plugins/...` asset
URL.

### Visual checklist

- [ ] Slider Block appears in the block picker, with its custom icon
- [ ] The edit drawer opens with all five tabs (Slides, Layout, Animation, Controls, Touch & Input)
- [ ] A slide with image, heading, subtext and CTA saves and renders
- [ ] Collapsed block preview shows slide count, height and effect
- [ ] Navigation arrows and pagination appear when enabled
- [ ] Autoplay, loop and effect settings behave as configured
- [ ] Slides keep their source aspect ratio; setting Fixed Height overrides it
- [ ] Text-only slides do not collapse when Fixed Height is set

---

## Asset builds

There are **two** builds, both pre-built and committed. End users never need Node.

```bash
npm install
npm run build            # both of the below
npm run build:panel      # src/index.js       → index.js / index.css  (plugin root)
npm run build:frontend   # src/frontend/*     → assets/dist/*
npm run dev              # kirbyup dev server, hot-reloads on src/ changes; writes index.dev.js
```

### Frontend bundle — `src/frontend/` → `assets/dist/`

`assets/dist/slider-block.js` and `.css` are what the snippet loads on the site. Each bundles
**Swiper 14.4.0 (MIT)** with the block's own code, via esbuild.

Edit the sources, never the output:

| Source | Purpose |
|---|---|
| `src/frontend/slider-block.js` | Init logic **and** the Swiper module registration |
| `src/frontend/slider-block.css` | The block's own rules — this is the file the tests assert against |
| `src/frontend/slider-block.entry.css` | Chooses which Swiper stylesheets come along |

Two things to know before changing it:

- **Swiper is imported inside `slider-block.js`, not from a separate entry.** Static imports
  are hoisted, so an entry that imported the init module *and then* assigned `window.Swiper`
  would run the init first and find nothing there.
- **Adding a Swiper feature means registering its module.** Only the ten the block can use are
  compiled in. A config key whose module is missing fails silently — Swiper ignores options it
  has no module for, so the feature simply does nothing rather than erroring. If you add a
  Panel effect, add its module and its stylesheet.

`assets/dist/` is committed deliberately: a Composer install has no build step, so an
uncommitted or stale bundle ships a plugin whose frontend does nothing. Note that the root
`.gitignore` scopes its Node `dist/` rule to `/dist/` for exactly this reason.

### Panel bundle — `src/` → `index.js` / `index.css`

The plugin root is the only location Kirby auto-loads Panel assets from.

Built with [kirbyup](https://github.com/johannschopplich/kirbyup), the official Kirby Panel
plugin bundler. kirbyup 4 builds an ES module that imports `vue` from the Panel's own Vue 3
runtime (Kirby 6 provides it through an import map) instead of shipping a second copy of Vue.

`npm run dev` writes `index.dev.js`, and Kirby 6 loads that **instead of** `index.js` whenever it
exists. It's gitignored; delete it after a dev session, or the Panel keeps running the dev
build.

When you remove a field from the blueprint, check `src/SliderBlock.vue` for computed properties
still reading it — the Panel preview fails silently, falling back to a default that no longer
matches what the frontend renders.

---

## The 1.x compatibility surface

2.0.0 renamed everything the plugin owns. What a site has already *saved* could not be renamed
with it — its content files, the images it uploaded, templates it maintains — so each of those
is read under both names. The fallbacks are deliberately all in one place per layer:

| Layer | Where | What it covers |
|---|---|---|
| Block type, blueprints, snippets, class | `index.php` | `swiper` block type + `blocks/swiper`, `files/swiper-image`, `class_alias()` for `IanHobbs\Swiper\SwiperBlock` |
| Named srcsets / thumb presets | `SliderBlock::resolveThumbName()` | `swiper-horiz`, `swiper-vert`, `swiper-lqip-*` |
| Content keys | `SliderBlock::heightValue()` | `slider_height`, `slider_height_unit` |
| Panel preview | `src/SliderBlock.vue` | the same two content keys, and the `swiper` block registration in `src/index.js` |
| Frontend markup | `src/frontend/slider-block.js` | `.swiper-block`, `data-swiper-config`, `window.initSwiperBlocks`, `el._swiperInstance` |

`dev/tests/Feature/LegacyCompatTest.php` is the contract for all of it — retiring the 1.x line
means deleting that file and the code it names, together and deliberately.

Two things have **no** fallback, both deliberate. **Option keys** follow the package name, so a
site must move its own `config.php` keys to `ianhobbs.slider-block.*`; an old key is ignored and
the option returns to its default. **CSS class names** are the site's to fix too: anything
overriding `.swiper-block` or `--swiper-block-*` must rename its selectors. Swiper's own classes
are untouched.

Asset URLs moved with the plugin id to `/media/plugins/ianhobbs/slider-block/`, which breaks a
template that hardcoded the old path rather than resolving it through `$plugin->asset()`.

---

## Kirby 6 port (3.x)

Done on `feat/kirby6`, 2026-11-30, against Kirby 6.0.0 (PHP 8.4). What changed, and why:

- **`$field->url()` is gone.** Kirby 6 dropped the `url()` alias for `toUrl()`. The slide's CTA
  link now uses `toUrl()`, which exists in Kirby 5 too, escaped with `esc()` as Kirby's own
  image block does. It was the only failing test on Kirby 6.
- **Files inside a structure reach the Panel as UUIDs.** In a block, a files field nested in the
  `slides` structure arrives as `["file://…"]`, not as file objects with a `url`, so the
  preview thumbnails were blank. `SliderBlock.vue` now resolves them with one
  `$panel.get('items/files', { query: { items } })` call, the request Kirby's own files-field
  preview uses, and caches the result.
- **Toolchain:** kirbyup `^4.0.0` (vite 8, Vue 3.5), Node 24 (`.nvmrc`). The `overrides` block
  is gone: it pinned vite 6 for the Vue 2 plugin and was holding kirbyup 4 on the wrong vite.
  kirbyup 4 renamed `serve` to `dev`.
- **Pin and switch-off:** `composer.json` has `"conflict": {"getkirby/cms": "<6.0.0 || >=7.0.0"}`
  and `extra.kirby.compatible: "^6.0"`; checked both ways with a path repository (Kirby 5
  conflicts, Kirby 6 installs). ZIP and git-clone installs never see that rule, so
  `classes/Compat.php` makes `index.php` register nothing on any other Kirby and log why
  (`CompatTest`, and a CI job that loads the plugin on a bare Kirby 5).
- **CI:** `.github/workflows/tests.yml` runs Kirby 6 · PHP 8.3 and 8.5, plus the Kirby 5
  switch-off check.
- **Unchanged and checked:** the Options API component, `k-icon`, `@dblclick="open"` and every
  Panel CSS variable it uses all carry over. The frontend bundle doesn't depend on Kirby and
  builds byte-identical to 2.0.3's.

Checked in the browser on Kirby 6.0.0: the preview shows all thumbnails, slide count, height,
effect and autoplay; the drawer opens with all five tabs and the slide form with its file;
the page renders the slider (Swiper initialised, fade + autoplay, all images loaded); no
console errors or Vue warnings. A 1.x `swiper` block also previews and edits, **if** the
layout field's `fieldsets` lists `swiper` — otherwise its drawer is empty, on Kirby 5 too.

Also fixed on the way, and worth cherry-picking to `2.x`: the Controls tab asked for an icon
called `panel`, which neither Kirby 5 nor 6 has; it's `settings` now.

## Release checklist

This is the short form. The tick-box procedure with every command is
[`maintenance/CHECKLIST.md`](maintenance/CHECKLIST.md).

1. Update the version in all four places it is written: `'version' => 'x.y.z'` in
   `index.php`, `"version"` in `package.json` and `package-lock.json` (twice — the root
   object and `packages.""`), and the expected value in
   `dev/tests/Feature/PluginTest.php`
2. `cd dev && composer test` — all tests must pass
3. `npm run build` if anything under `src/` changed, and commit the output —
   `index.js` / `index.css` for the Panel, `assets/dist/` for the frontend
4. Check the README still matches the blueprint — fields removed from
   `blueprints/blocks/slider.yml` have to leave the docs too
5. Commit everything, **then** tag — the tag must contain the version bump:

   ```bash
   git tag -a vx.y.z -m "vx.y.z — summary"
   git push origin main --follow-tags
   ```

6. Verify the tag is what you think it is:

   ```bash
   git show vx.y.z:index.php | grep version
   git archive --format=tar vx.y.z | tar -t     # no dev/, no src/
   ```

Packagist picks up the new tag automatically. Do **not** add a `"version"` field to
`composer.json` — Packagist reads versions from git tags only.

The package was renamed in 2.0.0. Packagist keys packages by the `name` in `composer.json`, not
by repository URL, so `ianhobbs/slider-block` is a **separate Packagist package** and has to be
submitted once; the 1.x package should then be marked abandoned with this one as its
replacement, so `composer require` on the old name points people here. The GitHub repository
redirects from its old URL, so existing clones and the old package's `source` URL keep
resolving.
