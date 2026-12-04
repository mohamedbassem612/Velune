import QtQuick
import QtQuick.Controls
import Velune 1.0

Item {
    id: card

    // Album data
    property var album: ({})

    property string title: album.title
                           || album.name
                           || "Unknown album"

    readonly property string artistName: {
        const source = album.artistName
                       || album.artist
                       || album.artistLine;

        if (typeof source === "string" && source.trim().length > 0)
            return source.trim();

        if (source && typeof source.name === "string")
            return source.name;

        const artists = album.artists || [];

        if (Array.isArray(artists)) {
            return artists.map(function (artist) {
                if (typeof artist === "string")
                    return artist;

                return artist && artist.name
                        ? artist.name
                        : "";
            }).filter(function (name) {
                return name.length > 0;
            }).join(", ");
        }

        return "";
    }

    readonly property string releaseYear: {
        const value = album.year
                      || album.releaseDate
                      || album.release_date
                      || album.date
                      || "";

        const match = String(value).match(/\b\d{4}\b/);

        return match ? match[0] : "";
    }

    property string subtitle: {
        const parts = [];

        if (card.artistName.length > 0)
            parts.push(card.artistName);

        if (card.releaseYear.length > 0)
            parts.push(card.releaseYear);

        if (parts.length > 0)
            return parts.join(" · ");

        return album.subtitle
                || album.type
                || "Album";
    }

    property url artworkSource: album.artwork
                                 || album.thumbnail
                                 || backend.artwork(album)
                                 || ""

    property string placeholderSymbol: "♫"

    // Appearance
    property bool selected: false
    property bool showPlayButton: true
    property bool showMenuButton: false

    readonly property bool hovered: mediaCard.hovered

    // Events
    signal activated()
    signal playRequested()
    signal menuRequested()

    implicitWidth: Metrics.mediaCardCategoryWidth
    implicitHeight: implicitWidth + 76

    MediaCard {
        id: mediaCard

        anchors.fill: parent

        entry: card.album

        title: card.title
        subtitle: card.subtitle

        artworkSource: card.artworkSource
        placeholderSymbol: card.placeholderSymbol

        circularArtwork: false

        selected: card.selected
        showPlayButton: card.showPlayButton
        showMenuButton: card.showMenuButton

        onActivated: card.activated()
        onPlayRequested: card.playRequested()
        onMenuRequested: card.menuRequested()
    }

    Accessible.role: Accessible.Button
    Accessible.name: card.title
    Accessible.description: card.subtitle
    Accessible.onPressAction: card.activated()
}
