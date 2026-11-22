#!/usr/bin/env bash
# Install the lastshell greeter for greetd.   pkexec bash greeter/install.sh
# Rollback to ReGreet:  sudo cp /etc/greetd/config.toml.regreet /etc/greetd/config.toml
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "run as root"; exit 1; }
REPO=$(cd "$(dirname "$0")/.." && pwd)
DEST=/usr/local/share/lastshell-greeter
STATE=/var/lib/lastshell-greeter
LOOK=$STATE/look

# The desktop user whose look the login screen wears: the one who ran
# pkexec or sudo. tint's greeter hook, running as them, fills $LOOK.
OWNER=""
if [ -n "${PKEXEC_UID:-}" ]; then OWNER=$(id -nu "$PKEXEC_UID")
elif [ -n "${SUDO_USER:-}" ]; then OWNER=$SUDO_USER
fi

# a clean copy each time, so a part the greeter stopped using does not linger
rm -rf "$DEST"
install -d "$DEST/greeter/assets" "$DEST/overlays"
# the shared root module pieces the greeter imports via ".."
ROOT_PARTS=(Theme Chip ChipBody ChipRow Card ShellText PopText RowPlate LucideIcon Lucide ValueText)
for p in "${ROOT_PARTS[@]}"; do install -m 0644 "$REPO/$p.qml" "$DEST/"; done
install -m 0644 "$REPO"/services/Eco.qml "$DEST/"   # Theme's durations read Eco.active
printf '%s\n' 'singleton Theme 1.0 Theme.qml' 'Chip 1.0 Chip.qml' 'ChipBody 1.0 ChipBody.qml' \
               'ChipRow 1.0 ChipRow.qml' 'Card 1.0 Card.qml' 'ShellText 1.0 ShellText.qml' \
               'PopText 1.0 PopText.qml' 'RowPlate 1.0 RowPlate.qml' 'LucideIcon 1.0 LucideIcon.qml' \
               'singleton Lucide 1.0 Lucide.qml' 'ValueText 1.0 ValueText.qml' \
               'singleton Eco 1.0 Eco.qml' > "$DEST/qmldir"
# and the one modal part, via "../overlays"
install -m 0644 "$REPO"/overlays/{ModalFooter.qml,Hints.js} "$DEST/overlays/"
printf '%s\n' 'ModalFooter 1.0 ModalFooter.qml' > "$DEST/overlays/qmldir"
install -m 0644 "$REPO"/greeter.qml "$DEST/"
install -m 0644 "$REPO"/greeter/{Greeter.qml,hyprland-greeter.lua} "$DEST/greeter/"
install -m 0755 "$REPO"/greeter/sessions.sh "$DEST/greeter/"
install -m 0644 "$REPO"/greeter/assets/lucide.ttf "$DEST/greeter/assets/"

# greeter's HOME is "/" otherwise: give Quickshell and Hyprland somewhere
# writable. Others may pass through (not list) to reach look/.
install -d -o greeter -g greeter -m 0751 "$STATE"
install -d -o greeter -g greeter -m 0750 "$STATE/data" "$STATE/.local" "$STATE/.local/share"
# where hyprcursor and libXcursor ($HOME/.local/share/icons) and fontconfig
# ($XDG_DATA_HOME/fonts) find what the hook copies
link() { [ -d "$2" ] && [ ! -L "$2" ] && rm -rf "$2"; ln -sfn "$1" "$2"; chown -h greeter:greeter "$2"; }
link "$LOOK/icons" "$STATE/.local/share/icons"
link "$LOOK/fonts" "$STATE/data/fonts"

if [ -n "$OWNER" ]; then
    install -d -o "$OWNER" -g "$(id -gn "$OWNER")" -m 0755 "$LOOK" "$LOOK/icons" "$LOOK/fonts"
    HOME_DIR=$(getent passwd "$OWNER" | cut -d: -f6)
    HOOK=$HOME_DIR/.config/tint/hooks/greeter
    if [ -x "$HOOK" ]; then
        runuser -u "$OWNER" -- env HOME="$HOME_DIR" "$HOOK" && echo "look: copied $OWNER's scheme, shape and cursor to $LOOK"
    else
        echo "look: no $HOOK; the greeter falls back to Vague on black"
    fi
else
    echo "look: run through pkexec or sudo so $LOOK belongs to the desktop user"
fi

[ -e /etc/greetd/config.toml.regreet ] || cp -a /etc/greetd/config.toml /etc/greetd/config.toml.regreet
cat > /etc/greetd/config.toml <<CONF
[terminal]
vt = 1

[default_session]
command = "env HOME=$STATE XDG_CACHE_HOME=$STATE/cache XDG_CONFIG_HOME=$STATE/config XDG_DATA_HOME=$STATE/data start-hyprland -- --config $DEST/greeter/hyprland-greeter.lua"
user = "greeter"
CONF
echo "installed to $DEST; greetd will use it at the next login screen."
echo "rollback: sudo cp /etc/greetd/config.toml.regreet /etc/greetd/config.toml"
