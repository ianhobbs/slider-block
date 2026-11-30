#!/usr/bin/env bash
#
# release.sh — cut a release of slider-block from this branch's line.
#
# The line (branch, major version, Kirby major) is set in maintenance/line.sh, which is the
# only file that differs between main (3.x, Kirby 6) and 2.x (Kirby 5). Keep this script
# identical on both, so a fix to it can be cherry-picked across. Every release goes:
#
#   prepare  → branch release/X.Y.Z from origin/<branch>, bump the version in all four places,
#              sync the bundled Swiper version, rebuild both bundles, run the suite, commit
#   pr       → push the branch, open a PR into <branch>, wait for CI
#   (merge the PR on GitHub, squash)
#   publish  → tag the merged commit on origin/<branch>, push the tag, create the GitHub Release
#   verify   → re-check a published tag: version, contents, CI, Packagist
#
# Usage (from the checkout root; for 2.x that's the ../2026-sliderPlugin-2x worktree):
#
#   maintenance/release.sh status
#   maintenance/release.sh prepare 2.0.4 "fix caption overflow"
#   maintenance/release.sh pr      2.0.4
#   maintenance/release.sh publish 2.0.4 "fix caption overflow"
#   maintenance/release.sh verify  2.0.4
#   maintenance/release.sh supersede 2.0.2 2.0.3   # mark a bad release on GitHub
#
# DRY_RUN=1 prints every outward action (push, PR, tag, release) instead of running it.
# See maintenance/README.md for the full workflow and the manual equivalents.

set -euo pipefail

# shellcheck source=line.sh
. "$(cd "$(dirname "$0")" && pwd)/line.sh"   # BRANCH, MAJOR, KIRBY_MAJOR, KIRBYUP_MAJOR, VUE_MAJOR
KIRBY_LABEL="Kirby $KIRBY_MAJOR"   # goes in release titles
TEST_WORKFLOW_JOBS="Kirby" # CI check-run names start with this

# ── helpers ──────────────────────────────────────────────────────────────────

red()   { printf '\033[31m%s\033[0m\n' "$*"; }
green() { printf '\033[32m%s\033[0m\n' "$*"; }
bold()  { printf '\033[1m%s\033[0m\n' "$*"; }
die()   { red "✗ $*" >&2; exit 1; }
ok()    { green "✓ $*"; }
step()  { echo; bold "── $*"; }

# Outward actions go through run(), so DRY_RUN=1 shows them without doing them.
run() {
  if [ "${DRY_RUN:-0}" = "1" ]; then
    printf '  [dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

root=$(git rev-parse --show-toplevel 2>/dev/null) || die "not inside a git checkout"
cd "$root"
[ -f index.php ] && grep -q "ianhobbs/slider-block" index.php || die "not the slider-block repo root"

repo=$(gh repo view --json nameWithOwner -q .nameWithOwner 2>/dev/null) || die "gh is not logged in (gh auth login)"

# X.Y.Z with X = this line's major
check_version_format() {
  echo "$1" | grep -Eq "^$MAJOR\.[0-9]+\.[0-9]+\$" || die "version must look like $MAJOR.y.z (got '$1'); $BRANCH releases $MAJOR.x only"
}

# version_gt A B → true if A > B (numeric, three parts)
version_gt() {
  awk -v a="$1" -v b="$2" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) { if (x[i] + 0 > y[i] + 0) exit 0; if (x[i] + 0 < y[i] + 0) exit 1 }
    exit 1
  }'
}

current_version() { sed -nE "s/.*'version' => '([^']+)'.*/\1/p" index.php | head -1; }
bundled_swiper()  { head -c 200 assets/dist/slider-block.js | sed -nE 's/.*Bundles Swiper ([0-9.]+).*/\1/p'; }
# Read node_modules/<pkg>/package.json from disk: some packages' "exports" hide it from require().
pkg_version()     { node -p "JSON.parse(require('fs').readFileSync('node_modules/$1/package.json')).version" 2>/dev/null || echo "?"; }
installed_swiper(){ pkg_version swiper; }
declared_swiper() { node -p 'require("./package.json").devDependencies.swiper' 2>/dev/null || echo "?"; }
dev_kirby()       { php -r '$j = @json_decode(@file_get_contents("dev/kirby/composer.json")); echo $j->version ?? "none";'; }

