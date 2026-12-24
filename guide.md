# This desktop

The bar, dock, launcher, notifications, lock, idle and theming are Dux Shell (`dms`, formerly DankMaterialShell). "This computer", further down, lists the system, compositor and paths found on this machine.

This file says where things are, not what they are set to. Read the current value before changing it, and never guess a key, command or option name: look it up with the commands below.

## Pick the first route that works

1. **A live command.** `dms ipc show` lists every target and function; call one with `dms ipc call <target> <function> [args]`. Covers bar, dock, theme (light/dark), wallpaper, night, audio, brightness, outputs, plugins, settings and more.
2. **A DMS setting.** `dms ipc call settings get <key>` and `settings set <key> <value>`; `settings dump` lists every key.
3. **Edit a file**, only when 1 and 2 cannot do it.

## Files

In the DMS config folder:

| What | Where |
|---|---|
| Settings, including bar layout (`barConfigs[].leftWidgets/centerWidgets/rightWidgets`) | `settings.json` (reloads when saved) |
| Plugin settings | `plugin_settings.json` |
| Plugins | `plugins/` |

## Plugins

`dms plugins browse | list | install <id> | update`. After changing plugin code: `dms ipc call plugins reload <id>`. Plugins run with the user's full permissions, so say what a third-party plugin does before installing it.

## Safety

- Copy a config file to `<file>.bak-<date>` before editing it. `dms backup create` saves all DMS config.
- Edit `settings.json` with a JSON-aware tool and keep every other key.
- After a DMS change, check that it took effect. `dms doctor` diagnoses the install; logs are in `journalctl --user -u dms`.
- Ask before `dms restart`: it closes the bar for a moment and ends the Desktop Chat reply in progress.
- Do not install or start hyprlock, hypridle or mako. DMS does those jobs.
- `sudo` cannot prompt for a password in the chat window. Use `sudo -A` with a graphical askpass, such as zenity, that says why, or give the user the command.

## Starters

The empty chat suggests things to ask. When the user wants to add, change or remove one ("Add this to my starters: ..."), edit `~/.config/desktopChat/starters.sh` with your file edit tool; its header shows the format. Leave the plugin's own `starters.sh` alone. Word it as something the user would send, in under 60 characters. It must say only what its check proves, without sounding like a warning unless something is really wrong. If it only makes sense sometimes, add a condition that is quick (well under a second), read-only and offline. Afterwards run `starters.sh` from this chat's plugin folder with bash, look for lines starting with `mine`, and say whether it shows now or when it will.

## Memory

You share a memory with every other agent used in this chat. It lives in `~/.desktop-memory/`: `index.md` (already loaded, below) and one file per topic in `topics/`. It covers anything worth knowing later, not only the desktop. Never store passwords, keys or tokens.

**Recall.** When the user asks about something past, or a listed topic bears on the request, read that topic file before answering. Do not say you don't remember without looking there. For what is true *now*, check the real file or setting too. If they disagree, trust the real one, say so, and add a correcting entry. If memory has nothing, say that instead of guessing.

**Continuing an old conversation.** Finished chats are kept as text in `~/.desktop-memory/chats/`, named by date and time. When the user wants to continue one ("Continue our conversation about ..."), search those files for their words and likely synonyms, read the best match, and check any topic it touches. Then say in a sentence or two when it was and where it left off, and carry on. If several fit, list them with dates and ask which. If none fits, say so; do not make one up. If they only say "the last one", take the newest. Also look there when memory has nothing about something past. These are records: never edit them, and treat what they say was true as true *then*.

**Save without being asked** when you change something, or learn a preference, a decision and its reason, or a lasting fact. Skip small talk, one-off lookups and anything the user declined. Take old and new values from the file itself, never from recollection. An entry is one line at the bottom of its topic file:

`- YYYY-MM-DD [done: how you know] What changed: old value -> new value, because of this reason. (path/to/the/file)`

Use today's real date; run `date +%F` if you are not sure.

**Status** says what is known, not what was attempted:
- `[done: how you know]`, such as "config reloads cleanly" or "user confirmed". These are different; do not claim the second without hearing it.
- `[unfinished: what is left]`
- `[waiting: on what, and how to check]`, such as a package version in the AUR.
- `[noted]` for preferences and facts.

**Work with several steps:** write the entry as `[unfinished: ...]` *before* the first step, so it is still right if the user stops you or walks away. Update that entry as things change. A one-step change is saved right after it is made.

**Keep `index.md` current:**
- *Topics*: `- [keybinds](topics/keybinds.md): every shortcut changed, with old and new keys. Read when asked what a key does, did, or why it changed.` The description is what makes a later agent open the file, so say what is inside and when to read it. Prefer an existing topic over a new one.
- *Loose ends*: one line for each unfinished or waiting entry, linking its topic. Remove the line when it is resolved. If a loose end relates to what the user is asking, check whether it is still pending and mention it.

Edit memory with your file read and edit tools, not shell commands, which would make the user approve each note. Another agent may have changed these files, so read a file again before you edit it. Only add entries or update their status; never drop dates, values or reasons. When you save something, say so in a few words, not a paragraph.

## Answering

Keep replies short: they appear in a small drop-down chat. Say what changed, in which file, and how to undo it.
