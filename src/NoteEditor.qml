import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Ctrl+Enter keeps a note, or copies a read-only draft without closing it.
Popup {
    id: noteEditor
    // A second launch can hand us another book while this note is being
    // written. Keep the original book and its highlights until Keep or Cancel.
    onAboutToShow: {
        backend.holdOpening(true)
        noteInput.forceActiveFocus()
    }
    onClosed: {
        backend.holdOpening(false)
        if (backend.open) win.giveKeysBack()
    }
    objectName: "noteEditor"
    // There and gone at once, as in Plain and Folio.
    enter: Transition {}
    exit: Transition {}
    property int index: -1
    property string passage: ""
    property bool copied: false
    function edit(at) {
        index = at
        noteInput.text = at >= 0 && at < backend.highlights.length ? backend.highlights[at].note : ""
        open()
    }
    function submit() {
        if (!backend.canSave) {
            if (noteInput.text.trim() !== "") {
                backend.copyText(noteInput.text)
                copied = true
            }
            return
        }
        backend.setHighlightNote(index, noteInput.text)
        close()
    }
    anchors.centerIn: Overlay.overlay
    width: Math.min(560, win.width - 64)
    modal: true
    // A click beside it doesn't close it: a note half written would go with it.
    closePolicy: Popup.CloseOnEscape
    Overlay.modal: win.dimmer
    focus: true
    padding: 20
    background: DialogBackground {}
    Shortcut { sequence: "Alt+C"; enabled: noteEditor.opened; onActivated: noteEditor.close() }
    // Still consume Alt+K in a read-only draft so it can't type a stray K.
    Shortcut { sequence: "Alt+K"; enabled: noteEditor.opened; onActivated: if (backend.canSave) noteEditor.submit() }

    contentItem: ColumnLayout {
        spacing: 12
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true
        Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignLeft
            text: noteEditor.index >= 0 && noteEditor.index < backend.highlights.length
                  ? backend.highlights[noteEditor.index].text : noteEditor.passage
            visible: text !== ""
            textFormat: Text.PlainText
            font.family: prose.font.family
            font.italic: true
            color: win.muted
            wrapMode: Text.Wrap
            maximumLineCount: backend.canSave ? 4 : 2
            elide: Text.ElideRight
        }
        Label {
            Layout.fillWidth: true
            visible: !backend.canSave
            text: qsTr("This note won’t be saved. Copy it elsewhere, then restore library access and reopen Omaread.")
            wrapMode: Text.Wrap
        }
        ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(Math.round(win.uiSize * 9), win.height * 0.3)
            TextArea {
                id: noteInput
                objectName: "noteInput"
                placeholderText: qsTr("Your note")
                onTextChanged: noteEditor.copied = false
                wrapMode: TextEdit.Wrap
                Material.roundedScale: theme.radius
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && (event.modifiers & Qt.ControlModifier)) {
                        noteEditor.submit()
                        event.accepted = true
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Label {
                Layout.fillWidth: true
                text: backend.canSave ? qsTr("Ctrl+Enter to keep  ·  Esc to cancel")
                    : noteEditor.copied ? qsTr("Copied") : qsTr("Ctrl+Enter to copy")
                wrapMode: Text.Wrap
                color: win.muted
                font.pixelSize: Math.round(win.uiSize * 6 / 7)
            }
            // Alt and the underlined letter press them: the bare letter is
            // the note's.
            DialogButton {
                text: qsTr("Cancel")
                formattedText: qsTr("<u>C</u>ancel")
                onClicked: noteEditor.close()
            }
            DialogButton {
                primary: true
                objectName: "noteSubmit"
                text: backend.canSave ? qsTr("Keep") : qsTr("Copy note")
                formattedText: backend.canSave ? qsTr("<u>K</u>eep") : ""
                enabled: backend.canSave || noteInput.text.trim() !== ""
                onClicked: noteEditor.submit()
            }
        }
    }
}