# Read a file at a git revision (quoted so zsh/bash modifiers never touch "rev:path")
show() { git show "$1:$2"; }

# CI conclusions for the test jobs on a commit, e.g. "success success"
ci_conclusions() {
  gh api "repos/$repo/commits/$1/check-runs" \
    --jq "[.check_runs[] | select(.name | startswith(\"$TEST_WORKFLOW_JOBS\")) | (.conclusion // .status)] | join(\" \")"
}

require_clean_tree() {
  [ -z "$(git status --porcelain --untracked-files=no)" ] || die "working tree has uncommitted changes; commit or stash them first"
}

require_tools() {
  for t in git gh node npm php composer perl curl; do
    command -v "$t" >/dev/null || die "missing tool: $t"
  done
}

# Checks every place that must agree on the version, at a revision.
check_version_everywhere() { # rev version
  local rev=$1 v=$2 bad=0
  show "$rev" index.php | grep -q "'version' => '$v'"                       || { red "  index.php 'version' is not $v"; bad=1; }
  show "$rev" package.json | grep -q "\"version\": \"$v\""                  || { red "  package.json version is not $v"; bad=1; }
  [ "$(show "$rev" package-lock.json | grep -c "\"version\": \"$v\"")" -ge 2 ] || { red "  package-lock.json does not say $v twice"; bad=1; }
  show "$rev" dev/tests/Feature/PluginTest.php | grep -q "toBe('$v')"     || { red "  PluginTest does not expect $v"; bad=1; }
  return $bad
}

# The bundles must carry the Swiper version package.json pins.
check_swiper_everywhere() { # rev
  local rev=$1 want js css bad=0
  want=$(show "$rev" package.json | sed -nE 's/.*"swiper": "([0-9.]+)".*/\1/p')
  js=$(show "$rev" assets/dist/slider-block.js | head -c 200 | sed -nE 's/.*Bundles Swiper ([0-9.]+).*/\1/p')
  css=$(show "$rev" assets/dist/slider-block.css | head -c 200 | sed -nE 's/.*Bundles Swiper ([0-9.]+).*/\1/p')
  [ "$js" = "$want" ]  || { red "  slider-block.js bundles Swiper $js, package.json pins $want"; bad=1; }
  [ "$css" = "$want" ] || { red "  slider-block.css bundles Swiper $css, package.json pins $want"; bad=1; }
  [ "$(show "$rev" package.json | grep -o "Bundles Swiper $want" | wc -l | tr -d ' ')" = "2" ] \
    || { red "  build:frontend banners in package.json do not both say $want"; bad=1; }
  return $bad
}

# ── status ───────────────────────────────────────────────────────────────────

cmd_status() {
  git fetch -q origin --tags --prune
  local head latest
  head=$(git rev-parse --short "origin/$BRANCH")
  latest=$(git tag -l "v$MAJOR.*" --sort=-v:refname | head -1)
  step "slider-block $BRANCH"
  echo "  origin/$BRANCH head : $head  $(git log -1 --format=%s "origin/$BRANCH")"
  echo "  version at head    : $(show "origin/$BRANCH" index.php | sed -nE "s/.*'version' => '([^']+)'.*/\1/p")"
  echo "  latest v$MAJOR tag      : ${latest:-none}"
  local range="$latest..origin/$BRANCH"
  [ -n "$latest" ] || range="origin/$BRANCH~10..origin/$BRANCH"   # no tag on this line yet
  echo "  unreleased commits : $([ -n "$latest" ] && git rev-list --count "$range" || echo "all (no v$MAJOR tag yet)")"
  echo "  CI on head         : $(ci_conclusions "$(git rev-parse "origin/$BRANCH")")"
  echo "  this checkout      : $(git branch --show-current), version $(current_version)"
  echo "  Swiper             : bundled $(bundled_swiper) · package.json $(declared_swiper) · node_modules $(installed_swiper)"
  echo "  dev/ Kirby         : $(dev_kirby)"
  step "Open PRs into $BRANCH"
  gh pr list --base "$BRANCH" --json number,title,author -q '.[] | "  #\(.number) \(.title) [\(.author.login)]"'
  step "Commits on $BRANCH since ${latest:-the start (last 10)}"
  git log --oneline "$range" | sed 's/^/  /'
}

# ── prepare ──────────────────────────────────────────────────────────────────

