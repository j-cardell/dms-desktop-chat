import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modules.Plugins
import qs.Widgets
import "."
import "chat.js" as Chat
import "view.js" as View

PluginComponent {
    id: root

    readonly property bool waiting: ChatService.pending.length > 0
    readonly property string agentName: ChatService.provider.name
    readonly property string statusText: {
        if (waiting)
            return "Waiting for your OK";
        if (!ChatService.busy)
            return "Ready";
        const count = ChatService.messages.count;
        const last = count ? ChatService.messages.get(count - 1) : null;
        if (last?.role === "tool")
            return View.step(last.text).label;
        return last?.role === "assistant" ? "Writing" : "Thinking";
    }

    layerNamespacePlugin: "desktop-chat"
    pillIcon: waiting ? "front_hand" : "smart_toy"
    pillActive: ChatService.busy
    pillClickAction: ChatService.pinnedOn ? () => ChatService.pinnedOn.raise() : null

    readonly property bool pinned: ChatService.pinnedOn === root
    readonly property var pinnedToplevel: pinned ? ToplevelManager.toplevels.values.find(t => t.title === "Desktop Chat") ?? null : null
    readonly property bool coversPassword: ChatService.passwordWindow !== null && (pinnedToplevel?.activated ?? false)
    property bool _reopen: false

    function raise() {
        pinnedToplevel?.activate();
    }

    // Clicks still reach the chat, but a waiting password prompt keeps the keyboard and stays in front.
    onCoversPasswordChanged: if (coversPassword) passwordTimer.restart()

    Timer {
        id: passwordTimer
        interval: 150
        onTriggered: ChatService.passwordWindow?.activate()
    }
    Connections {
        target: ChatService
        function onPasswordWindowChanged() {
            // The drop-down is drawn above every window, so it steps aside for the prompt.
            if (ChatService.passwordWindow && root.interactionActive) {
                root._reopen = true;
                root.closePopout();
                passwordTimer.restart();
            } else if (ChatService.passwordWindow && root.pinned) {
                passwordTimer.restart();
            } else if (!ChatService.passwordWindow && root._reopen) {
                root._reopen = false;
                if (!ChatService.pinnedOn)
                    root.triggerPopout();
            }
        }
    }

    // The drop-down is drawn above every window, so it closes while a folder is chosen.
    property bool _choosing: false
    function chooseFolder() {
        _choosing = interactionActive;
        closePopout();
        ChatService.chooseFolder();
    }
    Connections {
        target: ChatService
        function onFolderChosen() {
            if (root._choosing)
                root.showChat();
            root._choosing = false;
        }
    }

    // Holding a dragged file over the bar button opens the chat to drop it on.
    DropArea {
        anchors.fill: parent
        z: 10
        onEntered: drag => {
            drag.accept(Qt.CopyAction);
            hoverTimer.start();
        }
        onExited: hoverTimer.stop()
        onDropped: drop => {
            hoverTimer.stop();
            ChatService.draft += ChatService.drop(drop);
            root.showChat();
        }
    }
    Timer {
        id: hoverTimer
        interval: 250
        onTriggered: root.showChat()
    }

    function showChat() {
        if (!interactionActive)
            triggerPopout();
    }

    LazyLoader {
        active: root.pinned

        DFloatingWindow {
            id: chatWindow

            // Compositors float a window that opens at a fixed size; it can be resized after that.
            property bool settled: false

            title: "Desktop Chat"
            implicitWidth: fittedWidth(660)
            implicitHeight: fittedHeight(780)
            minimumSize: settled ? fittedMinimumSize(420, 420) : Qt.size(implicitWidth, implicitHeight)
            maximumSize: settled ? Qt.size(16777215, 16777215) : Qt.size(implicitWidth, implicitHeight)
            onClosed: ChatService.pinnedOn = null

            Timer {
                interval: 600
                running: root.pinnedToplevel !== null
                onTriggered: chatWindow.settled = true
            }
            Loader {
                anchors.fill: parent
                anchors.margins: Theme.spacingL
                sourceComponent: root.popoutContent
                onLoaded: {
                    item.floatingWindow = chatWindow;
                    item.closePopout = () => ChatService.pinnedOn = null;
                }
            }
            FloatingWindowControls {
                targetWindow: chatWindow
            }
        }
    }

    // The provider's logo on a circle; the circle morphs while it works.
    component AgentShape: Item {
        id: agent

        property real size: 44
        readonly property string logo: View.logo(ChatService.provider)
        readonly property bool working: ChatService.busy && !root.waiting

        width: size
        height: size

        Rectangle {
            anchors.fill: parent
            visible: !agent.working
            radius: width / 2
            color: root.waiting ? Theme.tertiary : Theme.primary
        }
        DLoadingIndicator {
            anchors.centerIn: parent
            size: agent.size * 1.25
            visible: agent.working
        }
        DIcon {
            anchors.centerIn: parent
            visible: root.waiting
            name: "front_hand"
            filled: true
            size: agent.size * 0.5
            color: Theme.surface
        }
        DSVGIcon {
            anchors.centerIn: parent
            visible: !root.waiting && agent.logo !== ""
            source: agent.logo ? Qt.resolvedUrl("icons/" + agent.logo + ".svg").toString() : ""
            size: Math.round(agent.size * 0.54)
            colorOverride: Theme.onPrimary
        }
        StyledText {
            anchors.centerIn: parent
            visible: !root.waiting && agent.logo === ""
            text: ChatService.provider.name.charAt(0).toUpperCase()
            font.pixelSize: agent.size * 0.5
            font.weight: Font.DemiBold
            color: Theme.onPrimary
        }
    }

    component FileThumb: Item {
        id: thumb

        required property string path
        property color iconColor: Theme.surfaceVariantText

        width: 40
        height: 40

        Image {
            anchors.fill: parent
            visible: Chat.isImage(thumb.path)
            source: visible ? "file://" + encodeURI(thumb.path).replace(/[?#]/g, encodeURIComponent) : ""
            sourceSize: Qt.size(80, 80)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
        }
        DIcon {
            anchors.centerIn: parent
            visible: !Chat.isImage(thumb.path)
            name: "draft"
            size: Theme.iconSize
            color: thumb.iconColor
        }
    }

    component PlainText: TextEdit {
        textFormat: TextEdit.PlainText
        wrapMode: TextEdit.Wrap
        readOnly: true
        selectByMouse: true
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMedium
        color: Theme.surfaceText
        selectionColor: Theme.primary
        selectedTextColor: Theme.onPrimary
    }

    popoutWidth: 620
    popoutContent: Component {
        PopoutComponent {
            id: popout

            property var starters: null
            // The "Continue in" choice is showing.
            property bool choosing: false
            // The list of agents is showing.
            property bool picking: false
            // Set when this is the pinned window instead of the drop-down.
            property var floatingWindow: null

            function togglePin() {
                if (floatingWindow) {
                    // This item goes away with the window, so the widget does the rest.
                    const widget = root;
                    ChatService.pinnedOn = null;
                    Qt.callLater(() => widget.triggerPopout());
                } else {
                    popout.closePopout();
                    ChatService.pinnedOn = root;
                }
            }

            function handOff(target) {
                choosing = false;
                ChatService.continueIn(target);
                popout.closePopout();
            }

            function refreshStarters() {
                if (ChatService.messages.count === 0)
                    starterProc.running = true;
            }

            // Leaves an unsent draft alone.
            function opened() {
                choosing = false;
                picking = false;
                if (input.text !== ChatService.draft) {
                    input.text = ChatService.draft;
                    input.cursorPosition = input.length;
                }
                if (input.text === "")
                    ChatService.startFreshIfStale();
                refreshStarters();
            }

            Component.onCompleted: opened()

            Process {
                id: starterProc
                command: ["timeout", "5", "bash", ChatService.pluginDir + "/starters.sh"]
                stdout: StdioCollector {
                    onStreamFinished: popout.starters = View.starters(text, Math.random)
                }
            }
            Connections {
                target: ChatService.messages
                function onCountChanged() {
                    popout.refreshStarters();
                }
            }

            // The popout focuses its own container on open; take focus after that.
            Timer {
                id: focusTimer
                interval: 80
                running: true
                onTriggered: input.forceActiveFocus()
            }
            Connections {
                target: popout.parentPopout
                function onShouldBeVisibleChanged() {
                    if (popout.parentPopout.shouldBeVisible) {
                        focusTimer.restart();
                        popout.opened();
                    }
                }
            }

            Item {
                width: parent.width
                height: popout.floatingWindow ? popout.height : Math.min(740, (root.parentScreen?.height ?? 1080) * 0.7)

                DropArea {
                    id: dropArea
                    anchors.fill: parent
                    z: 20
                    onEntered: drag => drag.accept(Qt.CopyAction)
                    onDropped: drop => {
                        input.insert(input.cursorPosition, ChatService.drop(drop));
                        input.forceActiveFocus();
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: dropArea.containsDrag
                        radius: Theme.cornerRadiusL
                        color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.92)
                        border.width: 2
                        border.color: Theme.primary

                        Column {
                            anchors.centerIn: parent
                            spacing: Theme.spacingS

                            DIcon {
                                anchors.horizontalCenter: parent.horizontalCenter
                                name: "attach_file"
                                size: 40
                                color: Theme.primary
                            }
                            StyledText {
                                text: "Drop to attach"
                                font.pixelSize: Theme.fontSizeLarge
                                color: Theme.surfaceText
                            }
                        }
                    }
                }

                StyledRect {
                    z: 10
                    visible: popout.choosing && ChatService.handoffTargets.length > 0 && !ChatService.busy
                    anchors.right: parent.right
                    anchors.top: header.bottom
                    anchors.topMargin: Theme.spacingXS
                    width: handoffRow.width + Theme.spacingM * 2
                    height: handoffRow.height + Theme.spacingS * 2
                    radius: Theme.cornerRadiusL
                    color: Theme.surfaceContainerHighest

                    Row {
                        id: handoffRow
                        anchors.centerIn: parent
                        spacing: Theme.spacingS

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Continue in"
                            font.pixelSize: Theme.fontSizeMedium
                            color: Theme.surfaceText
                        }
                        Repeater {
                            model: ChatService.handoffTargets

                            DButton {
                                required property string modelData
                                text: modelData === "terminal" ? "Terminal" : "Desktop app"
                                iconName: modelData === "terminal" ? "terminal" : "desktop_windows"
                                variant: "tonal"
                                onClicked: popout.handOff(modelData)
                            }
                        }
                    }
                }

                StyledRect {
                    z: 10
                    visible: popout.picking && !ChatService.busy
                    anchors.right: parent.right
                    anchors.top: header.bottom
                    anchors.topMargin: Theme.spacingXS
                    width: Math.min(parent.width, 420)
                    height: agentFlow.height + Theme.spacingM * 2
                    radius: Theme.cornerRadiusL
                    color: Theme.surfaceContainerHighest

                    Flow {
                        id: agentFlow
                        x: Theme.spacingM
                        y: Theme.spacingM
                        width: parent.width - Theme.spacingM * 2
                        spacing: Theme.spacingS

                        Repeater {
                            model: ChatService.providers

                            DButton {
                                required property var modelData
                                text: modelData.label
                                variant: modelData.id === ChatService.backend ? "filled" : "tonal"
                                onClicked: {
                                    popout.picking = false;
                                    ChatService.setBackend(modelData.id);
                                }
                            }
                        }
                    }
                }

                Item {
                    id: header
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 52

                    MouseArea {
                        anchors.fill: parent
                        enabled: popout.floatingWindow !== null
                        cursorShape: enabled ? Qt.OpenHandCursor : Qt.ArrowCursor
                        onPressed: popout.floatingWindow.startSystemMove()
                    }
                    AgentShape {
                        id: headerShape
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Column {
                        anchors.left: headerShape.right
                        anchors.leftMargin: Theme.spacingM
                        anchors.right: controls.left
                        anchors.rightMargin: Theme.spacingM
                        anchors.verticalCenter: parent.verticalCenter

                        StyledText {
                            text: root.agentName
                            font.pixelSize: Theme.fontSizeXLarge
                            font.weight: Font.DemiBold
                            color: Theme.surfaceText
                        }
                        StyledText {
                            width: parent.width
                            text: root.statusText
                            elide: Text.ElideRight
                            wrapMode: Text.NoWrap
                            font.pixelSize: Theme.fontSizeSmall
                            color: root.waiting ? Theme.tertiary : ChatService.busy ? Theme.primary : Theme.surfaceVariantText
                        }
                    }
                    Row {
                        id: controls
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Theme.spacingS

                        // More agents than fit side by side open as a list.
                        DButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: ChatService.providers.length > 3
                            enabled: !ChatService.busy
                            text: ChatService.provider.label
                            iconName: popout.picking ? "expand_less" : "expand_more"
                            variant: "tonal"
                            Accessible.name: "Agent: " + ChatService.provider.label + ". Change"
                            onClicked: {
                                popout.choosing = false;
                                popout.picking = !popout.picking;
                            }
                        }
                        DButtonGroup {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: ChatService.providers.length > 1 && ChatService.providers.length <= 3
                            model: ChatService.providers.map(p => p.label)
                            maximumWidth: 340
                            size: "small"
                            checkEnabled: false
                            enabled: !ChatService.busy
                            opacity: enabled ? 1 : 0.5
                            currentIndex: ChatService.providers.findIndex(p => p.id === ChatService.backend)
                            onSelectionChanged: (index, selected) => {
                                if (selected)
                                    ChatService.setBackend(ChatService.providers[index].id);
                            }
                        }
                        DActionButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: ChatService.handoffTargets.length > 0 && ChatService.messages.count > 0
                            enabled: !ChatService.busy
                            iconName: "open_in_new"
                            tooltipText: "Continue in\u2026"
                            Accessible.name: "Continue in another app"
                            onClicked: {
                                const targets = ChatService.handoffTargets;
                                const wanted = PluginService.loadPluginData("desktopChat", "handoff-" + ChatService.backend, "ask");
                                if (targets.length === 1 || targets.includes(wanted))
                                    popout.handOff(targets.length === 1 ? targets[0] : wanted);
                                else {
                                    popout.picking = false;
                                    popout.choosing = !popout.choosing;
                                }
                            }
                        }
                        DActionButton {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "edit_square"
                            tooltipText: "New chat"
                            Accessible.name: "New chat"
                            onClicked: ChatService.newChat()
                        }
                        DActionButton {
                            anchors.verticalCenter: parent.verticalCenter
                            iconName: "push_pin"
                            iconFilled: popout.floatingWindow !== null
                            iconColor: iconFilled ? Theme.primary : Theme.surfaceVariantText
                            tooltipText: popout.floatingWindow ? "Unpin" : "Keep open in a window you can move"
                            Accessible.name: popout.floatingWindow ? "Unpin" : "Pin"
                            onClicked: popout.togglePin()
                        }
                        DActionButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: popout.floatingWindow !== null
                            iconName: "close"
                            tooltipText: "Close"
                            Accessible.name: "Close"
                            onClicked: popout.closePopout()
                        }
                    }
                }

                Column {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: attachmentRow.top
                    anchors.bottomMargin: Theme.spacingL
                    visible: ChatService.messages.count === 0 || !ChatService.readFolder
                    spacing: Theme.spacingXS

                    AgentShape {
                        size: 104
                    }
                    Item {
                        width: 1
                        height: Theme.spacingM
                    }
                    StyledText {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: !ChatService.readFolder ? "Which folder can I read?" : popout.starters?.title ?? "What should we change?"
                        font.pixelSize: Theme.fontSizeXXLarge
                        font.weight: Font.DemiBold
                        color: Theme.surfaceText
                    }
                    StyledText {
                        width: parent.width
                        text: ChatService.readFolder ? popout.starters?.status || " "
                            : "Agents can read everything in it without asking, and what they read goes to their provider. Outside it, they should ask first.\n\nFor help with your desktop, choose your compositor's settings, such as ~/.config/hypr or ~/.config/niri. Avoid folders with passwords or keys."
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeMedium
                        color: Theme.surfaceVariantText
                    }
                    Item {
                        width: 1
                        height: Theme.spacingM
                    }

                    StyledText {
                        width: parent.width
                        visible: !ChatService.readFolder && ChatService.folderError !== ""
                        text: ChatService.folderError
                        wrapMode: Text.WordWrap
                        font.pixelSize: Theme.fontSizeMedium
                        color: Theme.error
                    }
                    DButton {
                        visible: !ChatService.readFolder
                        text: "Choose a folder"
                        iconName: "folder_open"
                        onClicked: root.chooseFolder()
                    }

                    Repeater {
                        id: starterRows
                        model: ChatService.readFolder ? popout.starters?.items ?? [] : []

                        StyledRect {
                            id: suggestion

                            required property var modelData
                            required property int index

                            width: parent.width
                            height: 48
                            readonly property bool isContinue: modelData.kind === "continue"

                            color: isContinue ? (suggestionArea.containsMouse ? Theme.primaryContainer : Theme.secondaryContainer)
                                : suggestionArea.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainerHigh
                            radius: Theme.cornerRadiusXS
                            topLeftRadius: index === 0 ? Theme.cornerRadiusL : radius
                            topRightRadius: topLeftRadius
                            bottomLeftRadius: index === starterRows.count - 1 ? Theme.cornerRadiusL : radius
                            bottomRightRadius: bottomLeftRadius
                            activeFocusOnTab: true
                            border.width: activeFocus ? 2 : 0
                            border.color: Theme.primary
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.text

                            function use() {
                                // Rows with a fill are half a sentence for the user to finish.
                                if (!modelData.fill) {
                                    list.stick = true;
                                    ChatService.send(modelData.text);
                                    input.forceActiveFocus();
                                    return;
                                }
                                input.text = modelData.fill;
                                input.cursorPosition = input.length;
                                input.forceActiveFocus();
                            }

                            Keys.onReturnPressed: use()
                            Keys.onSpacePressed: use()

                            DIcon {
                                id: suggestionIcon
                                x: Theme.spacingL
                                anchors.verticalCenter: parent.verticalCenter
                                name: suggestion.modelData.icon
                                size: Theme.iconSizeMedium
                                color: suggestion.isContinue ? Theme.onSecondaryContainer : Theme.primary
                            }
                            StyledText {
                                anchors.left: suggestionIcon.right
                                anchors.leftMargin: Theme.spacingM
                                anchors.right: parent.right
                                anchors.rightMargin: Theme.spacingM
                                anchors.verticalCenter: parent.verticalCenter
                                text: suggestion.modelData.text
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                font.pixelSize: Theme.fontSizeMedium
                                color: suggestion.isContinue ? Theme.onSecondaryContainer : Theme.surfaceText
                            }
                            MouseArea {
                                id: suggestionArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: suggestion.use()
                            }
                        }
                    }
                }

                DListView {
                    id: list

                    property bool stick: true

                    anchors.top: header.bottom
                    anchors.topMargin: Theme.spacingS
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: approval.visible ? approval.top : attachmentRow.top
                    anchors.bottomMargin: Theme.spacingM
                    clip: true
                    // Even empty, it would take clicks meant for the suggestions under it.
                    visible: ChatService.messages.count > 0 && ChatService.readFolder !== ""
                    model: ChatService.messages
                    onMovementEnded: stick = atYEnd
                    onContentHeightChanged: if (stick) Qt.callLater(positionViewAtEnd)
                    onHeightChanged: if (stick) Qt.callLater(positionViewAtEnd)

                    delegate: Item {
                        id: row

                        required property int index
                        required property string role
                        required property string text
                        readonly property string previousRole: index > 0 ? (ChatService.messages.get(index - 1)?.role ?? "") : ""
                        readonly property bool chained: role === "tool" && previousRole === "tool"
                        readonly property real gap: index === 0 || chained ? 0 : Theme.spacingL

                        width: list.width
                        height: gap + content.height

                        Loader {
                            id: content
                            y: row.gap
                            width: parent.width
                            sourceComponent: row.role === "user" ? userMessage : row.role === "tool" ? toolStep : row.role === "error" ? errorMessage : reply
                        }

                        Component {
                            id: userMessage

                            Item {
                                readonly property var parts: View.splitAttachments(row.text)

                                height: bubble.height

                                StyledRect {
                                    id: bubble

                                    anchors.right: parent.right
                                    width: Math.min(parent.width * 0.82, Math.max(typed.visible ? typed.implicitWidth : 0, files.visible ? 220 : 0) + Theme.spacingL * 2)
                                    height: bubbleColumn.height + Theme.spacingM * 2
                                    radius: Theme.cornerRadiusL
                                    bottomRightRadius: Theme.cornerRadiusXS
                                    color: Theme.primaryContainer

                                    Column {
                                        id: bubbleColumn
                                        x: Theme.spacingL
                                        y: Theme.spacingM
                                        width: parent.width - Theme.spacingL * 2
                                        spacing: Theme.spacingS

                                        PlainText {
                                            id: typed
                                            width: parent.width
                                            visible: text !== ""
                                            text: parts.text
                                            color: Theme.onPrimaryContainer
                                        }
                                        Column {
                                            id: files
                                            width: parent.width
                                            visible: parts.paths.length > 0
                                            spacing: Theme.spacingXS

                                            Repeater {
                                                model: parts.paths

                                                Row {
                                                    id: sentFile
                                                    required property string modelData
                                                    spacing: Theme.spacingS

                                                    FileThumb {
                                                        path: sentFile.modelData
                                                        iconColor: Theme.onPrimaryContainer
                                                    }
                                                    StyledText {
                                                        width: files.width - 40 - Theme.spacingS
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: sentFile.modelData.split("/").pop()
                                                        elide: Text.ElideMiddle
                                                        wrapMode: Text.NoWrap
                                                        font.pixelSize: Theme.fontSizeSmall
                                                        color: Theme.onPrimaryContainer
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Component {
                            id: toolStep

                            Item {
                                readonly property var info: View.step(row.text)

                                height: 32

                                Rectangle {
                                    visible: row.chained
                                    x: 13
                                    y: -4
                                    width: 2
                                    height: 8
                                    color: Theme.outlineVariant
                                }
                                Rectangle {
                                    id: stepIcon
                                    y: 2
                                    width: 28
                                    height: 28
                                    radius: 14
                                    color: Theme.secondaryContainer

                                    DIcon {
                                        anchors.centerIn: parent
                                        name: info.icon
                                        size: Theme.iconSizeSmall
                                        color: Theme.onSecondaryContainer
                                    }
                                }
                                StyledText {
                                    anchors.left: stepIcon.right
                                    anchors.leftMargin: Theme.spacingS
                                    anchors.right: parent.right
                                    anchors.verticalCenter: stepIcon.verticalCenter
                                    text: info.label
                                    elide: Text.ElideMiddle
                                    wrapMode: Text.NoWrap
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.surfaceVariantText
                                }
                            }
                        }

                        Component {
                            id: errorMessage

                            StyledRect {
                                height: errorText.implicitHeight + Theme.spacingM * 2
                                radius: Theme.cornerRadiusM
                                color: Theme.errorContainer

                                DIcon {
                                    id: errorIcon
                                    x: Theme.spacingM
                                    y: Theme.spacingM
                                    name: "error"
                                    size: Theme.iconSizeMedium
                                    color: Theme.onErrorContainer
                                }
                                PlainText {
                                    id: errorText
                                    anchors.left: errorIcon.right
                                    anchors.leftMargin: Theme.spacingS
                                    anchors.right: parent.right
                                    anchors.rightMargin: Theme.spacingM
                                    y: Theme.spacingM
                                    text: row.text
                                    color: Theme.onErrorContainer
                                }
                            }
                        }

                        Component {
                            id: reply

                            Column {
                                id: replyColumn
                                readonly property var parts: View.segments(row.text)

                                spacing: Theme.spacingM

                                // A count, not the array, so streaming updates blocks in place.
                                Repeater {
                                    model: replyColumn.parts.length

                                    Loader {
                                        id: block
                                        required property int index
                                        readonly property var part: replyColumn.parts[index] ?? { code: false, text: "" }

                                        width: replyColumn.width
                                        sourceComponent: part.code ? codeBlock : prose

                                        Component {
                                            id: prose

                                            PlainText {
                                                textFormat: TextEdit.MarkdownText
                                                text: Chat.safeMarkdown(block.part.text)
                                                onLinkActivated: link => {
                                                    if (/^https?:/i.test(link))
                                                        Qt.openUrlExternally(link);
                                                }
                                            }
                                        }
                                        Component {
                                            id: codeBlock

                                            StyledRect {
                                                height: Math.max(codeText.implicitHeight, copyButton.height) + Theme.spacingS * 2
                                                radius: Theme.cornerRadiusM
                                                color: Theme.surfaceContainerHighest

                                                PlainText {
                                                    id: codeText
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: Theme.spacingM
                                                    anchors.right: copyButton.left
                                                    anchors.rightMargin: Theme.spacingS
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: block.part.text
                                                    wrapMode: TextEdit.WrapAnywhere
                                                    font.family: Theme.monoFontFamily
                                                    font.pixelSize: Theme.fontSizeSmall
                                                }
                                                DActionButton {
                                                    id: copyButton

                                                    property bool copied: false

                                                    anchors.right: parent.right
                                                    anchors.top: parent.top
                                                    anchors.margins: Theme.spacingS
                                                    iconName: copied ? "check" : "content_copy"
                                                    tooltipText: copied ? "Copied" : "Copy"
                                                    onClicked: {
                                                        Quickshell.clipboardText = block.part.text;
                                                        copied = true;
                                                        copiedTimer.restart();
                                                    }

                                                    Timer {
                                                        id: copiedTimer
                                                        interval: 1500
                                                        onTriggered: copyButton.copied = false
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                StyledRect {
                    id: approval

                    readonly property var request: ChatService.pending[0] ?? null

                    visible: request !== null
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: attachmentRow.top
                    anchors.bottomMargin: Theme.spacingM
                    height: approvalColumn.height + Theme.spacingL * 2
                    radius: Theme.cornerRadiusL
                    color: Theme.tertiaryContainer

                    Column {
                        id: approvalColumn
                        x: Theme.spacingL
                        y: Theme.spacingL
                        width: parent.width - Theme.spacingL * 2
                        spacing: Theme.spacingM

                        StyledText {
                            width: parent.width
                            text: approval.request ? View.question(approval.request.tool, approval.request.kind) : ""
                            font.pixelSize: Theme.fontSizeLarge
                            font.weight: Font.DemiBold
                            color: Theme.onTertiaryContainer
                        }

                        StyledRect {
                            width: parent.width
                            height: detailScroll.height + Theme.spacingM * 2
                            radius: Theme.cornerRadiusM
                            color: Theme.surface

                            DFlickable {
                                id: detailScroll
                                x: Theme.spacingM
                                y: Theme.spacingM
                                width: parent.width - Theme.spacingM * 2
                                height: Math.min(220, detail.implicitHeight)
                                contentWidth: width
                                contentHeight: detail.implicitHeight
                                clip: true

                                PlainText {
                                    id: detail
                                    width: detailScroll.width
                                    text: approval.request?.detail ?? ""
                                    wrapMode: TextEdit.WrapAnywhere
                                    font.family: Theme.monoFontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }
                            }
                        }

                        Row {
                            anchors.right: parent.right
                            spacing: Theme.spacingS

                            DButton {
                                text: "Deny"
                                backgroundColor: "transparent"
                                textColor: Theme.onTertiaryContainer
                                onClicked: ChatService.answer(false)
                            }
                            DButton {
                                text: "Allow"
                                iconName: "check"
                                backgroundColor: Theme.onTertiaryContainer
                                textColor: Theme.tertiaryContainer
                                onClicked: ChatService.answer(true)
                            }
                        }
                    }
                }

                Flow {
                    id: attachmentRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: inputBox.top
                    anchors.bottomMargin: ChatService.attachments.length ? Theme.spacingS : 0
                    spacing: Theme.spacingS

                    Repeater {
                        model: ChatService.attachments

                        StyledRect {
                            id: chip

                            required property string modelData

                            width: 190
                            height: 52
                            radius: Theme.cornerRadiusM
                            color: Theme.secondaryContainer

                            FileThumb {
                                id: chipThumb
                                x: Theme.spacingS
                                anchors.verticalCenter: parent.verticalCenter
                                path: chip.modelData
                                iconColor: Theme.onSecondaryContainer
                            }
                            StyledText {
                                anchors.left: chipThumb.right
                                anchors.leftMargin: Theme.spacingS
                                anchors.right: removeButton.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: chip.modelData.split("/").pop()
                                elide: Text.ElideMiddle
                                wrapMode: Text.NoWrap
                                font.pixelSize: Theme.fontSizeSmall
                                color: Theme.onSecondaryContainer
                            }
                            DActionButton {
                                id: removeButton
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                iconName: "close"
                                iconSize: Theme.iconSizeSmall
                                iconColor: Theme.onSecondaryContainer
                                tooltipText: "Remove"
                                Accessible.name: "Remove attachment"
                                onClicked: ChatService.detach(chip.modelData)
                            }
                        }
                    }
                }

                StyledRect {
                    id: inputBox
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: Math.min(150, Math.max(sendButton.height, input.implicitHeight) + Theme.spacingS * 2)
                    radius: Math.min(height / 2, Theme.cornerRadiusXL)
                    color: Theme.surfaceContainerHighest
                    border.width: input.activeFocus ? 2 : 0
                    border.color: Theme.primary

                    DFlickable {
                        id: inputScroll
                        anchors.left: parent.left
                        anchors.leftMargin: Theme.spacingL + Theme.spacingXS
                        anchors.right: sendButton.left
                        anchors.rightMargin: Theme.spacingS
                        anchors.verticalCenter: parent.verticalCenter
                        height: Math.min(input.implicitHeight, inputBox.height - Theme.spacingS * 2)
                        contentWidth: width
                        contentHeight: input.implicitHeight
                        clip: true
                        fadeEdges: false

                        PlainText {
                            id: input
                            width: inputScroll.width
                            readOnly: false
                            Accessible.name: "Message"

                            onTextChanged: ChatService.draft = text

                            function submit() {
                                if (ChatService.send(text)) {
                                    list.stick = true;
                                    clear();
                                }
                            }

                            onCursorRectangleChanged: {
                                const r = cursorRectangle;
                                if (r.y < inputScroll.contentY)
                                    inputScroll.contentY = r.y;
                                else if (r.y + r.height > inputScroll.contentY + inputScroll.height)
                                    inputScroll.contentY = r.y + r.height - inputScroll.height;
                            }
                            Keys.onPressed: event => {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                    submit();
                                    event.accepted = true;
                                } else if (event.matches(StandardKey.Paste)) {
                                    ChatService.paste(() => input.paste());
                                    event.accepted = true;
                                }
                            }

                            StyledText {
                                visible: !input.text
                                text: ChatService.readFolder ? "Message " + root.agentName : "Choose a folder first"
                                color: Theme.surfaceVariantText
                                font.pixelSize: Theme.fontSizeMedium
                            }
                        }
                    }

                    DActionButton {
                        id: sendButton
                        readonly property bool ready: ChatService.busy || ChatService.readFolder !== "" && (input.text.trim() !== "" || ChatService.attachments.length > 0)

                        anchors.right: parent.right
                        anchors.rightMargin: Theme.spacingS
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Theme.spacingS
                        buttonSize: 40
                        iconName: ChatService.busy ? "stop" : "arrow_upward"
                        iconFilled: ChatService.busy
                        backgroundColor: ready ? Theme.primary : Theme.surfaceContainerHigh
                        iconColor: ready ? Theme.onPrimary : Theme.surfaceVariantText
                        tooltipText: ChatService.busy ? "Stop" : "Send"
                        Accessible.name: tooltipText
                        onClicked: ChatService.busy ? ChatService.interrupt() : input.submit()
                    }
                }
            }
        }
    }
}
