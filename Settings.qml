import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "filter.js" as F

// Settings → Plugins → Active-Toggler options.
Rectangle {
    id: root
    radius: 12
    color: Qt.alpha(sd.theme.surface, 0.92)
    border.width: 1
    border.color: Qt.alpha(sd.theme.muted, 0.4)

    readonly property bool includeShells: sd.values.includeShells !== false
    readonly property bool liveFollow: sd.values.liveFollow !== false
    readonly property color subInk: F.soft(sd.theme, 0.25)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            CheckBox {
                objectName: "includeShellsCheck"
                text: "Include plain shell terminals"
                checked: root.includeShells
                font.family: sd.theme.fontFamily
                onToggled: sd.setValue("includeShells", checked)
            }

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 28
                text: "Hide plain Terminal (shell) cards while a command is actively running, alongside AI agent harnesses."
                color: root.subInk
                font.family: sd.theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            CheckBox {
                objectName: "liveFollowCheck"
                text: "Auto-update while toggled ON"
                checked: root.liveFollow
                font.family: sd.theme.fontFamily
                onToggled: sd.setValue("liveFollow", checked)
            }

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: 28
                text: "Automatically hide harnesses when they start working and pop them up as soon as they await input."
                color: root.subInk
                font.family: sd.theme.fontFamily
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        Item { Layout.fillHeight: true }
    }
}
