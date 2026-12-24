// Splits a reply into prose and fenced code so code gets its own block.
function segments(text) {
    const out = [];
    let code = null;
    let prose = [];
    const flush = () => {
        const joined = prose.join("\n").trim();
        if (joined)
            out.push({ code: false, text: joined });
        prose = [];
    };
    for (const line of text.split("\n")) {
        if (code) {
            if (/^\s*```\s*$/.test(line)) {
                out.push({ code: true, text: code.join("\n") });
                code = null;
            } else {
                code.push(line);
            }
        } else if (/^\s*```[^`]*$/.test(line)) {
            flush();
            code = [];
        } else {
            prose.push(line);
        }
    }
    if (code)
        out.push({ code: true, text: code.join("\n") });
    flush();
    return out;
}

// Undoes withAttachments() in chat.js for display.
function splitAttachments(text) {
    const m = text.match(/^([\s\S]*?)(?:\n\n|^)Attached files \(open them\):\n([\s\S]+)$/);
    return m ? { text: m[1], paths: m[2].split("\n") } : { text: text, paths: [] };
}

// "Bash: List files" -> icon and label for a step in the activity trail.
function step(text) {
    const cut = text.indexOf(": ");
    const tool = cut < 0 ? text : text.slice(0, cut);
    const icons = [[/bash|command|shell|terminal|execute/i, "terminal"], [/edit|write|replace|create/i, "edit"], [/grep|glob|find|search|list/i, "search"],
        [/web|fetch|browser|url/i, "public"], [/read|view/i, "description"], [/skill/i, "school"]];
    return { icon: (icons.find(i => i[0].test(tool)) || [0, "build"])[1], label: cut < 0 ? tool : text.slice(cut + 2) };
}

function question(tool, kind) {
    return { execute: "Run this command?", edit: "Edit this file?", delete: "Delete this?", read: "Read this?" }[kind] || { Bash: "Run this command?", run_command: "Run this command?", Edit: "Edit this file?", edit_file: "Edit this file?",
        Write: "Write this file?", write_file: "Write this file?", Read: "Read this file?", read_file: "Read this file?" }[tool] || (tool ? "Allow " + tool + "?" : "Allow this?");
}

// Logo file for a provider, or "" to show its initial. Claude is last: another
// service run through Claude Code should show its own logo.
function logo(provider) {
    if (provider.icon !== undefined)
        return provider.icon;
    const text = (provider.name + " " + provider.command).toLowerCase();
    return ["hermes", "ollama", "gemini", "codex", "opencode", "qwen", "kimi", "goose", "claude"].find(n => text.includes(n)) || "";
}

// starters.sh output -> what the empty chat shows. At most one loose end, one
// of the user's own and one problem, so none takes over, then a random mix of ideas.
// The last row is always the way to add one.
function starters(output, random) {
    const rows = output.split("\n").map(l => l.split("\t")).filter(r => r.length === 3).map(r => ({ kind: r[0], icon: r[1], text: r[2] }));
    const pick = (kind, count) => {
        const pool = rows.filter(r => r.kind === kind);
        const out = [];
        while (out.length < count && pool.length)
            out.push(pool.splice(Math.floor(random() * pool.length), 1)[0]);
        return out;
    };
    const loose = pick("loose", 1);
    const mine = pick("mine", 1);
    const issues = pick("issue", 1);
    const first = loose.concat(mine, issues);
    const items = first.concat(pick("idea", 3 - first.length));
    if (rows.some(r => r.kind === "continue"))
        items.unshift({ kind: "continue", icon: "forum", text: "Continue a conversation about\u2026", fill: "Continue our conversation about " });
    items.push({ kind: "add", icon: "add", text: "Put your own idea on this list", fill: "Add this to my starters: " });
    const titles = loose.length ? ["Where were we?", "Shall we finish this?"]
        : issues.length ? ["What should we change?", "Want me to look into this?"]
        : ["What should we change?", "What's bugging you?", "What's next?"];
    const status = rows.find(r => r.kind === "status");
    return { title: titles[Math.floor(random() * titles.length)], status: status ? status.text : "",
        items: items };
}

if (typeof module !== "undefined")
    module.exports = { segments, splitAttachments, step, question, logo, starters };
