#!/bin/sh
# Prints what the clipboard holds: "files" + file URIs, "image" + a saved path, or "text".
dir=$1
types=$(wl-paste --list-types 2>/dev/null)
has() { printf '%s\n' "$types" | grep -q "^$1"; }
if has text/uri-list; then
    echo files
    wl-paste --no-newline --type text/uri-list
    exit
fi
# Office apps offer a picture of copied text too; text wins there.
if ! has text/plain; then
    for ext in png jpeg webp gif; do
        has "image/$ext" || continue
        umask 077
        mkdir -p "$dir" || exit 1
        find "$dir" -maxdepth 1 -type f -name 'paste-*' -mtime +30 -delete
        file=$dir/paste-$(date +%Y%m%d-%H%M%S-%N).$ext
        wl-paste --type "image/$ext" > "$file" || exit 1
        printf 'image\n%s\n' "$file"
        exit
    done
fi
echo text
