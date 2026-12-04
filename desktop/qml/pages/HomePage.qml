import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Velune 1.0

ScrollView {
    id: page

    clip: true
    contentWidth: availableWidth
    ScrollBar.vertical.policy: ScrollBar.AsNeeded

    // Existing Velune backend data.
    property var homeModel: []
    property var currentSong: ({})
    property bool isPlaying: false

    // Explicit models for data not currently exposed by the backend.
    property var heroItem: ({})
    property var quickItems: []
    property var shelves: []
    property var recentlyPlayed: []
    property var newReleases: []
    property var forYou: []
    property var concerts: []
    property var upcoming: []
    property var podcastItems: []
    property var radioItems: []

    // Main.qml callbacks. Keep backend actions in their existing Main.qml functions.
    property var navigatePage: function(name) {}
    property var openItem: function(item) {}
    property var setSection: function(value) {}
    property var setScope: function(value) {}
    property var applyLibraryFilter: function() {}
    property var setLibraryOverview: function(value) {}
    property var togglePlayback: function() {}
    property var menuItem: function(item) {}

    readonly property string todayLabel: new Date().toLocaleDateString(
        Qt.locale(), "dddd, d MMMM"
    )

    readonly property var resolvedHero: {
        if (heroItem && heroItem.id)
            return heroItem;
        if (currentSong && currentSong.id)
            return currentSong;
        return {};
    }

    readonly property var resolvedQuickItems: {
        const result = [];
        result.push({
            title: "Liked songs",
            subtitle: "Your favorite tracks",
            kind: "liked",
            artwork: "",
            id: ""
        });

        const source = quickItems.length ? quickItems : (homeModel || []);
        for (let i = 0; i < source.length && result.length < 9; ++i)
            result.push(source[i]);

        while (result.length < 9) {
            const index = result.length - 1;
            result.push({
                title: ["Daily mix 1", "Daily mix 2", "Your library",
                        "Recently played", "Downloads", "Explore",
                        "Your playlists", "Discover"][index] || "Your library",
                subtitle: "",
                artwork: "",
                id: ""
            });
        }
        return result;
    }

    function openQuickItem(item, index) {
        if (index === 0 || item.kind === "liked") {
            setSection("songs");
            setScope("liked");
            applyLibraryFilter();
            navigatePage("Library");
            setLibraryOverview(false);
            return;
        }

        if (item.id) {
            openItem(item);
            return;
        }

        setScope("all");
        applyLibraryFilter();
        navigatePage("Library");
    }

    function openShelfItem(item) {
        if (item && item.id)
            openItem(item);
    }

    function shelfSubtitle(item) {
        return item.subtitle || item.artist || item.description || "";
    }

    function shelfArtwork(item) {
        return item.artwork || item.image || "";
    }

    function openShelfMore(shelf) {
        if (shelf && shelf.route) {
            navigatePage(shelf.route);
            return;
        }
        navigatePage("Library");
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: 28

        // Greeting
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 20
            spacing: 7

            Text {
                text: "Welcome back"
                color: "white"
                font.pixelSize: 40
                font.weight: Font.Bold
                font.letterSpacing: -1.6
            }

            Text {
                text: page.todayLabel + "  ·  Your music, right where you left it."
                color: "#818181"
                font.pixelSize: 13
            }
        }

        // Continue listening / currently playing hero.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 218
            radius: 18
            color: "#151515"
            visible: !!page.resolvedHero.id

            RowLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 22

                Artwork {
                    Layout.preferredWidth: 176
                    Layout.preferredHeight: 176
                    source: page.resolvedHero.artwork || ""
                    symbol: "♫"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 9

                    Text {
                        text: page.isPlaying ? "NOW PLAYING" : "CONTINUE WHERE YOU LEFT OFF"
                        color: "#999999"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.resolvedHero.title || page.resolvedHero.name || "Continue listening"
                        color: "white"
                        font.pixelSize: 27
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.resolvedHero.artist || page.resolvedHero.subtitle || ""
                        color: "#999999"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    Item { Layout.fillHeight: true }

                    RowLayout {
                        spacing: 10

                        ActionButton {
                            text: page.isPlaying ? "Pause" : "Play"
                            primary: true
                            onClicked: {
                                if (page.isPlaying)
                                    page.togglePlayback();
                                else
                                    page.openShelfItem(page.resolvedHero);
                            }
                        }

                        ActionButton {
                            text: "Open"
                            onClicked: page.openShelfItem(page.resolvedHero)
                        }
                    }
                }
            }
        }

        // Quick access grid.
        GridLayout {
            Layout.fillWidth: true
            columns: page.width < 760 ? 2 : 3
            rowSpacing: 12
            columnSpacing: 14

            Repeater {
                model: page.resolvedQuickItems

                delegate: Rectangle {
                    id: quickTile

                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredHeight: 82
                    radius: 13
                    color: quickHover.hovered ? "#242424" : "#141414"

                    Behavior on color {
                        ColorAnimation { duration: 130 }
                    }

                    HoverHandler { id: quickHover }

                    TapHandler {
                        onTapped: page.openQuickItem(quickTile.modelData, quickTile.index)
                    }

                    TapHandler {
                        acceptedButtons: Qt.RightButton
                        onTapped: {
                            if (quickTile.modelData && quickTile.modelData.id)
                                page.menuItem(quickTile.modelData)
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 10
                        spacing: 12

                        Artwork {
                            Layout.preferredWidth: 61
                            Layout.preferredHeight: 61
                            source: quickTile.modelData.artwork || ""
                            symbol: quickTile.index === 0 ? "♥" : "♫"
                            color: quickTile.index === 0 ? "#262626" : "#191919"
                        }

                        Text {
                            Layout.fillWidth: true
                            text: quickTile.modelData.title || ""
                            color: "white"
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                        }

                        Text {
                            text: "▶"
                            color: "white"
                            visible: quickHover.hovered
                            Layout.rightMargin: 6
                        }
                    }
                }
            }
        }

        // Horizontal shelves, in backend-provided order.
        Repeater {
            model: page.shelves

            delegate: ColumnLayout {
                id: shelfSection

                required property var modelData
                Layout.fillWidth: true
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        text: shelfSection.modelData.title || ""
                        color: "white"
                        font.pixelSize: 24
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }

                    Text {
                        text: shelfSection.modelData.subtitle || ""
                        color: "#777777"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        visible: text.length > 0
                    }

                    ActionButton {
                        visible: !!shelfSection.modelData.more
                        text: shelfSection.modelData.moreText || "View all  →"
                        onClicked: page.openShelfMore(shelfSection.modelData)
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: shelfSection.modelData.cardHeight || 238
                    orientation: ListView.Horizontal
                    spacing: 16
                    clip: true
                    model: shelfSection.modelData.items || []
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Rectangle {
                        id: shelfCard

                        required property var modelData
                        required property int index

                        width: shelfSection.modelData.cardWidth || 174
                        height: ListView.view.height
                        radius: 14
                        color: cardHover.hovered ? "#1d1d1d" : "#111111"

                        Behavior on color {
                            ColorAnimation { duration: 130 }
                        }

                        HoverHandler { id: cardHover }

                        TapHandler {
                            onTapped: page.openShelfItem(shelfCard.modelData)
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: page.menuItem(shelfCard.modelData)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 9

                            Artwork {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                source: page.shelfArtwork(shelfCard.modelData)
                                symbol: shelfCard.modelData.symbol || "♫"
                            }

                            Text {
                                Layout.fillWidth: true
                                text: shelfCard.modelData.title || shelfCard.modelData.name || ""
                                color: "white"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: page.shelfSubtitle(shelfCard.modelData)
                                color: "#858585"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }

                        ActionButton {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 16
                            visible: cardHover.hovered
                            opacity: visible ? 1 : 0
                            text: "▶"
                            primary: true
                            radius: 24
                            implicitWidth: 44
                            implicitHeight: 44
                            onClicked: page.openShelfItem(shelfCard.modelData)
                        }
                    }
                }
            }
        }

        // Optional backend sections. They remain empty until their models are supplied.
        Repeater {
            model: [
                { title: "Recently played", items: page.recentlyPlayed },
                { title: "New releases", items: page.newReleases },
                { title: "Made for you", items: page.forYou },
                { title: "Nearby concerts", items: page.concerts },
                { title: "Upcoming", items: page.upcoming },
                { title: "Podcasts", items: page.podcastItems },
                { title: "Radio", items: page.radioItems }
            ]

            delegate: ColumnLayout {
                required property var modelData
                Layout.fillWidth: true
                spacing: 12
                visible: (modelData.items || []).length > 0

                Text {
                    text: modelData.title
                    color: "white"
                    font.pixelSize: 24
                    font.weight: Font.Bold
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 238
                    orientation: ListView.Horizontal
                    spacing: 16
                    clip: true
                    model: modelData.items || []

                    delegate: Rectangle {
                        required property var modelData
                        width: 174
                        height: 238
                        radius: 14
                        color: "#111111"

                        TapHandler {
                            onTapped: page.openShelfItem(parent.modelData)
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: page.menuItem(parent.modelData)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 9
                            spacing: 8

                            Artwork {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                source: modelData.artwork || modelData.image || ""
                                symbol: modelData.symbol || "♫"
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.title || modelData.name || ""
                                color: "white"
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.artist || modelData.subtitle || ""
                                color: "#858585"
                                font.pixelSize: 11
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }

        Item {
            Layout.preferredHeight: 24
        }
    }
}
