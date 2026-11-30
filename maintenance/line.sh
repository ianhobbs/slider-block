# The release line this branch carries. The only file in maintenance/ that differs between
# branches: main = 3.x (Kirby 6), 2.x = Kirby 5. Sourced by release.sh.
BRANCH=main          # branch releases are cut from and tagged on
MAJOR=3              # plugin major version: tags are v3.y.z
KIRBY_MAJOR=6        # dev/ must run this Kirby; release titles say "(Kirby 6)"
KIRBYUP_MAJOR=4      # kirbyup 4 builds the Vue 3 Panel
VUE_MAJOR=3
