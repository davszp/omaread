import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The contents, in a dialog over the page like the rest of the family's,
// set as the book's own contents page: in its type, with leaders to the
// page numbers. T, or the chapter's name in the footer, opens it on the
// chapter being read. Up and Down choose, Enter goes there, and Escape, T
// or a click outside puts it away. A part the reader isn't in is folded
// to one line with its count of chapters, so a long book opens on a page
// of it, not hundreds of lines: Enter, a click or Right opens it out, and
// Left folds the part the chosen line is in.
Popup {
    id: contents
    objectName: "contents"
    function toggle() { visible ? close() : open() }
    anchors.centerIn: Overlay.overlay
    width: Math.min(Math.round(win.uiSize * 33), win.width - 48)
    height: Math.min(implicitHeight, Math.round(win.height * 0.8))
    modal: true
    focus: true
    // No title: the list is plainly the contents, and says so to a screen reader.
    topPadding: 18
    bottomPadding: 12
    leftPadding: 14
    rightPadding: 18
    Overlay.modal: win.dimmer
    background: DialogBackground {}
    enter: Transition {}
    exit: Transition {}

    readonly property var toc: backend.toc
    // The part each entry is in. Kept apart from the entries, which are
    // told again once the chapters' opening words are found: that
    // changes what the lines say, not which there are, and the list
    // keeps its place.
    property var parents: []
    function takeParents() {
        const parents = toc.map(entry => entry.parent)
        if (JSON.stringify(parents) !== JSON.stringify(contents.parents))
            contents.parents = parents
    }
    onTocChanged: takeParents()
    Component.onCompleted: takeParents()
    // The entries opened out, by their place in the contents.
    property var unfolded: ({})
    // The entries shown, in order: each heading whose part is open, and
    // what is under it if it is open too.
    readonly property var rows: {
        const rows = []
        const shown = []
        for (let i = 0; i < parents.length; i++) {
            const parent = parents[i]
            shown[i] = parent < 0 || (shown[parent] && unfolded[parent] === true)
            if (shown[i])
                rows.push(i)
        }
        return rows
    }
    required property string typeface
    required property real scrollOffset
    readonly property int size: Math.round(win.uiSize * 1.05)
    // The chapters' numbers stand in a column as wide as the widest of
    // them, and a little room after: XXXVIII wants more than I.
    FontMetrics {
        id: numerals
        font.family: contents.typeface
        font.pixelSize: Math.round(contents.size * 0.95)
    }
    readonly property real numberWidth: {
        let widest = numerals.advanceWidth("XX")
        for (const entry of toc)
            if (entry.opening)
                widest = Math.max(widest, numerals.advanceWidth(entry.number))
        return Math.ceil(widest + size * 0.8)
    }

    // Opened out are the parts the chapter being read is in, and only
    // they: each time, as a book's contents page would show it. A part
    // holding most of the book is the book itself, under its title, and
    // is always open.
    function unfoldAround(entry) {
        const open = {}
        for (let i = 0; i < toc.length; i++)
            if (toc[i].chapters * 2 > toc.length)
                open[i] = true
        for (let at = entry; at >= 0; at = toc[at].parent)
            open[at] = true
        unfolded = open
    }
    function rowOf(entry) {
        for (let at = entry; at >= 0; at = toc[at].parent) {
            const row = rows.indexOf(at)
            if (row >= 0)
                return row
        }
        return 0
    }
    // The list is made anew, and would go back to its top: it keeps its
    // place, since what is above the part is as it was, and the part
    // stays in sight.
    function setFolded(entry, folded) {
        const open = Object.assign({}, unfolded)
        if (folded)
            delete open[entry]
        else
            open[entry] = true
        const kept = chapters.contentY
        unfolded = open
        chapters.currentIndex = rowOf(entry)
        chapters.contentY = kept
        chapters.positionViewAtIndex(chapters.currentIndex, ListView.Contain)
    }
    // The chapter being read and the parts it is in: a part folded over
    // it is marked as the chapter would be.
    readonly property var readingIn: {
        const path = []
        for (let at = backend.tocIndex; at >= 0 && at < parents.length; at = parents[at])
            path.push(at)
        return path
    }
    function foldable(entry) { return entry >= 0 && toc[entry].chapters > 0 }
    function isFolded(entry) { return foldable(entry) && unfolded[entry] !== true }

    onAboutToShow: {
        unfoldAround(backend.tocIndex)
        chapters.currentIndex = rowOf(Math.max(0, backend.tocIndex))
        chapters.positionViewAtIndex(chapters.currentIndex, ListView.Center)
        chapters.forceActiveFocus()
    }
    onClosed: win.giveKeysBack()

    // A folded part opens; anything else is gone to.
    function choose(row) {
        const entry = rows[row]
        if (entry === undefined)
            return
        if (isFolded(entry)) {
            setFolded(entry, false)
            return
        }
        close()
        backend.goToEntry(entry)
        win.hintBack()
        Qt.callLater(win.restore)
    }
    // Right opens the chosen part; Left folds the part it is, or is in.
    function fold(row, folded) {
        const entry = rows[row]
        if (entry === undefined)
            return
        if (!folded) {
            if (isFolded(entry))
                setFolded(entry, false)
            return
        }
        const part = foldable(entry) && !isFolded(entry) ? entry : toc[entry].parent
        if (part >= 0)
            setFolded(part, true)
    }
    // The page an entry begins on: its own, where a file holds several
    // chapters, not the file's first.
    function pageOf(index) {
        if (backend.paged)
            return win.number(backend.pageOfEntry(index))
        return backend.pageCount > 0 ? win.number(backend.pageOfEntry(index)) : ""
    }
    readonly property string here: !backend.open ? ""
        : backend.paged ? qsTr("Page %1 of %2").arg(win.number(backend.section + 1)).arg(win.number(backend.sectionCount))
        : backend.pageCount > 0 ? qsTr("Page %1 of %2").arg(win.number(backend.pageAt(backend.section, scrollOffset))).arg(win.number(backend.pageCount))
        : ""

    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        Keys.onEscapePressed: contents.close()
        // A modal dialog keeps the window's shortcuts from the keys, so
        // the one that opened it is here again to put it away.
        Shortcut { sequence: "T"; enabled: contents.opened; onActivated: contents.close() }
        // A popup doesn't inherit the window's mirroring.
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: chapters.count === 0
            text: qsTr("This book has no table of contents. Use [ and ] to move between sections.")
            color: win.muted
            wrapMode: Text.Wrap
        }
        ListView {
            id: chapters
            objectName: "chapters"
            Accessible.name: qsTr("Contents")
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: contentHeight
            visible: count > 0
            clip: true
            model: contents.rows
            highlightMoveDuration: 0
            boundsBehavior: Flickable.StopAtBounds
            // Its height comes only after the dialog shows, at first all
            // of its lines' and then the dialog's: placed before, the
            // chapter would end up out of sight.
            onHeightChanged: if (contents.visible) positionViewAtIndex(currentIndex, ListView.Center)
            Keys.onReturnPressed: contents.choose(currentIndex)
            Keys.onEnterPressed: contents.choose(currentIndex)
            Keys.onRightPressed: contents.fold(currentIndex, win.rightToLeft)
            Keys.onLeftPressed: contents.fold(currentIndex, !win.rightToLeft)
            Keys.onPressed: event => event.accepted = win.moveList(chapters, event)

            // A part open is a quiet heading over its chapters, centred,
            // in spaced small capitals, or in italics under another; a
            // part folded, a chapter, or a page before the book proper, a
            // line with leaders to its page. A chapter named only by its
            // number shows what it begins with. What has been read is
            // quieter, and the chapter being read is in the accent's color.
            delegate: Item {
                id: line
                required property int index
                required property int modelData
                readonly property var entry: contents.toc[modelData] || ({})
                readonly property bool folded: contents.isFolded(modelData)
                readonly property bool heading: contents.foldable(modelData) && !folded
                readonly property bool inner: heading && entry.parent >= 0 && contents.toc[entry.parent].chapters > 0
                                              && contents.rows.indexOf(entry.parent) >= 0
                readonly property bool reading: modelData === backend.tocIndex
                                                || (folded && contents.readingIn.indexOf(modelData) >= 0)
                readonly property bool read: modelData < backend.tocIndex && !heading && !reading
                readonly property string page: heading ? "" : contents.pageOf(modelData)
                readonly property bool chosen: ListView.isCurrentItem && chapters.activeFocus
                readonly property bool lit: chosen || pointer.hovered
                readonly property color secondary: lit ? win.selectionInk : win.muted
                readonly property color ink: reading ? (lit ? win.selectedAccent : win.accentInk)
                                             : lit ? win.selectionInk : read || entry.front ? win.muted : theme.foreground
                width: ListView.view.width
                height: Math.round(contents.size * (heading ? (inner || index === 0 ? 2.1 : 2.9) : 1.95))
                Accessible.role: Accessible.ListItem
                Accessible.selected: ListView.isCurrentItem
                Accessible.name: (entry.title || "")
                                 + (entry.opening ? ": " + entry.opening : "")
                                 + (folded ? ", " + qsTr("%Ln chapters", "", entry.chapters) : "")
                                 + (page ? ", " + qsTr("page %1").arg(page) : "")
                Accessible.onPressAction: contents.choose(line.index)

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: line.heading && !line.inner && line.index > 0 ? Math.round(contents.size * 0.8) : 0
                    radius: Math.min(4, theme.radius)
                    color: line.lit ? theme.colors.selection : "transparent"
                    // The accent title marks the chapter being read. The
                    // margin marks the chapter Enter will open.
                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: contents.size
                        visible: line.chosen
                        color: win.selectedAccent
                    }
                }
                // An open part's heading.
                Label {
                    visible: line.heading
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(contents.size * 0.35)
                    horizontalAlignment: Text.AlignHCenter
                    text: line.entry.title || ""
                    font.family: contents.typeface
                    font.pixelSize: line.inner ? contents.size : Math.round(contents.size * 0.95)
                    font.capitalization: line.inner ? Font.MixedCase : Font.SmallCaps
                    font.letterSpacing: line.inner ? 0 : 1.2
                    font.italic: line.inner
                    color: line.reading ? line.ink : line.secondary
                    elide: Text.ElideRight
                }
                RowLayout {
                    visible: !line.heading
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 6
                    // A chapter's number, in a column of its own, before
                    // what it begins with.
                    Label {
                        visible: line.entry.opening !== undefined && line.entry.opening !== ""
                        Layout.preferredWidth: contents.numberWidth
                        Layout.alignment: Qt.AlignBaseline
                        horizontalAlignment: Text.AlignLeft
                        text: line.entry.number || ""
                        font.family: contents.typeface
                        font.pixelSize: Math.round(contents.size * 0.95)
                        font.capitalization: Font.SmallCaps
                        color: line.ink
                    }
                    Label {
                        id: name
                        // Its own width, rounded up, or a name that fits is cut.
                        Layout.maximumWidth: Math.ceil(implicitWidth) + 2
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBaseline
                        horizontalAlignment: Text.AlignLeft
                        readonly property bool opening: line.entry.opening !== undefined && line.entry.opening !== ""
                        text: opening ? line.entry.opening : (line.entry.title || "")
                        font.family: contents.typeface
                        font.pixelSize: contents.size
                        font.italic: opening || line.entry.front === true
                        font.weight: line.reading ? Font.DemiBold : Font.Normal
                        color: line.ink
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: line.folded
                        Layout.alignment: Qt.AlignBaseline
                        text: "· " + qsTr("%Ln chapters", "", line.entry.chapters || 0)
                        font.family: contents.typeface
                        font.pixelSize: Math.round(contents.size * 0.85)
                        color: line.secondary
                    }
                    // Leaders, dotted, to the page.
                    Item {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 12
                        Layout.preferredHeight: 1
                        Layout.alignment: Qt.AlignBaseline
                        Layout.topMargin: Math.round(contents.size * 0.15)
                        Row {
                            visible: line.page !== ""
                            anchors.right: parent.right
                            layoutDirection: Qt.RightToLeft
                            spacing: 3
                            clip: true
                            width: parent.width
                            Repeater {
                                model: Math.floor(parent.width / 4)
                                Rectangle {
                                    width: 1
                                    height: 1
                                    color: win.muted
                                    opacity: 0.6
                                }
                            }
                        }
                    }
                    Label {
                        visible: line.page !== ""
                        Layout.alignment: Qt.AlignBaseline
                        text: line.page
                        font.family: contents.typeface
                        font.pixelSize: Math.round(contents.size * 0.92)
                        font.features: { "onum": 1 }
                        color: line.reading ? line.ink : line.secondary
                    }
                    Label {
                        visible: line.folded
                        Layout.alignment: Qt.AlignBaseline
                        text: win.rightToLeft ? "‹" : "›"
                        font.family: contents.typeface
                        font.pixelSize: Math.round(contents.size * 0.95)
                        color: line.secondary
                    }
                }
                HoverHandler {
                    id: pointer
                    cursorShape: Qt.PointingHandCursor
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        chapters.currentIndex = line.index
                        contents.choose(line.index)
                    }
                }
            }
        }
        Label {
            Layout.fillWidth: true
            visible: chapters.count > 0 && contents.here !== ""
            horizontalAlignment: Text.AlignHCenter
            text: contents.here
            font.family: contents.typeface
            font.pixelSize: Math.round(contents.size * 0.85)
            font.features: { "onum": 1 }
            color: win.muted
        }
        Item {
            Layout.fillHeight: true
            visible: !chapters.visible
        }
    }
}