cmd_prepare() {
  local new=${1:-} summary=${2:-}
  [ -n "$new" ] && [ -n "$summary" ] || die "usage: release.sh prepare $MAJOR.y.z \"one-line summary\""
  check_version_format "$new"
  require_tools
  require_clean_tree

  step "Preflight"
  git fetch -q origin --tags --prune
  git rev-parse -q --verify "refs/tags/v$new" >/dev/null && die "tag v$new already exists; pick the next version (never reuse or move a tag)"
  local head_version
  head_version=$(show "origin/$BRANCH" index.php | sed -nE "s/.*'version' => '([^']+)'.*/\1/p")
  version_gt "$new" "$head_version" || die "$new is not newer than $head_version on origin/$BRANCH"
  local k; k=$(dev_kirby)
  case "$k" in "$KIRBY_MAJOR".*) ok "dev/ runs Kirby $k" ;; *) die "dev/ has Kirby $k; this worktree must use Kirby $KIRBY_MAJOR (cd dev && composer install)" ;; esac
  ok "v$new is free and newer than $head_version"

  step "Branch release/$new from origin/$BRANCH"
  if git show-ref -q --verify "refs/heads/release/$new"; then
    die "branch release/$new already exists locally; delete it or finish it"
  fi
  # Run prepare from a fix branch that already sits on origin/<branch> and its commits ride along.
  # From anywhere else (the line's branch itself, another line, a stale branch) it starts there.
  local from; from=$(git branch --show-current)
  if [ -n "$from" ] && [ "$from" != "$BRANCH" ] && git merge-base --is-ancestor "origin/$BRANCH" HEAD 2>/dev/null \
     && [ "$(git rev-list --count "origin/$BRANCH..HEAD")" -gt 0 ]; then
    echo "  carrying $(git rev-list --count "origin/$BRANCH..HEAD") commit(s) from $from"
    git switch -q -c "release/$new"
  else
    git switch -q -c "release/$new" "origin/$BRANCH"
  fi
  git branch -q --unset-upstream 2>/dev/null || true
  ok "on release/$new"

  step "Install the locked toolchain"
  npm ci --no-audit --no-fund --loglevel=error >/dev/null
  case "$(pkg_version kirbyup)" in "$KIRBYUP_MAJOR".*) ;; *) die "kirbyup $(pkg_version kirbyup) installed; $BRANCH needs kirbyup $KIRBYUP_MAJOR (Vue $VUE_MAJOR)" ;; esac
  ok "npm ci (kirbyup $(pkg_version kirbyup), Swiper $(installed_swiper))"

  step "Bump version $head_version → $new"
  perl -pi -e "s/('version' => ')[^']+(')/\${1}$new\${2}/" index.php
  npm version "$new" --no-git-tag-version --allow-same-version >/dev/null   # package.json + lock (twice)
  perl -pi -e "s/\Q$head_version\E/$new/g" dev/tests/Feature/PluginTest.php
  perl -pi -e "s/(\*\*Current release:\*\* )[0-9.]+/\${1}$new/" README.md
  grep -q "'version' => '$new'" index.php && grep -q "toBe('$new')" dev/tests/Feature/PluginTest.php \
    && [ "$(grep -c "\"version\": \"$new\"" package-lock.json)" -ge 2 ] || die "version bump did not land in every file"
  ok "index.php, package.json, package-lock.json ×2, PluginTest, README"

  step "Sync the bundled Swiper version"
  local was now
  was=$(bundled_swiper); now=$(installed_swiper)
  [ "$now" = "$(declared_swiper)" ] || die "node_modules has Swiper $now but package.json pins $(declared_swiper); fix package.json"
  if [ "$was" != "$now" ]; then
    perl -pi -e "s/Swiper \Q$was\E/Swiper $now/g" package.json README.md DEVELOPMENT.md dev/tests/Feature/LayoutTest.php
    perl -pi -e "s/Swiper \(v\Q$was\E/Swiper (v$now/g" index.php
    ok "Swiper $was → $now in banners, index.php, README, DEVELOPMENT.md, LayoutTest"
  else
    ok "Swiper $now unchanged"
  fi

  step "Rebuild both bundles"
  npm run -s build:frontend >/dev/null
  npm run -s build:panel >/dev/null 2>&1
  [ "$(bundled_swiper)" = "$now" ] || die "assets/dist/slider-block.js still says Swiper $(bundled_swiper) after the build"
  git diff --quiet -- index.js index.css && ok "Panel bundle unchanged" || ok "Panel bundle rebuilt (src/ changed)"
  git diff --quiet -- assets/dist && ok "frontend bundle unchanged" || ok "frontend bundle rebuilt"

  step "Run the suite"
  (cd dev && composer test) | tail -3
  ok "suite passes"

  step "Commit"
  git add -u          # tracked files only: nothing untracked rides into a release
  git status --short | sed 's/^/  /'
  git commit -q -m "chore(release): $new — $summary ($KIRBY_LABEL)" \
    -m "Bundles Swiper $now. Version set in index.php, package.json, package-lock.json and PluginTest."
  ok "committed $(git rev-parse --short HEAD)"
  echo
  bold "Next: maintenance/release.sh pr $new"
}

