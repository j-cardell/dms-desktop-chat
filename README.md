# Desktop Chat

A chat with your coding agent, one click away in the [Dux Shell](https://github.com/duxlabs-dev/dux-shell) (DMS) bar. It starts out knowing how your desktop is put together, so you can ask "what does Super+T do?" or "make the gaps bigger" without explaining your setup first.

It's a front end for agents you already have installed and signed in to, such as Claude Code. It doesn't include a model or an API key.

| An empty chat suggests things to ask | It shows you a change before making it |
|---|---|
| ![An empty chat with suggestions such as "Super+G does nothing yet. What should I put on it?"](docs/suggestions.png) | ![A sample chat adding a keyboard shortcut, with the exact edit and Allow and Deny buttons](docs/approval.png) |

Sample chats. The colors come from your DMS theme.

## What it does

- **Knows your desktop.** Each chat starts with a short guide to DMS and your compositor, plus facts read from your computer: distro, terminal, config files and so on.
- **Reads one folder, which you choose.** Nothing is sent until you pick it. Outside that folder, agents are expected to ask first.
- **Asks before changes.** When the agent requests permission, you see the exact command or edit with Allow and Deny buttons.
- **Remembers.** Notes on what was changed, why, and what's unfinished carry over between chats and agents.
- **Suggestions from your system.** An empty chat offers things that are true right now, like a failed service or an unused shortcut. These are local, read-only checks that use no tokens.
- **Files and images.** Paste them, drop them on the chat, or hold them over the bar icon until it opens.
- **Pin it.** Turn the drop-down into a window you can move. Password prompts come to the front.
- **Continue elsewhere.** Move a chat to the agent's terminal or desktop app.

## Agents

Settings shows a switch for each supported agent it finds. Claude Code and Antigravity (`agy`) are on by default.

| | Agents |
|---|---|
| Tested | Claude Code, Antigravity, Hermes |
| Set up from their documentation, not tried yet | Codex, OpenCode, Copilot, Cursor, Grok, OpenClaw, Pi, Oh My Pi, Crush, Kimi, Qwen, DeepSeek, MiniMax, Muse, Kilo, Devin, Amp |

Codex, Pi, MiniMax and Amp need a small adapter; the settings page says which. You can also add any command that speaks the [Agent Client Protocol](https://agentclientprotocol.com), or Claude Code with other options, as a custom provider.

## Install

You need DMS 2.2 or newer, `jq`, `wl-clipboard`, and at least one agent that you've signed in to from a terminal.

1. In DMS, open Settings → Plugins → Manage Registries.
2. Add a registry with the name `j-cardell` and the URL `https://github.com/j-cardell/dms-desktop-chat.git`.
3. Install Desktop Chat from the plugin browser, or run `dms plugins install desktopChat`.

Or install it by hand:

```sh
git clone https://github.com/j-cardell/dms-desktop-chat ~/.config/dms/plugins/desktopChat
dms restart
```

If your DMS uses `~/.config/DankMaterialShell`, use its `plugins` folder instead. The folder has to be named `desktopChat`.

Then turn on Desktop Chat in Settings → Plugins and add it to your bar. The first time you open it, choose the folder agents may read. For help with your desktop, that's your compositor's settings, such as `~/.config/hypr`. You can choose your whole home folder, but it usually holds saved logins and keys.

To update, run `dms plugins update desktopChat`, or `git pull` in that folder if you installed it by hand. Then run `dms restart`.

It's new and has only been tested on Hyprland with an Arch-based system. The guide covers niri too, but that's untested. Update and leftover-package suggestions need `pacman`; without it they're skipped.

## Before you use it

- **Most of the code was written by AI** (Claude), directed and tested by the author. Plugins run with your full user permissions, so look it over first.
- **Allowed actions run as you**, with your full user permissions. Read the card first.
- **Agents set their own rules.** The chat can only show a card when the agent asks for one, and some run commands without asking.
- **Agents read your chosen folder without asking**, and what they read goes to their provider, so avoid folders with passwords or keys. This isn't a sandbox: for files outside it, the agent's own permission rules decide whether you're asked.
- **Every chat also sends** a short description of your computer (such as distro, terminal and compositor), this chat's own list of notes, and anything you attach.
- **Chats and notes are plain text** in `~/.desktop-memory/`, until you delete them. Settings shows their size and can clear them. The agents also keep their own history.

## Files

| Path | What it is |
|---|---|
| `DesktopChat.qml` | Bar button, chat and pinned window |
| `ChatService.qml` | Runs the agent and holds the conversation |
| `chat.js`, `view.js` | Agent list and logic without a user interface |
| `guide.md`, `facts.sh` | What the agent is told about the desktop |
| `starters.sh` | The suggestions |
| `plugins/` | Lets this repo work as a DMS plugin registry |
| `~/.config/desktopChat/starters.sh` | Your own suggestions |

Run the checks with `node check.js`. After changing anything but `DesktopChat.qml`, run `dms restart`.

## License

MIT. The logos in `icons/` come from [Lobe Icons](https://github.com/lobehub/lobe-icons) (MIT, see `icons/LICENSE`) and are trademarks of their owners.
