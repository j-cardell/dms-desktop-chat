pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Services
import qs.DCommon.FileBrowser
import "chat.js" as Chat

// One conversation shared by the widget on every monitor.
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    // Agents run here, which keeps their sessions apart from the ones started in the home folder.
    readonly property string folder: home + "/.desktop-memory"
    readonly property string pluginDir: Qt.resolvedUrl(".").toString().replace("file://", "").replace(/\/$/, "")
    // The one folder agents may read without asking. Nothing is sent until the user has chosen it.
    property string readFolder: ""
    property string _startedWith: ""
    signal folderChosen
    property alias messages: messageModel
    // Programs and desktop apps found on this computer; null until that is known.
    property var installed: null
    property var apps: []
    property string _path: Quickshell.env("PATH")
    property var providers: []
    property var provider: Chat.AGENTS[0]
    readonly property string backend: provider.id
    property bool busy: false
    property var pending: []
    // The bar widget whose window holds the pinned chat, if any.
    property QtObject pinnedOn: null
    // Unsent text, kept while the drop-down is closed or the chat moves to a window.
    property string draft: ""
    readonly property var passwordWindow: ToplevelManager.toplevels.values.find(t => Chat.isPasswordPrompt(t.appId, t.title)) ?? null
    property var attachments: []
    property var _onPasteText: null
    property string sessionId: ""
    property real lastActive: 0
    property var _afterStop: null
    // Where this chat can be continued: "terminal", "desktop".
    readonly property var handoffTargets: sessionId ? Object.keys(Chat.handoffs(provider)).filter(t => t !== "desktop" || apps.includes(provider.app)) : []
    property var _outbox: []
    property bool _stopping: false
    property bool _interrupted: false
    property bool _sawInit: false
    property bool _textOpen: false
    property bool _needsGuide: false
    property var _calls: ({})
    property string _lastStderr: ""

    ListModel {
        id: messageModel
    }

    Component.onCompleted: {
        _readFolder();
        _readProviders();
        const saved = PluginService.loadPluginState("desktopChat", "backend", "claude");
        provider = providers.find(p => p.id === saved) ?? Chat.AGENTS[0];
        _load();
    }

    Connections {
        target: PluginService
        function onPluginDataChanged(id) {
            if (id !== "desktopChat")
                return;
            root._readFolder();
            root._readProviders();
            root._syncProvider();
        }
    }

    LazyLoader {
        id: picker
        active: false

        FileBrowserModal {
            browserTitle: "Choose the folder agents can read"
            mode: "openFolder"
            showHiddenFiles: true
            startPath: root.readFolder || root.home
            onAccepted: paths => {
                root.folderError = Chat.readableFolder(paths[0], root.home) ? "" : "That covers your whole home folder. Choose a folder inside it.";
                if (!root.folderError)
                    PluginService.savePluginData("desktopChat", "folder", Chat.readableFolder(paths[0], root.home));
            }
            onDialogClosed: root.folderChosen()
        }
    }
    property string folderError: ""

    function chooseFolder() {
        picker.active = true;
        picker.item?.open();
    }

    function _readFolder() {
        const now = Chat.readableFolder(PluginService.loadPluginData("desktopChat", "folder", ""), home);
        if (now === readFolder)
            return;
        readFolder = now;
        facts.running = true;
    }

    function _readProviders() {
        const known = Chat.AGENTS.filter(a => (!installed || installed.includes(a.bin)) && PluginService.loadPluginData("desktopChat", "agent-" + a.id, a.on === true));
        providers = known.concat(Chat.customProviders(PluginService.loadPluginData("desktopChat", "providers", [])));
    }

    // The chosen provider may have been removed or changed in settings.
    function _syncProvider() {
        if (busy)
            return;
        const now = providers.find(p => p.id === backend);
        if (!now && providers.length) {
            setBackend(providers[0].id);
        } else if (now && now.command !== provider.command) {
            _stop();
            provider = now;
        }
    }

    // Each backend keeps its own conversation.
    function _key(name) {
        return backend === "claude" ? name : name + "-" + backend;
    }

    function _load() {
        messageModel.clear();
        sessionId = PluginService.loadPluginState("desktopChat", _key("sessionId"), "");
        for (const m of PluginService.loadPluginState("desktopChat", _key("messages"), []))
            messageModel.append(m);
        lastActive = PluginService.loadPluginState("desktopChat", _key("lastActive"), 0) || Date.now();
    }

    function setBackend(name) {
        const next = providers.find(p => p.id === name);
        if (busy || !next || name === backend)
            return;
        _stop();
        provider = next;
        PluginService.savePluginState("desktopChat", "backend", name);
        _load();
    }

    function _save() {
        lastActive = Date.now();
        PluginService.savePluginState("desktopChat", _key("lastActive"), lastActive);
        const all = [];
        for (let i = Math.max(0, messageModel.count - 100); i < messageModel.count; i++)
            all.push({ role: messageModel.get(i).role, text: messageModel.get(i).text });
        PluginService.savePluginState("desktopChat", _key("messages"), all);
        PluginService.savePluginState("desktopChat", _key("sessionId"), sessionId);
    }

    function _add(role, text) {
        messageModel.append({ role: role, text: text });
    }

    function _write(obj) {
        proc.write(JSON.stringify(obj) + "\n");
    }

    function _rpc(fields) {
        _write(Object.assign({ jsonrpc: "2.0" }, fields));
    }

    function _prompt(text) {
        if (provider.acp) {
            const blocks = [{ type: "text", text: text }];
            if (_needsGuide)
                blocks.unshift({ type: "text", text: "Background about this desktop, for reference:\n\n" + _background() });
            _needsGuide = false;
            _rpc({ id: "prompt", method: "session/prompt", params: { sessionId: sessionId, prompt: blocks } });
        } else
            _write({ type: "user", message: { role: "user", content: text } });
    }

    // What every agent is told at the start: the guide, then the memory index as it is now.
    function _background() {
        memoryIndex.reload();
        return guide.text() + "\n\n" + facts.text + "\n\n# Files you may read\n\nThe user chose `" + readFolder + "` as the folder you may read freely, along with `~/.desktop-memory`. For anything else, open only the file you need and say why; they are asked each time. If they say no, do not look for another way to read it."
            + "\n\n# Memory index (contents of ~/.desktop-memory/index.md)\n\n" + (memoryIndex.text() || "No memories yet.");
    }

    function _flush() {
        for (const text of _outbox)
            _prompt(text);
        _outbox = [];
    }

    // Attaches a copied image or files; calls onText when the clipboard is plain text.
    function paste(onText) {
        if (pasteProc.running)
            return;
        _onPasteText = onText;
        pasteProc.running = true;
    }

    function attach(paths) {
        attachments = attachments.concat(paths.filter(p => !attachments.includes(p)));
    }

    // Takes dropped files; returns what was dropped as text if it held none.
    function drop(event) {
        const paths = Chat.droppedPaths(event.hasUrls ? [...event.urls] : []);
        attach(paths);
        // Always a copy, so the app it came from never removes the original.
        event.accept(Qt.CopyAction);
        return paths.length ? "" : event.text;
    }

    function detach(path) {
        attachments = attachments.filter(a => a !== path);
    }

    function send(typed) {
        const text = Chat.withAttachments(typed.trim(), attachments);
        if (busy || !text || !readFolder)
            return false;
        // The agent is told its folder when it starts.
        if (proc.running && _startedWith !== readFolder)
            _stop();
        attachments = [];
        idle.stop();
        _add("user", text);
        _save();
        busy = true;
        _interrupted = false;
        if (proc.running && !_stopping) {
            _prompt(text);
        } else {
            _outbox = [text];
            if (!proc.running)
                _start();
        }
        return true;
    }

    function _start() {
        _stopping = false;
        _sawInit = false;
        _lastStderr = "";
        _needsGuide = false;
        _calls = {};
        _startedWith = readFolder;
        const args = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
            "--permission-prompt-tool", "stdio", "--permission-mode", "manual",
            "--strict-mcp-config", "--disallowedTools", "AskUserQuestion",
            "--allowedTools", "Edit(~/.desktop-memory/index.md)", "Edit(~/.desktop-memory/topics/**)", "Read(~/.cache/desktopChat/**)",
            "--add-dir", readFolder,
            "--append-system-prompt", _background()];
        if (sessionId)
            args.push("--resume", sessionId);
        proc.command = provider.acp ? ["sh", "-c", provider.command] : ["sh", "-c", provider.command + ' "$@"', "sh"].concat(args);
        proc.running = true;
    }

    function _stop() {
        idle.stop();
        pending = [];
        if (proc.running) {
            _stopping = true;
            proc.running = false;
        }
    }

    function interrupt() {
        if (!busy)
            return;
        _interrupted = true;
        while (pending.length)
            answer(false);
        if (!_sawInit) {
            _outbox = [];
            _stop();
            busy = false;
        } else if (provider.acp)
            _rpc({ method: "session/cancel", params: { sessionId: sessionId } });
        else
            _write({ type: "control_request", request_id: "interrupt-" + Date.now(), request: { subtype: "interrupt" } });
    }

    // Called when the chat is opened after a while; never interrupts work.
    function startFreshIfStale() {
        const hours = Number(PluginService.loadPluginData("desktopChat", "freshHours", "4"));
        if (hours > 0 && !busy && !pending.length && !attachments.length && messageModel.count && Date.now() - lastActive > hours * 3600000)
            newChat();
    }

    // Finished chats stay as text, so any agent can pick one up from a description.
    function _archive() {
        const all = [];
        for (let i = 0; i < messageModel.count; i++)
            all.push(messageModel.get(i));
        if (!all.some(m => m.role === "assistant"))
            return;
        archive.path = folder + "/chats/" + Qt.formatDateTime(new Date(lastActive), "yyyy-MM-dd-HHmmss") + ".md";
        archive.setText(Chat.transcript(all, provider.name));
    }

    function newChat() {
        _archive();
        _outbox = [];
        _stop();
        busy = false;
        _textOpen = false;
        sessionId = "";
        messageModel.clear();
        _save();
    }

    function continueIn(target) {
        const command = Chat.handoffs(provider)[target];
        if (busy || !command || !sessionId)
            return;
        const session = sessionId;
        // Only one program may hold the session, so let go of it first.
        newChat();
        const run = target === "terminal"
            ? ["sh", "-c", 'exec ${TERMINAL:-xdg-terminal-exec} -e sh -c "$1" sh "$2"', "sh", command + ' || { printf "\\nPress Enter to close"; read -r _; }', session]
            : ["sh", "-c", command, "sh", session, archive.path];
        // Its own scope, so restarting the shell does not close it.
        const launch = () => Quickshell.execDetached({ command: ["systemd-run", "--user", "--scope", "--collect", "--quiet"].concat(run), workingDirectory: folder, environment: { PATH: _path } });
        if (proc.running)
            _afterStop = launch;
        else
            launch();
    }

    function answer(allow) {
        const req = pending[0];
        if (!req)
            return;
        pending = pending.slice(1);
        if (provider.acp) {
            const option = req.options.find(o => o.kind === (allow ? "allow_once" : "reject_once"));
            _rpc({ id: req.id, result: { outcome: option ? { outcome: "selected", optionId: option.optionId } : { outcome: "cancelled" } } });
            return;
        }
        _write({ type: "control_response", response: { subtype: "success", request_id: req.id,
            response: allow ? { behavior: "allow", updatedInput: req.input } : { behavior: "deny", message: "The user declined this action." } } });
    }

    function _finish(error) {
        if (error && !_interrupted)
            _add("error", error);
        busy = false;
        pending = [];
        _textOpen = false;
        _save();
        idle.restart();
        _syncProvider();
    }

    function _handle(line) {
        let o;
        try {
            o = JSON.parse(line);
        } catch (e) {
            return;
        }
        if (provider.acp)
            _handleAcp(o);
        else
            _handleClaude(o);
    }

    function _handleAcp(o) {
        if (o.method === "session/update") {
            // Reopening with session/load replays the chat, which is already on screen.
            if (!_sawInit)
                return;
            const u = o.params.update;
            if (u.toolCallId)
                _calls[u.toolCallId] = Object.assign(_calls[u.toolCallId] ?? {}, u);
            if (u.sessionUpdate === "agent_message_chunk" && u.content.type === "text") {
                if (!_textOpen)
                    _add("assistant", "");
                _textOpen = true;
                const i = messageModel.count - 1;
                messageModel.setProperty(i, "text", messageModel.get(i).text + u.content.text);
            } else if (u.sessionUpdate === "tool_call") {
                _textOpen = false;
                _add("tool", (u.name || u.kind || "tool") + ": " + (u.rawInput?.toolSummary || u.title));
            }
        } else if (o.method === "session/request_permission") {
            const call = Object.assign({}, _calls[o.params.toolCall.toolCallId], o.params.toolCall);
            pending = pending.concat([{ id: o.id, tool: call.name || "", kind: call.kind || "", detail: Chat.describeAcp(call), options: o.params.options }]);
        } else if (o.method) {
            if (o.id !== undefined)
                _rpc({ id: o.id, error: { code: -32601, message: "Not supported" } });
        } else if (o.error) {
            // A session that will not open is not worth retrying.
            if (o.id === "session")
                sessionId = "";
            // -32000 is the protocol's "not signed in".
            _finish(o.error.message + (o.error.code === -32000 ? "\nSign in to " + provider.name + " in a terminal first, then try again." : ""));
            if (o.id !== "prompt")
                _stop();
        } else if (o.id === "init") {
            const params = { cwd: folder, mcpServers: [] };
            if (backend === "agy")
                params._meta = { antigravity: { systemPrompt: { append: _background() } } };
            const can = o.result.agentCapabilities ?? {};
            // Reading there should not need a card each time.
            if (can.sessionCapabilities?.additionalDirectories)
                params.additionalDirectories = [readFolder];
            const reopen = can.sessionCapabilities?.resume ? "session/resume" : can.loadSession ? "session/load" : "";
            if (sessionId && !reopen) {
                sessionId = "";
                _add("error", provider.name + " can't reopen a chat, so it won't remember your earlier messages.");
            }
            if (sessionId)
                params.sessionId = sessionId;
            else
                _needsGuide = backend !== "agy";
            _rpc({ id: "session", method: sessionId ? reopen : "session/new", params: params });
        } else if (o.id === "session") {
            _sawInit = true;
            sessionId = o.result?.sessionId || sessionId;
            _save();
            _flush();
        } else if (o.id === "prompt") {
            _finish("");
        }
    }

    function _handleClaude(o) {
        if (o.type === "system" && o.subtype === "init") {
            _sawInit = true;
            sessionId = o.session_id;
            _save();
        } else if (o.type === "control_request") {
            if (o.request.subtype === "can_use_tool")
                pending = pending.concat([{ id: o.request_id, tool: o.request.tool_name, kind: "", input: o.request.input, detail: Chat.describeInput(o.request.tool_name, o.request.input) }]);
            else
                _write({ type: "control_response", response: { subtype: "error", request_id: o.request_id, error: "Not supported" } });
        } else if (o.type === "control_cancel_request") {
            pending = pending.filter(p => p.id !== o.request_id);
        } else if (o.type === "stream_event" && !o.parent_tool_use_id) {
            const ev = o.event;
            if (ev.type === "content_block_start") {
                _textOpen = ev.content_block.type === "text";
                if (_textOpen)
                    _add("assistant", "");
            } else if (ev.type === "content_block_delta" && ev.delta.type === "text_delta" && _textOpen) {
                const i = messageModel.count - 1;
                messageModel.setProperty(i, "text", messageModel.get(i).text + ev.delta.text);
            } else if (ev.type === "content_block_stop") {
                _textOpen = false;
            }
        } else if (o.type === "assistant" && !o.parent_tool_use_id) {
            for (const block of o.message.content)
                if (block.type === "tool_use")
                    _add("tool", Chat.toolSummary(block.name, block.input));
        } else if (o.type === "result") {
            _finish(o.is_error ? o.result || (o.errors || []).join("\n") || "Claude stopped with an error." : "");
        }
    }

    function detect() {
        setup.running = true;
        facts.running = true;
    }

    Process {
        id: setup
        running: true
        command: ["sh", root.pluginDir + "/setup.sh"].concat(Chat.AGENTS.map(a => a.bin))
        stdout: StdioCollector {
            onStreamFinished: {
                const found = kind => text.split("\n").filter(l => l.startsWith(kind + " ")).map(l => l.slice(kind.length + 1));
                root._path = found("path")[0] || root._path;
                root.apps = found("app");
                root.installed = found("bin");
                root._readProviders();
                root._syncProvider();
            }
        }
    }

    Process {
        id: facts
        property string text: ""
        running: true
        command: ["bash", root.pluginDir + "/facts.sh", root.readFolder]
        stdout: StdioCollector {
            onStreamFinished: facts.text = text
        }
    }

    Process {
        id: pasteProc
        command: ["sh", root.pluginDir + "/paste.sh", root.home + "/.cache/desktopChat"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = Chat.pastedPaths(text);
                if (found.length)
                    root.attach(found);
                else if (root._onPasteText)
                    root._onPasteText();
                root._onPasteText = null;
            }
        }
    }

    FileView {
        id: guide
        path: root.pluginDir + "/guide.md"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
    }

    FileView {
        id: archive
        blockWrites: true
        printErrors: false
        onSaveFailed: error => console.warn("desktopChat: could not save the finished chat:", error)
    }

    FileView {
        id: memoryIndex
        path: root.folder + "/index.md"
        blockLoading: true
        printErrors: false
    }

    // A waiting agent holds a few hundred MB; the next message resumes the session.
    Timer {
        id: idle
        interval: 600000
        onTriggered: root._stop()
    }

    Process {
        id: proc
        workingDirectory: root.folder
        // Claude Code's own memory is shared with sessions outside this chat.
        environment: ({ CLAUDE_CODE_DISABLE_AUTO_MEMORY: "1", PATH: root._path })
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (!root._stopping)
                    root._handle(line);
            }
        }
        stderr: SplitParser {
            onRead: line => {
                if (line.trim())
                    root._lastStderr = line;
            }
        }
        onStarted: {
            if (root.provider.acp)
                root._rpc({ id: "init", method: "initialize", params: { protocolVersion: 1, clientCapabilities: {} } });
            else
                root._flush();
        }
        onRunningChanged: {
            if (running)
                return;
            if (root._stopping) {
                root._stopping = false;
                if (root._afterStop)
                    root._afterStop();
                root._afterStop = null;
                if (root._outbox.length)
                    Qt.callLater(root._start);
                return;
            }
            root.pending = [];
            root._outbox = [];
            root._textOpen = false;
            if (!root.busy)
                return;
            root.busy = false;
            root._add("error", root.provider.name + " exited. " + root._lastStderr);
            // Died before starting: most likely the saved session is gone, so don't retry it.
            if (!root._sawInit)
                root.sessionId = "";
            root._save();
        }
    }
}
