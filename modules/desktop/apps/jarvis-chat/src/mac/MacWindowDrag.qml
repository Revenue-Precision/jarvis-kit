import QtQuick

// The title-bar band of the Mac window. The content runs under the title bar
// (theme_mac.mm), so macOS never sees a press there and can't move the window
// by itself: this does it, as every Mac app's title bar does. Put it behind
// the toolbar's items: a press a button takes stays the button's; a drag on
// the empty band moves the window, and a double-click zooms it.
Item {
    id: root

    DragHandler {
        target: null
        onActiveChanged: if (active && root.Window.window) root.Window.window.startSystemMove()
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: {
            const w = root.Window.window
            if (!w)
                return
            if (w.visibility === Window.Maximized)
                w.showNormal()
            else
                w.showMaximized()
        }
    }
}
