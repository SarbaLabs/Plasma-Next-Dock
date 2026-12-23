#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
for script in install.sh uninstall.sh Messages.sh; do bash -n "$script"; done

stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT
export XDG_CONFIG_HOME="$stage/config"
export PLASMA_NEXT_DOCK_PREFIX="$stage/usr"
DESTDIR="$stage" cmake --install "$1" --prefix /usr
share="$stage/usr/share"
entry="$share/applications/org.sarbalabs.PlasmaNextDock.desktop"
test -x "$stage/usr/bin/plasma-next-dock"
grep -Fx 'Exec="/usr/bin/plasma-next-dock"' "$entry"
grep -F "zkde_screencast_unstable_v1" "$entry"
test -s "$share/locale/fr/LC_MESSAGES/plasma-next-dock.mo"

# The Meta relay is the only Plasma widget shipped by the standalone dock.
widgets="$share/plasma/plasmoids"
relay="$widgets/org.sarbalabs.nextdock.launcherrelay"
shopt -s dotglob nullglob
packages=("$widgets"/*)
test "${#packages[@]}" -eq 1
test -s "$relay/metadata.json"
test -s "$relay/contents/ui/main.qml"
modules="$share/plasma-next-dock/modules"
test -s "$modules/org.sarbalabs.folders/Popup.qml"
mkdir "$modules/org.example.custom"
touch "$modules/org.example.custom/user-file"
bash uninstall.sh
test -f "$modules/org.example.custom/user-file"
test ! -e "$relay"
test ! -e "$entry"
test ! -e "$stage/usr/bin/plasma-next-dock"
remaining=("$modules"/org.sarbalabs.*)
test "${#remaining[@]}" -eq 0