# ── pr ───────────────────────────────────────────────────────────────────────

cmd_pr() {
  local new=${1:-}
  [ -n "$new" ] || die "usage: release.sh pr $MAJOR.y.z"
  check_version_format "$new"
  require_clean_tree
  [ "$(git branch --show-current)" = "release/$new" ] || die "switch to release/$new first"

  step "Push release/$new and open a PR into $BRANCH"
  run git push -u origin "release/$new"
  local title body url
  title=$(git log -1 --format=%s)
  body=$(cat <<EOF
Maintenance release for the $KIRBY_LABEL line.

$(git log --format='- %s' "origin/$BRANCH..HEAD")

Checked by \`maintenance/release.sh prepare\`:
- the version is $new in index.php, package.json, package-lock.json (×2) and PluginTest
- \`assets/dist/\` was rebuilt and bundles Swiper $(bundled_swiper), the version package.json pins
- the Pest suite passes locally on Kirby $(dev_kirby)

After merging (squash): \`maintenance/release.sh publish $new "<summary>"\`
EOF
)
  if [ "${DRY_RUN:-0}" = "1" ]; then
    run gh pr create --base "$BRANCH" --head "release/$new" --title "$title" --body "…"
    return
  fi
  url=$(gh pr create --base "$BRANCH" --head "release/$new" --title "$title" --body "$body")
  ok "$url"

  step "Waiting for CI"
  sleep 5
  gh pr checks "$url" --watch --fail-fast || die "CI failed; fix on release/$new and push again"
  ok "CI green"
  echo
  bold "Next: merge it (squash), then: maintenance/release.sh publish $new \"<summary>\""
  echo "  gh pr merge $url --squash --delete-branch"
}

# ── publish ──────────────────────────────────────────────────────────────────

cmd_publish() {
  local new=${1:-} summary=${2:-}
  [ -n "$new" ] && [ -n "$summary" ] || die "usage: release.sh publish $MAJOR.y.z \"one-line summary\""
  check_version_format "$new"

  step "Find the merged commit"
  git fetch -q origin --tags --prune
  git rev-parse -q --verify "refs/tags/v$new" >/dev/null && die "tag v$new already exists (run verify $new)"
  local sha; sha=$(git rev-parse "origin/$BRANCH")
  echo "  origin/$BRANCH = $(git log -1 --oneline "$sha")"

  step "Check the commit before tagging it"
  check_version_everywhere "$sha" "$new" || die "origin/$BRANCH does not carry $new everywhere; is the PR merged?"
  ok "version $new in all four places"
  check_swiper_everywhere "$sha" || die "bundle and package.json disagree on Swiper; run prepare again"
  ok "bundles match the pinned Swiper"
  local ci; ci=$(ci_conclusions "$sha")
  case "$ci" in
    "") die "no CI run on $sha yet; wait for it (gh run list -b $BRANCH)" ;;
    *failure*|*cancelled*|*timed_out*) die "CI on $sha: $ci" ;;
    *queued*|*in_progress*) die "CI on $sha still running ($ci); try again when it finishes" ;;
  esac
  ok "CI on $sha: $ci"
  [ "$(git archive --format=tar "$sha" | tar -t | grep -cE '^(dev|src)/')" = "0" ] || die "archive would ship dev/ or src/; check .gitattributes"
  ok "archive ships no dev/ or src/"

  step "Tag and release v$new"
  run git tag -a "v$new" -m "v$new — $summary ($KIRBY_LABEL)" "$sha"
  run git push origin "v$new"
  run gh release create "v$new" --verify-tag --latest \
      --title "v$new ($KIRBY_LABEL)" \
      --notes "$summary

Bundles Swiper $(show "$sha" package.json | sed -nE 's/.*"swiper": "([0-9.]+)".*/\1/p'). For $KIRBY_LABEL. Install with \`composer require ianhobbs/slider-block:^$MAJOR.0\`."
  [ "${DRY_RUN:-0}" = "1" ] && return
  ok "released v$new"

  cmd_verify "$new"

  echo
  bold "Tidy up:"
  echo "  git branch -D release/$new"
  echo "  git switch $BRANCH && git pull --ff-only    # if this checkout tracks $BRANCH"
}

# ── verify ───────────────────────────────────────────────────────────────────

cmd_verify() {
  local new=${1:-}
  [ -n "$new" ] || die "usage: release.sh verify $MAJOR.y.z"
  git fetch -q origin --tags --force
  local t="v$new" sha bad=0
  git rev-parse -q --verify "refs/tags/$t" >/dev/null || die "no tag $t"
  sha=$(git rev-list -n1 "$t")

  step "Verify $t ($(git log -1 --oneline "$sha"))"
  git merge-base --is-ancestor "$sha" "origin/$BRANCH" && ok "on origin/$BRANCH" || { red "  $t is not on origin/$BRANCH"; bad=1; }
  check_version_everywhere "$sha" "$new" && ok "version $new everywhere" || bad=1
  check_swiper_everywhere "$sha" && ok "bundles match the pinned Swiper" || bad=1
  [ "$(git archive --format=tar "$t" | tar -t | grep -cE '^(dev|src)/')" = "0" ] && ok "archive ships no dev/ or src/" || { red "  archive ships dev/ or src/"; bad=1; }
  local ci; ci=$(ci_conclusions "$sha")
  case "$ci" in *failure*|*cancelled*|"") red "  CI on $sha: ${ci:-none}"; bad=1 ;; *) ok "CI: $ci" ;; esac
  local rel latest
  if rel=$(gh release view "$t" --json name -q .name 2>/dev/null); then
    latest=$(gh api "repos/$repo/releases/latest" --jq .tag_name 2>/dev/null || true)
    ok "GitHub Release: $rel$([ "$latest" = "$t" ] && echo " (Latest)")"
  else
    red "  no GitHub Release for $t"; bad=1
  fi

  # Packagist picks the tag up from GitHub's webhook, usually within a minute.
  local i found=""
  for i in 1 2 3 4 5 6; do
    if curl -fsS "https://repo.packagist.org/p2/ianhobbs/slider-block.json" | grep -q "\"version\":\"$t\""; then found=1; break; fi
    [ "$i" = 6 ] || sleep 10
  done
  [ -n "$found" ] && ok "Packagist lists $t" || { red "  Packagist does not list $t yet (check https://packagist.org/packages/ianhobbs/slider-block)"; bad=1; }

  [ "$bad" = 0 ] && green "✓ $t is good" || die "$t has problems. Never move a published tag; fix forward with the next $MAJOR.y.z and run: release.sh supersede $new <next>"
}

# ── supersede ────────────────────────────────────────────────────────────────

cmd_supersede() {
  local bad=${1:-} good=${2:-}
  [ -n "$bad" ] && [ -n "$good" ] || die "usage: release.sh supersede <bad $MAJOR.y.z> <replacement $MAJOR.y.z>"
  gh release view "v$good" >/dev/null 2>&1 || die "v$good is not released yet; publish it first"
  step "Mark v$bad as superseded by v$good"
  run gh release edit "v$bad" --latest=false \
      --notes "**Do not use.** Superseded by [v$good](https://github.com/$repo/releases/tag/v$good). The tag stays so existing composer.lock files keep resolving."
  [ "${DRY_RUN:-0}" = "1" ] || ok "v$bad marked bad on GitHub; v$good stays Latest"
  echo "  Also add v$bad to the dud list in maintenance/README.md."
}

# ── main ─────────────────────────────────────────────────────────────────────

case "${1:-}" in
  status)    shift; cmd_status "$@" ;;
  prepare)   shift; cmd_prepare "$@" ;;
  pr)        shift; cmd_pr "$@" ;;
  publish)   shift; cmd_publish "$@" ;;
  verify)    shift; cmd_verify "$@" ;;
  supersede) shift; cmd_supersede "$@" ;;
  *) sed -n '3,27p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
