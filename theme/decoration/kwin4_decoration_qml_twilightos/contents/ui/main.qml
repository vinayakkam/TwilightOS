import QtQuick
import org.kde.kwin.decoration
import org.kde.kirigami as Kirigami

// TwilightOS window frame with lamp buttons. Colours come from the colour scheme.
Decoration {
    id: root
    alpha: true

    readonly property bool maximized: decoration.client.maximized
    readonly property int bar: 30
    // The decoration options read the title bar colours once and keep them after the colour scheme
    // changes; Kirigami's follow it.
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.Header
    readonly property color base: Kirigami.Theme.backgroundColor
    readonly property color ink: decoration.client.active ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
    readonly property bool pale: base.hslLightness > 0.5
    readonly property color off: pale ? Qt.darker(base, 1.18) : Qt.lighter(base, 1.9)
    readonly property color edge: pale ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.13)

    DecorationOptions {
        id: options
        deco: decoration
    }

    Component.onCompleted: {
        borders.setBorders(1);
        borders.setTitle(bar);
        maximizedBorders.setAllBorders(0);
        maximizedBorders.setTitle(bar);
        extendedBorders.setAllBorders(6);       // easier to grab than one pixel
        padding.left = padding.right = 44;
        padding.top = 32;
        padding.bottom = 56;
    }

    BorderImage {
        anchors.fill: parent
        visible: !root.maximized
        source: "shadow.png"
        border { left: 80; right: 80; top: 80; bottom: 80 }
        opacity: decoration.client.active ? 1 : 0.6
    }

    Rectangle {     // the frame, one pixel around the window
        id: frame
        anchors {
            fill: parent
            leftMargin: root.maximized ? 0 : root.padding.left
            rightMargin: root.maximized ? 0 : root.padding.right
            topMargin: root.maximized ? 0 : root.padding.top
            bottomMargin: root.maximized ? 0 : root.padding.bottom
        }
        color: root.base
        antialiasing: true
        topLeftRadius: root.maximized ? 0 : 10
        topRightRadius: topLeftRadius
        border.width: root.maximized ? 0 : 1
        border.color: root.edge

        Item {
            id: titleBar
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.bar

            ButtonGroup {
                id: leftButtons
                anchors { left: parent.left; leftMargin: 8; top: parent.top; topMargin: 1 }
                explicitSpacer: 12
                buttons: options.titleButtonsLeft
                closeButton: closeLamp
                minimizeButton: minimizeLamp
                maximizeButton: maximizeLamp
                menuButton: menuButton
            }
            ButtonGroup {
                id: rightButtons
                anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 1 }
                explicitSpacer: 12
                buttons: options.titleButtonsRight
                closeButton: closeLamp
                minimizeButton: minimizeLamp
                maximizeButton: maximizeLamp
                menuButton: menuButton
            }
            Text {
                readonly property int side: Math.max(leftButtons.width, rightButtons.width) + 20
                anchors { fill: parent; leftMargin: side; rightMargin: side }
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                text: decoration.client.caption
                color: root.ink
                font: options.titleFont
            }
            Component.onCompleted: decoration.installTitleItem(titleBar)
        }
    }

    Component { id: closeLamp;    Lamp { buttonType: DecorationOptions.DecorationButtonClose; light: "#ee5f55"; off: root.off } }
    Component { id: minimizeLamp; Lamp { buttonType: DecorationOptions.DecorationButtonMinimize; light: "#f3b651"; off: root.off } }
    Component { id: maximizeLamp; Lamp { buttonType: DecorationOptions.DecorationButtonMaximizeRestore; light: "#5dbb7a"; off: root.off } }
    Component { id: menuButton;   MenuButton { width: 24; height: 28 } }
}
