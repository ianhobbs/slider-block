# Maintenance — the 3.x line (Kirby 6, `main`)

`main` is the 3.x line of slider-block: Kirby 6, Vue 3 Panel, kirbyup 4. It isn't released yet.
The Kirby 5 line is the `2.x` branch, which takes bug and security fixes only and has its own
copy of this folder. Same model as Cloudflare Tools.

**For a release, work through [CHECKLIST.md](CHECKLIST.md).** `release.sh` is an optional
helper that runs the same steps and refuses to tag anything that would ship broken.
`.gitattributes` keeps this folder out of the package Composer installs.

## The rules

1. **Let CI run before you tag.** Make release changes on a branch and merge them with a PR, so
   the tests run first. Nothing enforces this; the checklist does. (`main` has no CI workflow
   until the Kirby 6 port; adding one is on the 3.0.0 list.)
2. **Never merge `main` into `2.x`, or `2.x` into `main`.** One Panel bundle can't serve Vue 2
   and Vue 3. A fix both lines need goes in twice, by `git cherry-pick -x`.
3. **Tag only after the PR is merged**, on the merged commit on `origin/main`. A squash merge
   creates a new commit, so a tag cut before merging points at a commit that never reaches `main`.
4. **Never move or delete a published tag.** Packagist has already published it. Fix forward with
   the next version, then mark the bad one (`release.sh supersede`).
5. **A Swiper bump isn't a release until the bundle is rebuilt.** What sites get is `assets/dist/`.

## The helper script

`release.sh` is the same file on both branches. `line.sh` is the only file here that differs:
it says which branch, plugin major and Kirby major this line is. Fix the script on one branch
and cherry-pick the fix to the other, but leave `line.sh` alone.

```bash
maintenance/release.sh status                                  # where main stands
maintenance/release.sh prepare 3.0.1 "fix caption overflow"    # branch, bump, rebuild, test, commit
maintenance/release.sh pr      3.0.1                           # push, PR into main, wait for CI
gh pr merge <url> --squash --delete-branch                     # you merge
maintenance/release.sh publish 3.0.1 "fix caption overflow"    # tag the merged commit, GitHub Release
maintenance/release.sh verify  3.0.1                           # re-check anytime
```

`DRY_RUN=1` in front of a command prints what it would push, tag or release without doing it.
Until the port lands, `prepare` refuses to run on `main`: `dev/` has to be on Kirby 6 and
kirbyup has to be 4.

## Bad releases (don't reuse, don't move)

| Version | What went wrong | Use instead |
|---|---|---|
| 1.5.0 | Tag cut one commit early; resolves to 1.4.4 content | 1.5.1 |
| 2.0.2 | Committed straight to `2.x` and tagged before CI. `swiper` bumped without rebuilding the bundle; `index.php`, lock file and PluginTest still said 2.0.1 | 2.0.3 |

## Packagist

Nothing to do per release: GitHub's webhook tells Packagist about each new tag. `main` shows up as
`dev-main` and `2.x` as `2.x-dev`. Don't add a `"version"` field to `composer.json`.
