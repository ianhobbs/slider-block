# Maintenance — the 2.x line (Kirby 5)

`2.x` is the Kirby 5 / Vue 2 line of slider-block. It gets **bug and security fixes only**,
released as `v2.0.x`. New features, Kirby 6 and Vue 3 work go on `main` (the 3.x line).
This follows the same model as Cloudflare Tools (`1.x` = Kirby 5, `main` = Kirby 6).

**For a release, work through [CHECKLIST.md](CHECKLIST.md).** This README explains the
rules behind it, and `release.sh` is an optional helper that runs the same steps and checks.
`main` has its own copy of this folder for the 3.x line. `.gitattributes` keeps it out of the
package Composer installs.

## The rules

1. **Let CI run before you tag.** Make release changes on a branch and merge them with a PR, so
   the tests (Kirby 5 · PHP 8.3 and 8.5) run first. Nothing enforces this; the checklist does.
   v2.0.2 shipped broken because it was committed straight to `2.x` and tagged before CI ran.
2. **Never merge `main` into `2.x`, or `2.x` into `main`.** One Panel bundle can't serve Vue 2
   and Vue 3. A fix both lines need goes in twice, by `git cherry-pick -x`.
3. **Tag only after the PR is merged**, on the merged commit on `origin/2.x`. A squash merge
   creates a new commit, so a tag cut before merging points at a commit that never reaches `2.x`.
4. **Never move or delete a published tag.** Packagist has already published it and sites' `composer.lock`
   files point at its commit. Fix forward with the next `2.0.x`, then mark the bad one
   (`release.sh supersede`).
5. **A Swiper bump isn't a release until the bundle is rebuilt.** The `swiper` version in
   `package.json` is only a build input. What sites get is `assets/dist/`, which has to be
   rebuilt and committed.
6. Keep `2.x` on Kirby 5 tooling: kirbyup 3.x, Vue 2, `getkirby/cms ^5` and Kirby MCP 1.x in
   `dev/`. Dependabot's `2.x` entries (configured on `main`) already block the majors.

## Setup (once)

Work on 2.x in its own worktree, so its `dev/vendor` stays on Kirby 5 while `main` uses Kirby 6:

```bash
git worktree add ../2026-sliderPlugin-2x 2.x
cd ../2026-sliderPlugin-2x
npm ci
(cd dev && composer install)
```

The script also needs `gh` (logged in), `node`, `php`, `composer`, `perl` and `curl`.

## Releasing 2.0.x with the script

`release.sh` is the same file on both branches. `line.sh` is the only file here that differs
(`BRANCH=2.x`, `MAJOR=2`, Kirby 5, kirbyup 3). Fix the script on one branch and cherry-pick the
fix to the other, but leave `line.sh` alone.

From the 2.x worktree root. Each step stops with a clear error if anything is off.

```bash
maintenance/release.sh status                                    # where 2.x stands
maintenance/release.sh prepare 2.0.4 "fix caption overflow"      # branch, bump, rebuild, test, commit
maintenance/release.sh pr      2.0.4                             # push, open PR into 2.x, wait for CI
gh pr merge <url> --squash --delete-branch                       # you merge
maintenance/release.sh publish 2.0.4 "fix caption overflow"      # tag merged commit, push, GitHub Release
maintenance/release.sh verify  2.0.4                             # re-check anytime
```

Put `DRY_RUN=1` in front of any command to print what it would push, tag or release
without doing it. Local steps (branching, building, testing, committing) still run.

What each command checks:

