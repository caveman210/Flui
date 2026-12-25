import QtQuick
import QtQuick.Layouts
import "."

ColumnLayout {
    id: root
    spacing: 12
    implicitHeight: prefsPanel.implicitHeight + authPanel.implicitHeight + spacing

    PreferencesPanel {
        id: prefsPanel
        Layout.fillWidth: true
    }

    AuthPanel {
        id: authPanel
        Layout.fillWidth: true
    }
}
