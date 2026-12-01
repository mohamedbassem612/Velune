import QtQuick

Image {
    property string name: "playlist"
    source: "qrc:/assets/icons/" + name + ".svg"
    sourceSize.width: width * 2
    sourceSize.height: height * 2
    fillMode: Image.PreserveAspectFit
    width: 22
    height: 22
}
