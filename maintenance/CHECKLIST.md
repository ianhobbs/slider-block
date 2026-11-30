# Release checklist — 2.0.x (Kirby 5, `2.x` branch)

Work through this list from top to bottom for every 2.0.x release.
`release.sh` can do the ticked work for you (see README.md), but this list is the procedure.
Replace `2.0.4` and the summary.

## Before you start

- [ ] You're in the 2.x worktree (`../2026-sliderPlugin-2x`), and `git status` shows nothing uncommitted
- [ ] `git fetch origin --tags`, then `git log --oneline v2.0.3..origin/2.x` lists what this release ships
- [ ] Only bug or security fixes are in it. Features go to `main` (3.x)
- [ ] `2.0.4` has never been tagged: `git tag -l v2.0.4` prints nothing. Never reuse a version

## On a release branch

- [ ] `git switch -c release/2.0.4 origin/2.x`
- [ ] `npm ci`
- [ ] Version `2.0.4` in all four places:
  - [ ] `index.php`: `'version' => '2.0.4'`
  - [ ] `npm version 2.0.4 --no-git-tag-version` (updates `package.json` and `package-lock.json` twice)
  - [ ] `dev/tests/Feature/PluginTest.php`: the test name and `toBe('2.0.4')`
  - [ ] `README.md`: `**Current release:** 2.0.4`
- [ ] If Swiper changed (`package.json` `"swiper"` differs from the first line of `assets/dist/slider-block.js`),
      update its version in the two `build:frontend` banners in `package.json`, in `index.php`, README,
      DEVELOPMENT.md and `dev/tests/Feature/LayoutTest.php`
- [ ] `npm run build:frontend && npm run build:panel`
- [ ] `head -c 40 assets/dist/slider-block.js` names the Swiper version in `package.json`
- [ ] `cd dev && composer test`: all pass
- [ ] `git add -u && git commit -m "chore(release): 2.0.4 — summary (Kirby 5)"`

## Merge

- [ ] `git push -u origin release/2.0.4`
- [ ] `gh pr create --base 2.x` (or use the link git prints)
- [ ] CI is green on the PR (`gh pr checks --watch`)
- [ ] Merge it: **Squash and merge** on GitHub, or `gh pr merge --squash --delete-branch`

## Tag and release (only after the merge)

- [ ] `git fetch origin`
- [ ] `git show origin/2.x:index.php | grep "'version'"` says `2.0.4`
- [ ] `git archive --format=tar origin/2.x | tar -t | grep -E '^(dev|src)/'` prints nothing
- [ ] `git tag -a v2.0.4 -m "v2.0.4 — summary (Kirby 5)" origin/2.x`
- [ ] `git push origin v2.0.4`
- [ ] `gh release create v2.0.4 --verify-tag --latest --title "v2.0.4 (Kirby 5)" --notes "summary"`

## After

- [ ] Packagist lists it: `curl -s https://repo.packagist.org/p2/ianhobbs/slider-block.json | grep -o '"v2\.0\.4"'`
- [ ] `git branch -D release/2.0.4`
- [ ] If `main` needs the same fix, `git cherry-pick -x <sha>` onto a branch from `origin/main`

## If something went wrong after tagging

Don't move or delete the tag: Packagist has already published it. Release the next 2.0.x with the fix, then
`gh release edit v2.0.4 --latest=false --notes "Do not use. Superseded by v2.0.5."`,
and add it to the bad-releases table in README.md.
