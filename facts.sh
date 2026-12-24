#!/bin/bash
# Describes this computer for the agents, so the guide does not have to assume anything.
#   facts.sh [folder]    file names are only listed if they are in the folder the user chose
readable=${1:-/nowhere}
readable=${readable%/}
config=${XDG_CONFIG_HOME:-$HOME/.config}
have() { command -v "$1" >/dev/null 2>&1; }
first() { for c; do have "$c" && { echo "$c"; return; }; done; }
short() { echo "${1/#$HOME/\~}"; }

echo "# This computer"
echo
echo "- System: $(. /etc/os-release 2>/dev/null; echo "${PRETTY_NAME:-Linux}"), packages with $(p=$(first pacman apt dnf zypper xbps-install emerge apk nix); echo "${p:-an unknown tool}")$(h=$(first paru yay); [ -z "$h" ] || echo ", AUR helper $h")"
echo "- Terminal: ${TERMINAL:-not set}. Login shell: $(basename "$(getent passwd "$(id -un)" | cut -d: -f7)"). File manager: $(xdg-mime query default inode/directory 2>/dev/null | sed 's/\.desktop$//')"
for dir in "$config/dms" "$config/DankMaterialShell"; do
    [ -d "$dir" ] && { echo "- DMS config folder: \`$(short "$dir")\`"; break; }
done
echo "- This chat's plugin folder: \`$(short "$(cd "$(dirname "$0")" && pwd)")\`"

files() { # folder: its config files, without backups
    case "$1/" in "$readable"/*) ;; *) echo "in \`$(short "$1")\`, which needs the user's OK to read"; return ;; esac
    find "$1" -maxdepth 2 -type f \( -name '*.lua' -o -name '*.conf' -o -name '*.kdl' \) 2>/dev/null | sort | head -40 | while IFS= read -r f; do echo "\`$(short "$f")\`"; done | paste -sd, | sed 's/,/, /g'
}

if [ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]; then
    hypr=$config/hypr
    echo "- Compositor: $(hyprctl version 2>/dev/null | head -1 | cut -d' ' -f1,2)"
    echo "- Its config files: $(files "$hypr")"
    echo
    echo "## Hyprland"
    echo
    echo "- Start with the entry point, \`$(short "$hypr")/hyprland.$([ -e "$hypr/hyprland.lua" ] && echo lua || echo conf)\`; it shows which other files are loaded."
    echo "- Check what a key does first: \`hyprctl binds -j\`, plus the config. Tell the user if the key is taken."
    if [ -e "$hypr/hyprland.lua" ]; then
        echo "- This config is Lua: \`hl.unbind(\"SUPER + X\")\`, then \`hl.bind(\"SUPER + X\", hl.dsp.exec_cmd(\"...\"), { description = \"...\" })\`. The old \`bind = ...\` syntax does not work."
    fi
    if [ -d "$hypr/dms" ]; then
        echo "- \`$(short "$hypr/dms")\` is written by DMS. The user's keybinds go in its \`binds-user\` file, where only bind and unbind lines survive. Do not edit the others: gaps, borders, rounding, blur, monitors and colors come from DMS settings, so change them there."
    fi
    echo "- After a change: \`hyprctl reload\`, then \`hyprctl configerrors\`. Fix or revert if it reports anything."
elif [ -n "$NIRI_SOCKET" ]; then
    echo "- Compositor: $(niri --version 2>/dev/null)"
    echo "- Its config files: $(files "$config/niri")"
    echo
    echo "## niri"
    echo
    echo "- Start with \`$(short "$config")/niri/config.kdl\`. Look for the key in its \`binds\` before adding one, and tell the user if it is taken."
    [ ! -d "$config/niri/dms" ] || echo "- \`$(short "$config/niri/dms")\` is written by DMS. Prefer changing DMS settings."
    echo "- After a change: \`niri validate\`. niri reloads its config by itself."
else
    echo "- Compositor: ${XDG_CURRENT_DESKTOP:-unknown}. Find its config and how to check it before changing anything."
fi
