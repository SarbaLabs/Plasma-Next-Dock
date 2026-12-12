#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
shopt -s globstar nullglob

# Include dynamically loaded pages and modules without maintaining a second
# resource list. Domain-qualified KDE messages keep their original catalogs.
options=(--package-name=plasma-next-dock --from-code=UTF-8 --keyword= --keyword=i18n --keyword=i18np:1,2
         -o "${podir:-po}/plasma-next-dock.pot")
"${XGETTEXT:-xgettext}" "${options[@]}" --language=JavaScript \
    qml/**/*.{qml,js} modules/**/*.{qml,js} data/**/*.qml
"${XGETTEXT:-xgettext}" "${options[@]}" --join-existing --language=C++ \
    src/**/*.{h,cpp} modules/**/*.{h,cpp}
