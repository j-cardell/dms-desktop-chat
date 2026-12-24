// The agents this chat knows, shown in settings once their program is installed.
// Claude Code is driven directly, the rest over the Agent Client Protocol (acp).
//   bin: program that must exist. get: how to get it, where it is not simply the agent itself.
//   resume: reopens session $1 in a terminal. app, link: its desktop app and how to start a chat there.
const AGENTS = [
    { id: "claude", label: "Claude", name: "Claude", command: "claude", bin: "claude", acp: false, icon: "claude", app: "claude", on: true },
    { id: "agy", label: "agy", name: "Antigravity", command: "agy acp", bin: "agy", icon: "antigravity", resume: 'agy --conversation "$1"', app: "antigravity", link: "antigravity://open?prompt=", on: true },
    { id: "codex", label: "Codex", name: "Codex", command: "codex-acp", bin: "codex-acp", get: "npm install -g @agentclientprotocol/codex-acp", icon: "codex", resume: 'codex resume "$1"', app: "codex", link: "codex://threads/new?prompt=" },
    { id: "opencode", label: "OpenCode", name: "OpenCode", command: "opencode acp", bin: "opencode", icon: "opencode", resume: 'opencode --session "$1"' },
    { id: "copilot", label: "Copilot", name: "GitHub Copilot", command: "copilot --acp", bin: "copilot", icon: "githubcopilot" },
    { id: "cursor", label: "Cursor", name: "Cursor", command: "cursor-agent acp", bin: "cursor-agent", icon: "cursor" },
    { id: "grok", label: "Grok", name: "Grok", command: "grok agent stdio", bin: "grok", icon: "grok" },
    { id: "hermes", label: "Hermes", name: "Hermes", command: "hermes acp", bin: "hermes", icon: "hermes" },
    { id: "openclaw", label: "OpenClaw", name: "OpenClaw", command: "openclaw acp", bin: "openclaw", icon: "openclaw" },
    { id: "pi", label: "Pi", name: "Pi", command: "pi-acp", bin: "pi-acp", get: "npm install -g pi-acp", icon: "" },
    { id: "omp", label: "Oh My Pi", name: "Oh My Pi", command: "omp acp", bin: "omp", icon: "" },
    { id: "crush", label: "Crush", name: "Crush", command: "crush acp", bin: "crush", icon: "" },
    { id: "kimi", label: "Kimi", name: "Kimi", command: "kimi acp", bin: "kimi", icon: "kimi" },
    { id: "qwen", label: "Qwen", name: "Qwen Code", command: "qwen --acp", bin: "qwen", icon: "qwen" },
    { id: "deepseek", label: "DeepSeek", name: "DeepSeek Harness", command: "dsh --profile acp", bin: "dsh", icon: "deepseek" },
    { id: "minimax", label: "MiniMax", name: "MiniMax Code", command: "code-acp acp", bin: "code-acp", get: "npm install -g @minimax-ai/code-acp", icon: "minimax" },
    { id: "muse", label: "Muse", name: "Muse Code", command: "muse acp", bin: "muse", icon: "meta" },
    { id: "kilo", label: "Kilo", name: "Kilo", command: "kilo acp", bin: "kilo", icon: "kilocode" },
    { id: "devin", label: "Devin", name: "Devin", command: "devin acp", bin: "devin", icon: "devin" },
    { id: "amp", label: "Amp", name: "Amp", command: "amp-acp", bin: "amp-acp", get: "github.com/tao12345666333/amp-acp", icon: "amp" }
].map(a => Object.assign({ acp: true }, a));

