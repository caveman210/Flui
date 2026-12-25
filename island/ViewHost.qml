import QtQuick

import "../views/bar"
import "../views/pill"
import "../views/notch"
import "../views/panels"
import "../views/shared"
import "../components/sections"
import "../services/notification"
import "../services"
import "../core"

Item {
    id: root
    readonly property var currentItem: viewLoader.item
    implicitWidth: viewLoader.item ? (viewLoader.item.item ? viewLoader.item.item.implicitWidth : viewLoader.item.implicitWidth) : 0
    implicitHeight: viewLoader.item ? (viewLoader.item.item ? viewLoader.item.item.implicitHeight : viewLoader.item.implicitHeight) : 0

    Loader {
        id: viewLoader
        anchors.centerIn: parent
        width: item ? item.implicitWidth : 0
        height: item ? item.implicitHeight : 0

        sourceComponent: {
            if (IslandState.mode === IslandState.defaultMode) {
                if (!IslandState.layoutIsBar && NotificationService.activeCall)
                    return callCardView

                if (IslandState.layoutIsBar)
                    return null

                if (StatusManager.visible)
                    return overlayView

                return IslandState.layout === IslandState.layoutNotch
                    ? notchView
                    : defaultView
            }

            switch (IslandState.mode) {
            case IslandState.expandedMode:
                return IslandState.layoutIsBar
                    ? barExpandedView
                    : expandedView

            case IslandState.powerMenuMode:
                return powerMenuView

            case IslandState.controlCenterMode:
                return controlCenterView

            case IslandState.themeSelectorMode:
                return themeSelectorView

            case IslandState.wallpaperSelectorMode:
                return wallpaperSelectorView

            case IslandState.mediaControlsMode:
                return mediaView

            case IslandState.privacyMenuMode:
                return privacyMenuView

            case IslandState.wifiMenuMode:
                return wifiMenuView

            case IslandState.bluetoothMenuMode:
                return bluetoothMenuView

            case IslandState.settingsMode:
                return settingsView

            case IslandState.systemMenuMode:
                return systemMenuView

            case IslandState.notificationsMode:
                return notificationsView

            case IslandState.calendarMode:
                return calendarView

            case IslandState.nightLightMode:
                return nightLightView

            case IslandState.trayMode:
                return trayView

            case IslandState.pluginsMenuMode:
                return pluginsMenuView

            case IslandState.pluginViewMode:
                return pluginDynamicView
            }

            return null
        }
    }

    Component {
        id: defaultView
        DefaultView { }
    }

    Component {
        id: notchView
        NotchView { }
    }

    Component {
        id: overlayView
        OverlayView { }
    }

    Component {
        id: expandedView
        ExpandedView { }
    }

    Component {
        id: barExpandedView
        BarExpandedView { }
    }

    Component {
        id: powerMenuView
        PowerMenuView { }
    }

    Component {
        id: controlCenterView
        ControlCenterView { }
    }

    Component {
        id: themeSelectorView
        ThemeSelectorView { }
    }

    Component {
        id: wallpaperSelectorView
        WallpaperSelectorView { }
    }

    Component {
        id: mediaView
        MediaView { }
    }

    Component {
        id: privacyMenuView
        PrivacyMenuView { }
    }

    Component {
        id: wifiMenuView
        WifiMenuView { }
    }

    Component {
        id: bluetoothMenuView
        BluetoothMenuView { }
    }

    Component {
        id: settingsView
        SettingsView { }
    }

    Component {
        id: nightLightView
        NightLightView { }
    }

    Component {
        id: trayView
        TrayView { }
    }

    Component {
        id: systemMenuView
        SystemMenuView { }
    }

    Component {
        id: notificationsView
        NotificationsView { }
    }

    Component {
        id: calendarView
        CalendarView { }
    }

    Component {
        id: pluginsMenuView
        PluginsMenuView { }
    }

    Component {
        id: pluginDynamicView
        Loader {
            source: IslandState.activePluginViewSource
            focus: true
            width: item ? item.implicitWidth : 0
            height: item ? item.implicitHeight : 0
            onLoaded: {
                if (!item) return
                if (item.islandController !== undefined) item.islandController = IslandController
                if (item.islandState !== undefined) item.islandState = IslandState
                if (item.pluginService !== undefined) item.pluginService = PluginService
            }
        }
    }

    Component {
        id: callCardView
        CallCard { }
    }
}
