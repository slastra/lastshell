import QtQuick

// The storm map's thumbnail in the Storms popout: the rendered radar frame,
// in a frame like the radar view's pane. Nothing while there is no image.
Rectangle {
    visible: thumb.status === Image.Ready
    width: parent ? parent.width : 0
    height: visible ? width * thumb.sourceSize.height / Math.max(1, thumb.sourceSize.width) : 0
    radius: Theme.innerRadius
    color: Theme.base
    border.color: Theme.border
    border.width: Theme.hairline
    clip: true
    Image {
        id: thumb
        anchors.fill: parent
        anchors.margins: Theme.hairline
        // not while quiet: the chip is away, and the paths in an old
        // payload may no longer exist
        source: Radar.active ? Radar.url(Radar.images.map ?? "") : ""
        cache: false
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
    }
}
