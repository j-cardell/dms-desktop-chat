// Run: node check.js
const assert = require("assert");
const { describeAcp, customProviders, safeMarkdown, describeInput, toolSummary, pastedPaths, withAttachments, isImage } = require("./chat.js");
assert(!/<img/i.test(safeMarkdown('hi <IMG src="http://x/">')));
assert(!safeMarkdown("![a](http://x/)").includes("!["));
assert.equal(safeMarkdown("`cat <file` and 1 < 2"), "`cat <file` and 1 < 2");
assert.equal(safeMarkdown("```\n<b>![x]\n"), "```\n<b>![x]\n");
assert.equal(describeInput("Bash", { command: "a\nb", description: "harmless" }), "a\nb");
assert.equal(describeInput("Edit", { file_path: "/f", old_string: "a\nb", new_string: "c" }), "/f\n\n- a\n- b\n+ c");
assert(describeInput("Other", { x: 1 }).includes('"x": 1'));
assert.equal(describeInput("run_command", { CommandLine: "ls", toolSummary: "x", Cwd: "/tmp" }), 'ls\n\n{\n  "Cwd": "/tmp"\n}');
assert.equal(describeInput("edit_file", { Path: "/f", Target: "a", Replacement: "b" }), "/f\n\n- a\n+ b");
assert.equal(describeInput("write_file", { Path: "/f", Content: "hi" }), "/f\n\nhi");
assert.equal(toolSummary("Read", { file_path: "/f" }), "Read: /f");
assert.deepEqual(pastedPaths("files\nfile:///a%20b.txt\r\nfile:///c\r\n"), ["/a b.txt", "/c"]);
assert.deepEqual(pastedPaths("files\nhttps://x/\n"), []);
assert.deepEqual(pastedPaths("image\n/x/paste.png\n"), ["/x/paste.png"]);
assert.deepEqual(pastedPaths("text\n"), []);
assert.equal(withAttachments("hi", []), "hi");
assert.equal(withAttachments("", ["/a"]), "Attached files (open them):\n/a");
assert(isImage("/a.PNG") && !isImage("/a.txt"));
const view = require("./view.js");
assert.deepEqual(view.segments("a\n\n```sh\nls\n```\nb"), [{ code: false, text: "a" }, { code: true, text: "ls" }, { code: false, text: "b" }]);
assert.deepEqual(view.segments("```\nstill typing"), [{ code: true, text: "still typing" }]);
for (const typed of ["", "hi\n\nthere"])
    assert.deepEqual(view.splitAttachments(withAttachments(typed, ["/a b", "/c"])), { text: typed, paths: ["/a b", "/c"] });
assert.deepEqual(view.splitAttachments("plain"), { text: "plain", paths: [] });
assert.deepEqual(view.step("Bash: List: files"), { icon: "terminal", label: "List: files" });
assert.equal(view.question("Glob"), "Allow Glob?");
assert.equal(view.question("", "execute"), "Run this command?");
assert.equal(view.question("", ""), "Allow this?");
assert.equal(describeAcp({ name: "run_command", title: "ls", rawInput: { CommandLine: "ls" } }), "ls");
assert.equal(describeAcp({ title: "Edit f", content: [{ type: "diff", path: "/f", oldText: "a\n", newText: "b\n" }] }), "/f\n\n- a\n+ b");
assert.equal(describeAcp({ content: [{ type: "diff", path: "/f", oldText: "a", newText: "a\n" }] }), "/f\n\n- a\n+ a\n+ ");
assert.equal(describeAcp({}), "No details given");
assert.deepEqual(customProviders([{ name: "Claude", command: "x" }, { name: "A", command: "" }, { name: " H ", command: "hermes acp" }, { name: "h", command: "dup" },
    { name: "Local", command: "X=1 claude --model m" }, { name: "Z", command: "claude-code-acp" }]).map(p => [p.id, p.acp]),
    [["custom:H", true], ["custom:Local", false], ["custom:Z", true]]);
