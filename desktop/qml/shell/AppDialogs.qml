import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Velune 1.0

Item {
    id: root

    visible: false

    property real uiScale: 1.0
    property real popupLimitW: 1000
    property real popupLimitH: 800
    property real playbackPosition: 0

    property var st: ({})
    property var collectionItems: []
    property var selectedItem: ({})

    property var playItemsHandler: function(items, index) {}
    property var downloadItemsHandler: function(items) {}
    property var menuItemHandler: function(item) {}
    property var saveDownloadFolderHandler: function(url) {}

    signal pendingDownloadsClearRequested()

    property alias backupSave: backupSaveDialog
    property alias backupOpen: backupOpenDialog
    property alias restoreConfirmation: restoreConfirmationDialog
    property alias downloadFolder: downloadFolderDialog
    property alias importDialog: importDialogDialog
    property alias collection: collectionDialog
    property alias lyrics: lyricsDialog
    property alias playlistEditor: playlistEditorDialog
    property alias tagEditor: tagEditorDialog
    property alias addPlaylist: addPlaylistDialog
    property alias playlistTitleField: playlistTitle
    property alias tagTextField: tagText

    FileDialog {
        id: backupSaveDialog
        title: "Save Velune backup"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "velune.json"
        nameFilters: ["Velune backup (*.velune.json)"]

        onAccepted: backend.action("backupExport", {
            "url": selectedFile.toString()
        })
    }

    FileDialog {
        id: backupOpenDialog
        title: "Open Velune backup"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Velune backup (*.velune.json *.json)"]

        onAccepted: backend.action("backupInspect", {
            "url": selectedFile.toString()
        })
    }

    Dialog {
        id: restoreConfirmationDialog

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(500, root.popupLimitW)
        title: "Restore this backup?"
        modal: true
        standardButtons: Dialog.Cancel | Dialog.Ok

        Label {
            width: parent.width
            wrapMode: Text.WordWrap
            text: "Backup: " + ((root.st.restorePreview || {}).createdAt || "Unknown date") + "\n" +
                ((root.st.restorePreview || {}).likes || 0) + " liked songs · " +
                ((root.st.restorePreview || {}).playlists || 0) + " playlists\n\n" +
                "Saved library and settings will be replaced, and Velune will restart. Music files and sign-in sessions are kept. A recovery snapshot of the current data is saved first."
        }

        onAccepted: backend.action("backupRestore")
    }

    FolderDialog {
        id: downloadFolderDialog

        objectName: "downloadFolderDialog"
        // Keep native dialogs enabled; the desktop platform theme provides the picker.
        title: "Choose where to save your downloads"

        onAccepted: {
            if (root.saveDownloadFolderHandler)
                root.saveDownloadFolderHandler(selectedFolder.toString())
        }

        onRejected: root.pendingDownloadsClearRequested()
    }

    FileDialog {
        id: importDialogDialog

        title: "Import local audio"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Audio (*.mp3 *.m4a *.flac *.ogg *.wav *.opus *.aac)"]

        onAccepted: {
            let paths = [];
            for (let i = 0; i < selectedFiles.length; i++)
                paths.push(selectedFiles[i].toString());

            backend.action("import", {
                "urls": paths
            });
        }
    }

    Dialog {
        id: collectionDialog

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(850, root.popupLimitW)
        height: Math.min(650, root.popupLimitH)
        title: root.st.collectionTitle || "Collection"
        modal: true
        standardButtons: Dialog.Close

        ColumnLayout {
            anchors.fill: parent

            RowLayout {
                ActionButton {
                    text: "Play all"
                    primary: true
                    enabled: root.collectionItems.length > 0
                    onClicked: root.playItemsHandler(root.collectionItems, 0)
                }

                ActionButton {
                    text: "Download all"
                    enabled: root.collectionItems.length > 0 && !root.st.collectionBusy
                    onClicked: root.downloadItemsHandler(root.collectionItems)
                }

                BusyIndicator {
                    running: root.st.collectionBusy || false
                    implicitWidth: 30
                    implicitHeight: 30
                }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.collectionItems

                delegate: TrackRow {
                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    entry: modelData
                    number: index

                    onActivated: root.playItemsHandler(root.collectionItems, index)
                    onMenuRequested: root.menuItemHandler(modelData)
                }

                ScrollBar.vertical: ScrollBar {}
            }
        }
    }

    Dialog {
        id: lyricsDialog

        readonly property string songId: root.st.playback?.song?.id || ""

        onSongIdChanged: if (visible) backend.action("lyrics")

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(700, root.popupLimitW)
        height: Math.min(650, root.popupLimitH)
        title: "Lyrics"
        modal: true
        standardButtons: Dialog.Close

        readonly property var lines: {
            const rows = [];
            const raw = root.st.lyrics || "";
            const offset = raw.match(/\[offset:\s*([+-]?\d+)\s*\]/i);

            for (const line of raw.split("\n")) {
                const timestamps = /^\s*((?:\[\d+:[0-5]\d(?:[.:]\d{1,3})?\])+)(.*)$/.exec(line);
                if (!timestamps)
                    continue;

                const pattern = /\[(\d+):([0-5]\d)(?:[.:](\d{1,3}))?\]/g;
                let tag;

                while ((tag = pattern.exec(timestamps[1])) !== null) {
                    const ms = (Number(tag[1]) * 60 + Number(tag[2])) * 1000
                        + Number(((tag[3] || "") + "000").slice(0, 3));

                    rows.push({
                        time: ms - (offset ? Number(offset[1]) : 0),
                        text: timestamps[2].trim()
                    });
                }
            }

            return rows.sort((a, b) => a.time - b.time);
        }

        contentItem: Item {
            ListView {
                id: timedLyrics

                anchors.fill: parent
                clip: true
                visible: lyricsDialog.lines.length > 0
                model: lyricsDialog.lines

                currentIndex: {
                    if (!lyricsDialog.visible)
                        return -1;

                    const rows = lyricsDialog.lines;
                    const position = root.playbackPosition;
                    let lo = 0;
                    let hi = rows.length;

                    while (lo < hi) {
                        const mid = Math.floor((lo + hi) / 2);

                        if (rows[mid].time <= position)
                            lo = mid + 1;
                        else
                            hi = mid;
                    }

                    return lo - 1;
                }

                onCurrentIndexChanged: {
                    if (currentIndex >= 0)
                        positionViewAtIndex(currentIndex, ListView.Center);
                }

                delegate: Text {
                    required property var modelData

                    width: timedLyrics.width
                    padding: 8
                    text: modelData.text
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    font.pixelSize: (root.st.preferences || {}).lyricsFontSize || 18
                    lineHeight: (root.st.preferences || {}).lyricsLineHeight || 1.4
                    font.bold: ListView.isCurrentItem
                    color: ListView.isCurrentItem ? "white" : "#999999"
                }
            }

            ScrollView {
                id: lyricsScroll

                visible: !timedLyrics.visible
                anchors.fill: parent
                contentWidth: availableWidth

                Text {
                    width: lyricsScroll.availableWidth
                    text: root.st.lyrics || "No lyrics are available for this song yet."
                    font.pixelSize: (root.st.preferences || {}).lyricsFontSize || 18
                    lineHeight: (root.st.preferences || {}).lyricsLineHeight || 1.4
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                    color: "#dddddd"
                }
            }
        }
    }

    Dialog {
        id: playlistEditorDialog

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(440, root.popupLimitW)
        title: root.selectedItem.id ? "Rename playlist" : "New playlist"
        modal: true
        standardButtons: Dialog.Save | Dialog.Cancel

        TextField {
            id: playlistTitle

            width: parent.width
            placeholderText: "Playlist name"
            maximumLength: 200
        }

        onAccepted: {
            if (playlistTitle.text.trim())
                backend.action("playlistSave", {
                    "id": root.selectedItem.id || "",
                    "title": playlistTitle.text,
                    "items": root.selectedItem.localTracks || root.selectedItem.songs || []
                });
        }
    }

    Dialog {
        id: tagEditorDialog

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(440, root.popupLimitW)
        title: "Playlist tags"
        modal: true
        standardButtons: Dialog.Save | Dialog.Cancel

        TextField {
            id: tagText

            width: parent.width
            placeholderText: "Comma-separated tags"
        }

        onAccepted: backend.action("tags", {
            "id": root.selectedItem.id,
            "tags": tagText.text.split(",").map(function(t) {
                return t.trim();
            }).filter(function(t) {
                return t.length > 0;
            })
        })
    }

    Dialog {
        id: addPlaylistDialog

        parent: Overlay.overlay
        anchors.centerIn: parent
        scale: root.uiScale
        width: Math.min(440, root.popupLimitW)
        height: Math.min(400, root.popupLimitH)
        title: "Add to playlist"
        modal: true
        standardButtons: Dialog.Close

        ListView {
            anchors.fill: parent
            model: root.st.playlists || []

            delegate: ActionButton {
                required property var modelData

                width: ListView.view.width
                text: modelData.title || "Playlist"

                onClicked: {
                    backend.action("playlistAdd", {
                        "id": modelData.id,
                        "item": root.selectedItem
                    });

                    addPlaylistDialog.close();
                }
            }
        }
    }
}