// Qt's Markdown renders inline HTML and fetches images, so a reply could make the
// shell load a remote URL. Break both outside code, where they are only text.
function safeMarkdown(text) {
    return text.split(/(```[\s\S]*?(?:```|$)|`[^`\n]*`)/).map((part, i) => i % 2 ? part
        : part.replace(/<(?=[a-z!\/])/gi, "<\u200b").replace(/!\[/g, "!\u200b[")).join("");
}

// Everything the user is approving, uncut.
function describeInput(tool, input) {
    if (tool === "Bash")
        return input.command;
    if (tool === "Write")
        return input.file_path + "\n\n" + input.content;
    if (tool === "Edit")
        return input.file_path + (input.replace_all ? " (all matches)" : "") + "\n\n- " + input.old_string.replace(/\n/g, "\n- ") + "\n+ " + input.new_string.replace(/\n/g, "\n+ ");
    // Antigravity: the readable part first, then every other argument.
    const { CommandLine, Path, Target, Replacement, Content } = input || {};
    const rest = Object.assign({}, input);
    for (const key of ["CommandLine", "Path", "Target", "Replacement", "Content", "toolSummary", "WaitMsBeforeAsync"])
        delete rest[key];
    const parts = [CommandLine, Path];
    if (Target !== undefined || Replacement !== undefined)
        parts.push("- " + String(Target).replace(/\n/g, "\n- ") + "\n+ " + String(Replacement).replace(/\n/g, "\n+ "));
    parts.push(Content);
    if (Object.keys(rest).length)
        parts.push(JSON.stringify(rest, null, 2));
    return parts.filter(p => p !== undefined).join("\n\n");
}

function diffText(path, before, after) {
    const mark = (sign, text) => sign + " " + text.replace(/\n/g, "\n" + sign + " ");
    // A final newline on both sides is not part of the change.
    if (before && before.endsWith("\n") && after.endsWith("\n")) {
        before = before.slice(0, -1);
        after = after.slice(0, -1);
    }
    return path + "\n\n" + (before ? mark("-", before) + "\n" : "") + mark("+", after);
}

// An Agent Client Protocol tool call. Agents fill in different parts: a diff says it
// best, otherwise show everything they sent.
function describeAcp(call) {
    const raw = call.rawInput;
    const content = call.content || [];
    const diffs = content.filter(c => c.type === "diff");
    if (diffs.length && !(raw && raw.Path))
        return diffs.map(d => diffText(d.path, d.oldText, d.newText)).join("\n\n");
    const parts = [];
    if (typeof raw === "string")
        parts.push(raw);
    else if (raw && Object.keys(raw).length)
        parts.push(describeInput("", raw));
    if (!parts.length || call.title && !call.name && !parts[0].includes(call.title))
        parts.unshift(call.title || "No details given");
    for (const c of content)
        if (c.type === "content" && c.content.type === "text" && c.content.text)
            parts.push(c.content.text);
    return parts.join("\n\n");
}

// Settings entries -> providers. A command that runs `claude` speaks Claude Code's
// protocol; anything else has to be an ACP agent.
function customProviders(entries) {
    const seen = AGENTS.map(a => a.label.toLowerCase());
    return (entries || []).filter(e => {
        const key = (e.name || "").trim().toLowerCase();
        if (!key || !(e.command || "").trim() || seen.includes(key))
            return false;
        seen.push(key);
        return true;
    }).map(e => ({ id: "custom:" + e.name.trim(), label: e.name.trim(), name: e.name.trim(), command: e.command.trim(),
        acp: !/(^|[\s\/])claude(\s|$)/.test(e.command) }));
}

function toolSummary(tool, input) {
    const detail = input.description || input.file_path || input.command || input.pattern || input.query || input.url || input.skill || "";
    return detail ? tool + ": " + String(detail).split("\n")[0] : tool;
}

// Output of paste.sh -> local paths; empty means paste as text.
function pastedPaths(output) {
    const lines = output.split(/\r?\n/).filter(l => l);
    if (lines[0] === "image")
        return lines.slice(1);
    if (lines[0] === "files")
        return lines.slice(1).filter(l => l.startsWith("file:///")).map(l => decodeURIComponent(l.slice(7)));
    return [];
}

function droppedPaths(urls) {
    return pastedPaths(["files"].concat(urls.map(String)).join("\n"));
}

function withAttachments(text, paths) {
    return paths.length ? (text + "\n\nAttached files (open them):\n" + paths.join("\n")).trim() : text;
}

function isImage(path) {
    return /\.(png|jpe?g|webp|gif)$/i.test(path);
}

function transcript(messages, agent) {
    return "Chat with " + agent + "\n" + messages.map(m => "\n[" + m.role + "]\n" + m.text + "\n").join("");
}

// Shell commands that carry a chat on in the agent's own terminal or desktop app. $1 is the
// session, $2 the saved transcript. An agent without a known way gets none.
function handoffs(provider) {
    const agent = AGENTS.find(a => a.id === provider.id);
    const hermes = provider.command.match(/^(.*\bhermes)\s+acp$/);
    const out = {};
    if (agent && agent.resume)
        out.terminal = agent.resume;
    else if (!provider.acp)
        out.terminal = provider.command + ' --resume "$1"';
    else if (hermes)
        out.terminal = hermes[1] + ' --resume "$1"';
    if (provider.id === "claude")
        out.desktop = 'claude --desktop --resume "$1"';
    else if (agent && agent.link)
        out.desktop = 'xdg-open "' + agent.link + '$(jq -rn --arg f "$2" \'"Read " + $f + " and continue that conversation with me."|@uri\')"';
    return out;
}

// The folder setting, or "" when it is unset or too broad: the home folder and everything above it.
function readableFolder(path, home) {
    const clean = String(path || "").replace(/^file:\/\//, "").replace(/\/+$/, "");
    if (!clean.startsWith("/") || /\/\.{1,2}(\/|$)/.test(clean) || (home + "/").startsWith(clean + "/"))
        return "";
    return clean;
}

// Windows that ask for a password: sudo helpers, keyrings, polkit agents and the shell's own.
function isPasswordPrompt(appId, title) {
    return /askpass|polkit|pinentry|gcr-prompter|zenity|kdialog/i.test(appId || "")
        || /quickshell|dms|dux/i.test(appId || "") && /^authentication/i.test(title || "");
}

if (typeof module !== "undefined")
    module.exports = { describeAcp, customProviders, safeMarkdown, describeInput, toolSummary, pastedPaths, droppedPaths, withAttachments, isImage, transcript, handoffs, isPasswordPrompt, readableFolder, AGENTS };
