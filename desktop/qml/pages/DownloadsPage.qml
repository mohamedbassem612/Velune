import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ColumnLayout {
    id: page

    property var downloads: ({})
    property var navigatePage
    property var setSettingsCategory
    property var downloadItems
    property var playItems
    property var menuItem

    spacing: 14

    Text {
        text: "Downloads"
        color: "white"
        font.pixelSize: 36
        font.weight: Font.Bold
        Layout.topMargin: 15
    }

    Text {
        text: "Choose or change your downloads folder in Settings → Storage."
        color: "#aaaaaa"
        wrapMode: Text.WrapAnywhere
        Layout.fillWidth: true
    }

    Text {
        text: "Completed songs are ready to play offline."
        color: "#777777"
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    RowLayout {
        ActionButton {
            text: "Storage settings"
            onClicked: {
                page.setSettingsCategory("Storage")
                page.navigatePage("Settings")
            }
        }

        ActionButton {
            text: "Scan folder"
            enabled: !!page.downloads.folder && !page.downloads.scanning && !page.downloads.busy
            onClicked: backend.action("downloadScan")
        }

        BusyIndicator {
            running: page.downloads.scanning || false
            visible: running
            implicitWidth: 28
            implicitHeight: 28
        }

        Text {
            text: page.downloads.scanning
                  ? "Scanning… " + (page.downloads.scanned || 0) + " files"
                  : (page.downloads.items || []).length + " songs · " + ((page.downloads.bytes || 0) / 1048576).toFixed(1) + " MB"
            color: "#999999"
        }
    }

    Text {
        text: page.downloads.error || ""
        visible: text.length > 0
        color: "#efab98"
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    ProgressBar {
        visible: page.downloads.busy || false
        value: page.downloads.progress || 0
        Layout.fillWidth: true
    }

    ListView {
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(180, count * 48)
        visible: count > 0
        clip: true
        model: page.downloads.jobs || []

        delegate: RowLayout {
            required property var modelData

            width: ListView.view.width
            height: 48

            Text {
                text: modelData.title || modelData.id
                color: "white"
                elide: Text.ElideRight
                Layout.fillWidth: true
            }

            Text {
                text: modelData.status
                color: "#999999"
            }

            ActionButton {
                text: "Retry"
                visible: modelData.status.indexOf("Failed") === 0
                onClicked: page.downloadItems([modelData])
            }

            ActionButton {
                text: modelData.status.indexOf("Failed") === 0 ? "Dismiss" : "Cancel"
                onClicked: backend.action("downloadCancel", {
                    "id": modelData.id
                })
            }
        }

        ScrollBar.vertical: ScrollBar {
        }
    }

    Text {
        text: "Use a song’s menu to download it, or choose Download all inside a collection."
        visible: (page.downloads.items || []).length === 0 && !page.downloads.scanning
        color: "#777777"
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    ListView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        clip: true
        model: page.downloads.items || []

        delegate: TrackRow {
            required property var modelData
            required property int index

            width: ListView.view.width
            entry: modelData
            number: index

            onActivated: page.playItems(page.downloads.items, index)
            onMenuRequested: page.menuItem(modelData)
        }

        ScrollBar.vertical: ScrollBar {
        }
    }
}
