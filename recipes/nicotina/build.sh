#!/usr/bin/env bash
# nicotina: the app's documents, the fleet's network policy and the launcher, beside
# nicotina-components (share/nicotina/components, ui, site.ari). Nothing to compile.
set -euo pipefail

: "${CVC_SOURCE_DIR:?CVC_SOURCE_DIR must be set}"   # the nicotina repo root (vendored)
: "${CVC_INSTALL_DIR:?CVC_INSTALL_DIR must be set}"

SRC="${CVC_SOURCE_DIR}/share/nicotina"
SHARE="${CVC_INSTALL_DIR}/share/nicotina"
DOC="${CVC_INSTALL_DIR}/share/doc/nicotina"
install -d "${CVC_INSTALL_DIR}/bin" "${SHARE}" "${DOC}"
install -m 0644 "${SRC}/main.ari" "${SRC}/nicotina.ari" "${SRC}/fleet.policy" "${SHARE}/"
install -m 0755 "${CVC_SOURCE_DIR}/bin/nicotina" "${CVC_INSTALL_DIR}/bin/nicotina"
install -m 0644 "${CVC_SOURCE_DIR}/bin/nicotina.cmd" "${CVC_INSTALL_DIR}/bin/nicotina.cmd"
install -m 0644 "${CVC_SOURCE_DIR}/LICENSE" "${CVC_SOURCE_DIR}/README.md" "${DOC}/"
echo "cvcpkg: installed nicotina -> ${SHARE}, ${CVC_INSTALL_DIR}/bin/nicotina"