const fs = require("fs");
for (const [id, name, command, want] of [["claude", "Claude", "claude", "claude"], ["custom:H", "H", "hermes acp", "hermes"],
    ["custom:L", "Local", "ANTHROPIC_AUTH_TOKEN=ollama claude --model x", "ollama"], ["custom:Z", "Zed", "zed-agent", ""]]) {
    assert.equal(view.logo({ id, name, command }), want);
    assert(!want || fs.existsSync(__dirname + "/icons/" + want + ".svg"));
}
const rows = "loose\th\tL\nissue\te\tI1\nissue\te\tI2\nissue\te\tI3\nidea\tk\tA\nidea\tk\tB\nstatus\t\tUp\n";
const shown = view.starters(rows, () => 0);
assert.deepEqual(shown.items.map(i => i.text), ["L", "I1", "A", "Put your own idea on this list"]);
assert.equal(shown.status, "Up");
assert.equal(view.starters(rows.split("\n").slice(4).join("\n"), () => 0.99).items.length, 3);
assert.deepEqual(view.starters(rows + "mine\th\tM\n", () => 0).items.map(i => i.kind), ["loose", "mine", "issue", "add"]);
assert.equal(view.starters("", () => 0).items.length, 1);
assert.equal(view.starters(rows + "continue\t\t\n", () => 0).items[0].fill, "Continue our conversation about ");
assert.equal(require("./chat.js").transcript([{ role: "user", text: "hi" }, { role: "tool", text: "Bash: ls" }, { role: "assistant", text: "yo" }], "agy"), "Chat with agy\n\n[user]\nhi\n\n[tool]\nBash: ls\n\n[assistant]\nyo\n");
const { handoffs, AGENTS } = require("./chat.js");
const agent = id => AGENTS.find(a => a.id === id);
assert.equal(new Set(AGENTS.map(a => a.id)).size, AGENTS.length);
for (const a of AGENTS)
    assert(a.icon === "" || fs.existsSync(__dirname + "/icons/" + a.icon + ".svg"), a.id + " icon");
assert.equal(view.logo(agent("agy")), "antigravity");
assert.equal(view.logo(agent("pi")), "");
assert.deepEqual(handoffs(agent("claude")), { terminal: 'claude --resume "$1"', desktop: 'claude --desktop --resume "$1"' });
assert(handoffs(agent("agy")).desktop.includes("antigravity://open?prompt="));
assert.deepEqual(handoffs(agent("hermes")), { terminal: 'hermes --resume "$1"' });
assert.deepEqual(handoffs(agent("crush")), {});
assert.deepEqual(handoffs({ id: "custom:H", command: "claude --model haiku", acp: false }), { terminal: 'claude --model haiku --resume "$1"' });
assert.deepEqual(handoffs({ id: "custom:X", command: "goose acp", acp: true }), {});
const { droppedPaths } = require("./chat.js");
assert.deepEqual(droppedPaths(["file:///a b%25.png", "https://x/y.png"]), ["/a b%.png"]);
const { isPasswordPrompt } = require("./chat.js");
for (const w of [["zenity", "sudo: update"], ["org.hyprland.hyprpolkitagent", ""], ["pinentry-qt", ""], ["org.quickshell", "Authentication"]])
    assert(isPasswordPrompt(...w), w[0]);
for (const w of [["some-browser", "Authentication Required - zenity"], ["org.quickshell", "Desktop Chat"], [undefined, undefined]])
    assert(!isPasswordPrompt(...w), String(w[0]));
const { readableFolder } = require("./chat.js");
for (const bad of ["", undefined, "/", "/home", "/home/me", "/home/me/", "/home/me/x/..", "/home/me/.", "relative"])
    assert.equal(readableFolder(bad, "/home/me"), "", String(bad));
for (const good of ["/home/me/.config/hypr", "/home/me2", "/etc", "/home/me/a b, (c)"])
    assert.equal(readableFolder(good + "/", "/home/me"), good);
console.log("ok");
