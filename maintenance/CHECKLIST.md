# Release checklist — 3.x (Kirby 6, `main` branch)

Work through this list from top to bottom for every 3.x release.
`release.sh` can do the ticked work for you (see README.md), but this list is the procedure.
Replace `3.0.1` and the summary. Kirby 5 releases (2.0.x) use the copy of this checklist on
the `2.x` branch.

## Once, before the first 3.x release (3.0.0)

The Kirby 6 port is done (2026-11-30). Before tagging 3.0.0:

- [x] Kirby 6 port done: `src/SliderBlock.vue` checked against the Kirby 6 `k-block` API (DEVELOPMENT.md, "Kirby 6 port")
- [x] `composer.json`: `"conflict": { "getkirby/cms": "<6.0.0 || >=7.0.0" }`, and the keywords say `kirby6`
- [x] `dev/`: `composer update`, so `dev/kirby` is Kirby 6. `php -r 'echo json_decode(file_get_contents("dev/kirby/composer.json"))->version;'`
- [x] CI on `main`: `.github/workflows/tests.yml` runs Kirby 6 · PHP 8.3/8.5 and a Kirby 5 switch-off check
- [x] Decide on the 1.x fallbacks (DEVELOPMENT.md, "The 1.x compatibility surface"), and `LegacyCompatTest.php` with them
- [x] README: requirements say Kirby 6, the version table says 3.x is released, the badge says Kirby 6
- [x] Version `3.0.0` everywhere (below). Mark a beta as a pre-release (`gh release create … --prerelease`)

## Before you start

- [ ] You're in the main checkout (not the 2.x worktree), and `git status` shows nothing uncommitted
- [ ] `git fetch origin --tags`, then `git log --oneline v3.0.0..origin/main` lists what this release ships
- [ ] `3.0.1` has never been tagged: `git tag -l v3.0.1` prints nothing. Never reuse a version

## On a release branch

- [ ] `git switch -c release/3.0.1 origin/main`
- [ ] `npm ci`
- [ ] Version `3.0.1` in all four places:
  - [ ] `index.php`: `'version' => '3.0.1'`
  - [ ] `npm version 3.0.1 --no-git-tag-version` (updates `package.json` and `package-lock.json` twice)
  - [ ] `dev/tests/Feature/PluginTest.php`: the test name and `toBe('3.0.1')`
  - [ ] `README.md`: `**Current release:** 3.0.1`
- [ ] If Swiper changed (`package.json` `"swiper"` differs from the first line of `assets/dist/slider-block.js`),
      update its version in the two `build:frontend` banners in `package.json`, in `index.php`, README,
      DEVELOPMENT.md and `dev/tests/Feature/LayoutTest.php`
- [ ] `npm run build:frontend && npm run build:panel`
- [ ] `head -c 40 assets/dist/slider-block.js` names the Swiper version in `package.json`
- [ ] `cd dev && composer test`: all pass
- [ ] `git add -u && git commit -m "chore(release): 3.0.1 — summary (Kirby 6)"`

## Merge

- [ ] `git push -u origin release/3.0.1`
- [ ] `gh pr create --base main` (or use the link git prints)
- [ ] CI is green on the PR (`gh pr checks --watch`)
- [ ] Merge it: **Squash and merge** on GitHub, or `gh pr merge --squash --delete-branch`

## Tag and release (only after the merge)

- [ ] `git fetch origin`
- [ ] `git show origin/main:index.php | grep "'version'"` says `3.0.1`
- [ ] `git archive --format=tar origin/main | tar -t | grep -E '^(dev|src|maintenance)/'` prints nothing
- [ ] `git tag -a v3.0.1 -m "v3.0.1 — summary (Kirby 6)" origin/main`
- [ ] `git push origin v3.0.1`
- [ ] `gh release create v3.0.1 --verify-tag --latest --title "v3.0.1 (Kirby 6)" --notes "summary"`

## After

- [ ] Packagist lists it: `curl -s https://repo.packagist.org/p2/ianhobbs/slider-block.json | grep -o '"v3\.0\.1"'`
- [ ] `git branch -D release/3.0.1`
- [ ] If it's a bug or security fix that Kirby 5 sites need too, `git cherry-pick -x <sha>` onto a branch
      from `origin/2.x` and release a 2.0.x with the checklist on that branch

## If something went wrong after tagging

Don't move or delete the tag: Packagist has already published it. Release the next 3.x with the fix, then
`gh release edit v3.0.1 --latest=false --notes "Do not use. Superseded by v3.0.2."`,
and add it to the bad-releases table in README.md.
