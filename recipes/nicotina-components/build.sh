#!/usr/bin/env bash
# nicotina-components: the components and their libraries, and each component addressable as
# cvc://components/nicotina/<name>.ari. Nothing to compile.
set -euo pipefail

: "${CVC_SOURCE_DIR:?CVC_SOURCE_DIR must be set}"   # the nicotina repo root (vendored)
: "${CVC_INSTALL_DIR:?CVC_INSTALL_DIR must be set}"

SRC="${CVC_SOURCE_DIR}/share/nicotina"
SHARE="${CVC_INSTALL_DIR}/share/nicotina"
CVC="${CVC_INSTALL_DIR}/share/libcvc/ariadne/components/nicotina"
DOC="${CVC_INSTALL_DIR}/share/doc/nicotina-components"
rm -rf "${SHARE}/components" "${SHARE}/ui" "${CVC}"
install -d "${SHARE}/components" "${SHARE}/ui" "${CVC}" "${DOC}"
install -m 0644 "${SRC}"/components/*.ari "${SHARE}/components/"
install -m 0644 "${SRC}"/ui/*.ari "${SHARE}/ui/"
install -m 0644 "${SRC}/site.ari" "${SHARE}/site.ari"

# Each component again where cvc:// finds it, its relative imports pointed back at share/nicotina:
# "- ../x" (share/nicotina/x) and "- x.ari" (a sibling component) in its import: list. A load: of it
# needs the whole document (its init:, on_tick: and root:), so it's a copy, not an import.
up=../../../../nicotina
for f in "${SRC}"/components/*.ari; do
  name=$(basename "$f")
  awk -v up="$up" '
    /^import:/ { inimp = 1; print; next }
    inimp && /^[^ #]/ { inimp = 0 }
    inimp && /^  - \.\.\// { sub(/^  - \.\.\//, "  - " up "/"); print; next }
    inimp && /^  - [A-Za-z0-9_-]+\.ari/ { sub(/^  - /, "  - " up "/components/"); print; next }
    { print }
  ' "$f" >"${CVC}/${name}"
done

install -m 0644 "${CVC_SOURCE_DIR}/LICENSE" "${DOC}/"
install -m 0644 "${CVC_SOURCE_DIR}/docs/COMPONENTS.md" "${DOC}/"
echo "cvcpkg: installed nicotina-components -> ${SHARE}/components, ${SHARE}/ui, ${CVC}"
