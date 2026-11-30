# The release line this branch carries. The only file in maintenance/ that differs between
# branches: main = 3.x (Kirby 6), 2.x = Kirby 5. Sourced by release.sh.
BRANCH=2.x           # branch releases are cut from and tagged on
MAJOR=2              # plugin major version: tags are v2.y.z
KIRBY_MAJOR=5        # dev/ must run this Kirby; release titles say "(Kirby 5)"
KIRBYUP_MAJOR=3      # kirbyup 3 builds the Vue 2 Panel
VUE_MAJOR=2
