#!/bin/bash
# Sizes and clean-up of the chat's memory, for the settings page. Everything removed goes to the trash.
#   storage.sh size | trim | clear-chats | clear-memories      (trim: chats older than 90 days)
dir=${DESKTOP_MEMORY:-$HOME/.desktop-memory}
shopt -s nullglob
chats=("$dir"/chats/*.md)
topics=("$dir"/topics/*.md)
# Chats are named by date, so names sort and compare as dates.
cutoff=$(date -d '-90 days' +%F)
old=()
for f in "${chats[@]}"; do [[ $(basename "$f") < $cutoff ]] && old+=("$f"); done

row() { # kind, count, files...
    local kind=$1 count=$2 bytes=0; shift 2
    [ $# = 0 ] || bytes=$(cat -- "$@" 2>/dev/null | wc -c)
    printf '%s\t%s\t%s\n' "$kind" "$count" "$(awk -v b="$bytes" 'BEGIN { if (b < 1000) print b " bytes"; else if (b < 1e6) printf "%.0f KB\n", b/1e3; else printf "%.1f MB\n", b/1e6 }')"
}
bin() { [ $# = 0 ] || gio trash -- "$@"; }

case $1 in
size)
    row memories ${#topics[@]} "${topics[@]}"
    row chats ${#chats[@]} "${chats[@]}"
    row old ${#old[@]} "${old[@]}" ;;
trim) bin "${old[@]}" ;;
clear-chats) bin "${chats[@]}" ;;
clear-memories)
    # The index lists every topic, so a copy goes to the trash with them and its lists are emptied.
    copy="$dir/index-$(date +%F-%H%M%S).md"
    cp -p "$dir/index.md" "$copy" && bin "$copy" "${topics[@]}" &&
        sed -i -e '/^## Topics/,/^## Loose ends/{/^- /d}' -e '/^## Loose ends/,${/^- /d}' "$dir/index.md" ;;
*) exit 2 ;;
esac