| Command | Does | Refuses when |
|---|---|---|
| `status` | Shows the version at `2.x`'s head, the latest tag, unreleased commits, CI, Swiper (bundled vs pinned vs installed), Kirby in `dev/`, and open PRs | — |
| `prepare X "summary"` | Creates `release/X` from `origin/2.x` (or from your fix branch if it's on top of it). Runs `npm ci`, then bumps **index.php, package.json, package-lock.json ×2, PluginTest and the README**. If Swiper changed, updates its version in the banners, index.php, README, DEVELOPMENT.md and LayoutTest. Rebuilds both bundles, runs the suite, commits | the tree isn't clean · the tag exists · X isn't newer · `dev/` isn't on Kirby 5 · `node_modules` and `package.json` disagree on Swiper · the build still says the old Swiper · tests fail |
| `pr X` | Pushes `release/X`, opens the PR into `2.x`, watches CI | you're not on `release/X` · CI fails |
| `publish X "summary"` | Tags `origin/2.x`'s head as `vX`, pushes the tag, creates the GitHub Release `vX (Kirby 5)` and marks it Latest, then runs `verify` | the version isn't X in all four places · the bundle and `package.json` disagree on Swiper · CI isn't green · the archive would ship `dev/` or `src/` |
| `verify X` | Checks a published tag: it's on `2.x`, the version matches everywhere, the bundle matches the pinned Swiper, the archive is clean, CI passed, a GitHub Release exists, Packagist lists it | (reports every problem, exits 1) |
| `supersede BAD GOOD` | Rewrites BAD's GitHub Release notes to "Do not use, superseded by GOOD" and clears its Latest flag | GOOD isn't released |

## Common jobs

### A bug fix

```bash
git fetch origin
git switch -c fix/caption-overflow origin/2.x
# … edit, then: (cd dev && composer test)
git commit -am "fix: caption overflow on narrow columns"
maintenance/release.sh prepare 2.0.4 "fix caption overflow on narrow columns"   # carries your fix commit
maintenance/release.sh pr 2.0.4
```

To land a fix now and release later, open a normal PR instead
(`git push -u origin fix/… && gh pr create --base 2.x`). Run `prepare` from a fresh `2.x` when
you're ready to release.

### A fix that's already on `main`

```bash
git fetch origin
git switch -c fix/xyz origin/2.x
git cherry-pick -x <sha-on-main>      # -x records where it came from
# resolve any conflicts. Vue 3 / Kirby 6-only code must not come across
(cd dev && composer test)
maintenance/release.sh prepare 2.0.5 "port: xyz"
```

### A Dependabot bump into `2.x` (e.g. Swiper)

Dependabot PRs change only `package.json` and the lock file. **Don't release them as they are.**

1. Merge the Dependabot PR into `2.x` once CI passes. If CI fails on a Swiper bump, that's
   expected: the bundle's banner check fails until the bundle is rebuilt.
2. Then `maintenance/release.sh prepare 2.0.N "bundle Swiper X.Y.Z"`. It sees that the installed
   Swiper differs from the bundled one, updates its version everywhere, and rebuilds `assets/dist/`.

### A security fix

As for a bug fix. Release it on its own, so the release notes name the fix. Also say whether `main` needs
the same fix, and cherry-pick it there.

## Doing it by hand

What the script runs, step by step, for when you need to do one part manually.
Replace `2.0.4` and the summary.

```bash
# ── prepare ─────────────────────────────────────────────────────────────────
git fetch origin --tags
git switch -c release/2.0.4 origin/2.x
npm ci
# version, in all four places
perl -pi -e "s/('version' => ')[^']+(')/\${1}2.0.4\${2}/" index.php
npm version 2.0.4 --no-git-tag-version          # package.json + package-lock.json (twice)
perl -pi -e "s/2\.0\.3/2.0.4/g" dev/tests/Feature/PluginTest.php
perl -pi -e "s/(\*\*Current release:\*\* )[0-9.]+/\${1}2.0.4/" README.md
# Swiper, only if it changed (e.g. 14.4.0 → 14.5.0)
perl -pi -e "s/Swiper 14\.4\.0/Swiper 14.5.0/g" package.json README.md DEVELOPMENT.md dev/tests/Feature/LayoutTest.php
perl -pi -e "s/Swiper \(v14\.4\.0/Swiper (v14.5.0/g" index.php
# rebuild and test
npm run build:frontend && npm run build:panel
head -c 40 assets/dist/slider-block.js          # must name the new Swiper
(cd dev && composer test)
git add -u && git commit -m "chore(release): 2.0.4 — summary (Kirby 5)"

# ── pr ──────────────────────────────────────────────────────────────────────
git push -u origin release/2.0.4
gh pr create --base 2.x --head release/2.0.4 --title "chore(release): 2.0.4 — summary (Kirby 5)" --body "…"
gh pr checks --watch
gh pr merge --squash --delete-branch

# ── publish (on the merged commit, never before) ────────────────────────────
git fetch origin
git show origin/2.x:index.php | grep "'version'"          # must say 2.0.4
git archive --format=tar origin/2.x | tar -t | grep -E '^(dev|src)/'   # must print nothing
git tag -a v2.0.4 -m "v2.0.4 — summary (Kirby 5)" origin/2.x
git push origin v2.0.4
gh release create v2.0.4 --verify-tag --latest --title "v2.0.4 (Kirby 5)" --notes "summary"

# ── after ───────────────────────────────────────────────────────────────────
curl -s https://repo.packagist.org/p2/ianhobbs/slider-block.json | grep -o '"v2\.0\.4"'
git branch -D release/2.0.4
```

## Bad releases (don't reuse, don't move)

| Version | What went wrong | Use instead |
|---|---|---|
| 1.5.0 | Tag cut one commit early; resolves to 1.4.4 content | 1.5.1 |
| 2.0.2 | Committed straight to `2.x` and tagged before CI. `swiper` bumped without rebuilding the bundle (JS still 14.3.0); `index.php`, lock file and PluginTest still said 2.0.1 | 2.0.3 |

## Packagist

Nothing to do per release. GitHub's webhook tells Packagist about each new tag, usually within a minute
(`release.sh verify` checks). The `2.x` branch also shows up as `2.x-dev`, so `^2.0@dev` finds
it with no `branch-alias`. Don't add a `"version"` field to `composer.json`: Packagist reads
versions from tags.

## When 2.x ends

Once 3.0.0 ships for Kirby 6, keep `2.x` for security fixes as long as Kirby 5 is supported.
After that, add an end-of-life line to the README on `2.x` and stop releasing. Leave the
branch and its tags in place.
