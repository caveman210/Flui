import QtQuick
import QtQuick.Layouts

import "../../components/sections"
import "../../services"
import "../../styles"

Item {
    id: root
    implicitWidth: 520
    implicitHeight: MediaService.activePlayerCount > 1 ? 174 : 145

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 22
        spacing: 0

        // Source switcher (only shown when 2+ active MPRIS players exist)
        RowLayout {
            visible: MediaService.activePlayerCount > 1
            Layout.fillWidth: true
            Layout.bottomMargin: 6
            spacing: 6

            Item { Layout.fillWidth: true }

            Rectangle {
                implicitWidth: switcherRow.implicitWidth + 10
                implicitHeight: 22
                radius: 11
                color: Theme.surface

                RowLayout {
                    id: switcherRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "‹"
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        font.bold: true
                        leftPadding: 4
                        rightPadding: 2

                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: MediaService.previousPlayer()
                        }
                    }

                    Text {
                        text: (MediaService.playerIdentity || "Player")
                              + " · "
                              + (MediaService.activePlayerIndex + 1)
                              + "/"
                              + MediaService.activePlayerCount
                        color: Theme.textSecondary
                        font.pixelSize: 11
                    }

                    Text {
                        text: "›"
                        color: Theme.textPrimary
                        font.pixelSize: 14
                        font.bold: true
                        leftPadding: 2
                        rightPadding: 4

                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: MediaService.nextPlayer()
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 20

            MediaHeader {
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                Layout.topMargin: 10
                spacing: 14

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: Theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "󰒮"
                        color: Theme.textPrimary
                        font.family: Theme.iconFont
                        font.pixelSize: 18
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: MediaService.previousTrack()
                    }
                }

                Rectangle {
                    width: 42
                    height: 42
                    radius: 21
                    color: Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: MediaService.isPlaying
                              ? "󰏤"
                              : "󰐊"
                        color: Theme.background
                        font.family: Theme.iconFont
                        font.pixelSize: 20
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton

                        onTapped: {
                            MediaService.togglePlayback()
                        }
                    }
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color:  Theme.surface

                    Text {
                        anchors.centerIn: parent
                        text: "󰒭"
                        color: Theme.textPrimary
                        font.family: Theme.iconFont
                        font.pixelSize: 18
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: MediaService.nextTrack()
                    }
                }
            }
        }

        WaveformProgress {
            Layout.fillWidth: true
        }
    }
}
