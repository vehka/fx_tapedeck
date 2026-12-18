#!/bin/sh
# Compiles fx and fx_tapedeck into a scratch sclang and runs test/units.scd.
# Needs sclang, scsynth, a JACK server (pipewire-jack is enough) and
# PortedPlugins in the SuperCollider extensions directory.
#
#   test/run_sc.sh [path/to/fx]
#
# TD_EXTRA_SC=<dir> adds a class directory, for UGen classes that are not
# installed (their plugins must be).
here=$(cd "$(dirname "$0")" && pwd)
fx=${1:-$here/../../fx}
work=$(mktemp -d)
cat > "$work/conf.yaml" <<EOF
includePaths:
    - $fx/lib
    - $here/../lib
${TD_EXTRA_SC:+    - $TD_EXTRA_SC
}excludePaths: []
postInlineWarnings: false
EOF
QT_QPA_PLATFORM=offscreen timeout 120 sclang -l "$work/conf.yaml" "$here/units.scd"
status=$?
rm -rf "$work"
exit $status
