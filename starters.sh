#!/bin/bash
# Prints true-right-now conversation starters: kind <tab> icon <tab> text.
# Say only what the check proves: no guessed causes, no alarm, nothing assumed to be wrong.
# Kinds: loose (unfinished work), mine (~/.config/desktopChat/starters.sh), issue, idea, status. Local and read-only; no network, no AI.
say() { printf '%s\t%s\t%s\n' "$1" "$2" "$(printf %s "$3" | tr -d '\000-\037')"; }
plural() { [ "$1" = 1 ] && echo "$2" || echo "$3"; }
cache=$HOME/.cache/desktopChat

sed -n '/^## Loose ends/,$p' "$HOME/.desktop-memory/index.md" 2>/dev/null | grep '^- ' |
    sed -E 's/^- //; s/ *See \[[^]]*\]\([^)]*\)\.?//g; s/\[([^]]*)\]\([^)]*\)/\1/g; s/[`*]//g' |
    while IFS= read -r line; do say loose history "Pick this back up: $line"; done

[ ! -d /usr/lib/modules ] || [ -d "/usr/lib/modules/$(uname -r)" ] || say issue restart_alt "My kernel was updated but I haven't rebooted. Can it wait?"
[ -z "$(hyprctl configerrors 2>/dev/null | tr -d '[:space:]')" ] || say issue error "Hyprland is reporting a config error. Find it and fix it"
for scope in --system --user; do
    systemctl $scope list-units --failed --plain --no-legend --type=service,timer,mount 2>/dev/null |
        while read -r unit _; do say issue error "$unit is marked as failed. Does it matter?"; done
done
coredumpctl list --since -24h --json=short 2>/dev/null |
    jq -r '[.[]|select(.exe)]|group_by(.exe)|map([length, (.[0].exe|split("/")|last)])|sort|reverse|.[0]//empty|@tsv' |
    while IFS=$'\t' read -r n name; do say issue bug_report "${name^} crashed $(plural "$n" once "$n times") in the last 24 hours. Worth looking into?"; done
# Only where the packaged version is newer than the file in use; older ones are usually
# already merged, or managed by a tool (mirror lists, resolv.conf).
n=$(find /etc -name '*.pacnew' 2>/dev/null | while IFS= read -r new; do [ "$new" -nt "${new%.pacnew}" ] && [ -e "${new%.pacnew}" ] && echo; done | wc -l)
[ "$n" = 0 ] || say issue merge "Updates brought newer versions of $n config $(plural "$n" file files). Do any matter?"
read -r used avail < <(df --output=pcent,avail -h "$HOME" | tail -1)
[ "${used%\%}" -lt 85 ] || say issue hard_drive "My disk is $used full with $avail left. What can go?"
n=$(pacman -Qu 2>/dev/null | grep -vc '\[ignored\]')
[ "$n" = 0 ] || say idea system_update "$n $(plural "$n" "update was" "updates were") available at my last check. Anything to know first?"
n=$(pacman -Qdtq 2>/dev/null | wc -l)
[ "$n" = 0 ] || say idea inventory_2 "$n $(plural "$n" "package isn't" "packages aren't") needed by anything. Safe to remove?"

# Shared memory would be counted once per process in RSS, so add up PSS instead.
read -r _ name < <(ps -eo rss=,comm= | awk '{r=$1; $1=""; a[$0]+=r} END {for (k in a) print a[k] k}' | sort -rn | head -1)
kb=$(for pid in $(pgrep -xu "$UID" -- "$name"); do cat "/proc/$pid/smaps_rollup" 2>/dev/null; done | awk '/^Pss:/ {s+=$2} END {print s+0}')
[ "$kb" -lt 1048576 ] || say idea speed "${name^} is using $(awk "BEGIN {printf \"%.1f\", $kb/1048576}") GB of memory. Is that normal?"

binds=$(hyprctl binds -j 2>/dev/null) && [ -n "$binds" ] &&
    free=$(comm -23 <(printf '%s\n' {A..Z}) <(jq -r '.[]|select(.modmask==64)|.key|ascii_upcase' <<< "$binds" | sort -u) | shuf -n 1)
[ -z "$free" ] || say idea keyboard "Super+$free does nothing yet. What should I put on it?"

# Measuring ~/.cache takes a second or two, so once a day is enough.
mkdir -p "$cache"
[ -n "$(find "$cache/size" -mtime -1 2>/dev/null)" ] || (nice du -s --block-size=1G "$HOME/.cache" 2>/dev/null | cut -f1 > "$cache/size.$$"; mv "$cache/size.$$" "$cache/size") >/dev/null 2>&1 &
size=$(cat "$cache/size" 2>/dev/null)
[ "${size:-0}" -lt 20 ] || say idea cleaning_services "My cache folder is about $size GB. Is any of it safe to delete?"

rates=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[].refreshRate|round]|unique|reverse|map(tostring)|join(" and ")')
case $rates in *and*) say idea monitor "My monitors run at $rates Hz. Do they get along?" ;; esac
hour=$(date +%-H)
if [ "$hour" -ge 20 ] || [ "$hour" -lt 5 ]; then say idea bedtime "It's late. Make my screen warmer until morning"; fi
grep -q '^- ' <(sed -n '/^## Topics/,/^## Loose ends/p' "$HOME/.desktop-memory/index.md" 2>/dev/null) && say idea history "What have we changed lately?"
say idea palette "Does anything not match my wallpaper colors?"
say idea auto_awesome "Surprise me with one small improvement to this desktop"
say idea rocket_launch "How long does my startup take, and could it be faster?"

# In a subshell, so a mistake in there cannot stop the rest.
(. "${XDG_CONFIG_HOME:-$HOME/.config}/desktopChat/starters.sh") 2>/dev/null

[ -z "$(ls "$HOME/.desktop-memory/chats" 2>/dev/null)" ] || say continue "" ""

up=$(uptime -p | sed -E 's/^up //; s/,.*//')
windows=$(hyprctl clients -j 2>/dev/null | jq length)
[ -z "$windows" ] || windows=", $windows $(plural "$windows" window windows) open"
say status "" "Up $up$windows"
