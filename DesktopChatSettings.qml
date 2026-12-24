import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "chat.js" as Chat

PluginSettings {
    pluginId: "desktopChat"

    Column {
        width: parent.width
        spacing: Theme.spacingS

        StyledText {
            text: "Folder agents can read"
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Medium
            color: Theme.surfaceText
        }
        StyledText {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            text: (ChatService.readFolder || "Not chosen yet. The chat stays off until you choose one.")
                + "\n\nAgents can read everything in it without asking, and what they read goes to their provider. Outside it, they should ask first, but each agent applies its own rules."
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.error
            text: ChatService.folderError
        }
        DButton {
            text: ChatService.readFolder ? "Change folder" : "Choose a folder"
            iconName: "folder_open"
            variant: "tonal"
            onClicked: ChatService.chooseFolder()
        }
    }

    SelectionSetting {
        settingKey: "freshHours"
        label: "Start a fresh chat after"
        description: "When you come back after this long. You can pick the old one up again by describing it."
        options: [
            { label: "1 hour", value: "1" },
            { label: "4 hours", value: "4" },
            { label: "12 hours", value: "12" },
            { label: "Never", value: "0" }
        ]
        defaultValue: "4"
    }

    Column {
        id: agents

        readonly property var found: Chat.AGENTS.filter(a => (ChatService.installed ?? []).includes(a.bin))
        readonly property var missing: Chat.AGENTS.filter(a => !(ChatService.installed ?? []).includes(a.bin))

        width: parent.width
        spacing: Theme.spacingM

        // Picks up an agent installed since the shell started.
        Component.onCompleted: ChatService.detect()

        StyledText {
            text: "Agents"
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Medium
            color: Theme.surfaceText
        }
        StyledText {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            text: "Choose which ones appear in the chat. Each uses its own sign-in and account, and decides for itself what to ask permission for."
        }
        Repeater {
            model: agents.found

            ToggleSetting {
                required property var modelData
                settingKey: "agent-" + modelData.id
                label: modelData.name
                description: "Runs: " + modelData.command
                defaultValue: modelData.on === true
            }
        }
        StyledText {
            width: parent.width
            visible: ChatService.installed !== null && agents.missing.length > 0
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            text: "Also supported, but not found here: " + agents.missing.map(a => a.name).join(", ") + ". Install one and reopen this page."
                + "\n\nThese need an extra adapter to work in a chat like this:\n" + agents.missing.filter(a => a.get).map(a => a.name + ": " + a.get).join("\n")
        }
        Repeater {
            model: agents.found.filter(a => a.app && ChatService.apps.includes(a.app))

            SelectionSetting {
                required property var modelData
                settingKey: "handoff-" + modelData.id
                label: "Continue " + modelData.label + " chats in"
                description: modelData.id === "claude" ? "Opens the same session." : "The terminal opens the same session. The desktop app starts a new one that reads the saved chat."
                options: [
                    { label: "Ask each time", value: "ask" },
                    { label: "Terminal", value: "terminal" },
                    { label: "Desktop app", value: "desktop" }
                ]
                defaultValue: "ask"
            }
        }
    }

    Column {
        id: storage

        readonly property string script: Qt.resolvedUrl("storage.sh").toString().replace("file://", "")
        property var sizes: ({})
        // The action waiting for its second click.
        property string confirming: ""
        property string error: ""

        width: parent.width
        spacing: Theme.spacingS

        function describe(kind, one, many) {
            const s = sizes[kind];
            return !s ? "\u2026" : s.count === 0 ? "none" : s.count + " " + (s.count === 1 ? one : many) + ", " + s.size;
        }

        function run(action) {
            if (confirming !== action) {
                confirming = action;
                confirmTimer.restart();
                return;
            }
            confirming = "";
            error = "";
            cleanProc.command = ["bash", script, action];
            cleanProc.running = true;
        }

        Component.onCompleted: sizeProc.running = true

        Timer {
            id: confirmTimer
            interval: 5000
            onTriggered: storage.confirming = ""
        }

        Process {
            id: sizeProc
            command: ["bash", storage.script, "size"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const found = {};
                    for (const line of text.trim().split("\n")) {
                        const p = line.split("\t");
                        found[p[0]] = { count: Number(p[1]), size: p[2] };
                    }
                    storage.sizes = found;
                }
            }
        }

        Process {
            id: cleanProc
            stderr: StdioCollector {
                id: cleanErrors
            }
            onExited: code => {
                if (code !== 0)
                    storage.error = "Not everything could be moved to the trash. " + cleanErrors.text.trim();
                sizeProc.running = true;
            }
        }

        StyledText {
            text: "Memory"
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Medium
            color: Theme.surfaceText
        }

        StyledText {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.surfaceVariantText
            text: "Memories: " + storage.describe("memories", "topic", "topics")
                + "\nSaved chats: " + storage.describe("chats", "chat", "chats")
                + "\n\nThese buttons only affect this chat's own notes and finished chats, not the history that Claude Code or other agents keep themselves. Removed files go to the trash, so you can still get them back."
        }

        Flow {
            width: parent.width
            spacing: Theme.spacingS

            DButton {
                text: "Open folder"
                iconName: "folder_open"
                variant: "tonal"
                onClicked: Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.desktop-memory"])
            }

            Repeater {
                model: [
                    { action: "trim", kind: "old", text: "Remove chats older than 90 days" },
                    { action: "clear-chats", kind: "chats", text: "Remove all chats" },
                    { action: "clear-memories", kind: "memories", text: "Remove all memories" }
                ]

                DButton {
                    required property var modelData
                    readonly property int count: storage.sizes[modelData.kind]?.count ?? 0
                    readonly property bool asking: storage.confirming === modelData.action

                    text: asking ? "Click again to remove " + count : modelData.text
                    variant: asking ? "filled" : "tonal"
                    danger: asking
                    enabled: count > 0 && !cleanProc.running
                    onClicked: storage.run(modelData.action)
                }
            }
        }

        StyledText {
            width: parent.width
            visible: storage.error !== ""
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.error
            text: storage.error
        }
    }

    ListSettingWithInput {
        settingKey: "providers"
        label: "Custom providers"
        description: "Add another agent to the chat's switch, for one that is not listed above, or for a variation such as another model."
        fields: [
            { id: "name", label: "Name", placeholder: "Goose", width: 130, required: true },
            { id: "command", label: "Command", placeholder: "goose acp", width: 340, required: true }
        ]
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.surfaceVariantText
        text: "Two kinds of command work:\n\n"
            + "1. An agent that supports the Agent Client Protocol (ACP), started in that mode. Example: goose acp\n\n"
            + "2. Claude Code pointed at another model or service. Example for Ollama: ANTHROPIC_BASE_URL=http://localhost:11434 ANTHROPIC_AUTH_TOKEN=ollama claude --model your-model\n\n"
            + "The command runs as you, and each agent decides for itself what to ask permission for. "
            + "Commands are saved as plain text, so keep API keys in a script or the agent's own login instead of typing them here."
    }
}
