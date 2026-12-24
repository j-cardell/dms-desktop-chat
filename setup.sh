#!/bin/sh
# Runs when the shell starts: creates the chat's folders and says what is installed.
#   setup.sh <command>...   prints "app <handler>" and "bin <command>" for the ones found,
#   and "path <PATH>", which includes folders that only the login shell adds (npm, mise and so on)
here=$(cd "$(dirname "$0")" && pwd)
memory=$HOME/.desktop-memory
mine=${XDG_CONFIG_HOME:-$HOME/.config}/desktopChat
mkdir -p -m 700 "$memory"
mkdir -p "$memory/chats" "$memory/topics" "$mine"
[ -e "$memory/index.md" ] || cat > "$memory/index.md" <<END
# Desktop memory

Notes kept by the Desktop Chat in the bar: what was changed on this computer, what was decided and why, preferences, and unfinished work. Plain text, so any agent or person can use them, for example from a TTY when the desktop will not start.

- Dated details are in \`topics/\`. Newest entries are at the bottom of each file.
- How this desktop is put together: \`$here/guide.md\`, and run \`$here/facts.sh\`
- Notes can be out of date. The real files and settings decide what is true now.

## Topics

## Loose ends
END
[ -e "$mine/starters.sh" ] || cat > "$mine/starters.sh" <<'END'
# Your own starters for the empty chat, one per line:
#   say mine <icon> "<text>"
# Icons are Material Symbols names. Put a condition in front to show one only when it applies:
#   [ "$(date +%u)" = 5 ] && say mine backup "It's Friday. Is my backup up to date?"
END
for scheme in claude antigravity codex; do
    [ -z "$(xdg-mime query default "x-scheme-handler/$scheme" 2>/dev/null)" ] || echo "app $scheme"
done
shell=$(getent passwd "$(id -un)" | cut -d: -f7)
extra=$(timeout 4 "${shell:-sh}" -lic env </dev/null 2>/dev/null | sed -n 's/^PATH=//p' | tail -1)
PATH=$PATH${extra:+:$extra}
echo "path $PATH"
for name; do command -v "$name" >/dev/null 2>&1 && echo "bin $name"; done
exit 0
