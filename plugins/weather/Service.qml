import QtQuick
import "../../services"
import "."

Item {
    id: root

    readonly property bool isAvailable: WeatherService.loaded && WeatherService.errorMessage === "" && !WeatherService.isStale

    function syncHealth() {
        PluginService.setPluginHealthy("weather", isAvailable)
    }

    onIsAvailableChanged: syncHealth()

    // When spawned by PluginService (plugin enabled in store):
    Component.onCompleted: {
        syncHealth()
        WeatherService.refresh()
    }

    Timer {
        id: pollTimer
        interval: WeatherService.pollIntervalMins * 60 * 1000
        running: true
        repeat: true
        onTriggered: WeatherService.refresh()
    }

    // When unmounted by PluginService (plugin disabled in store):
    // Qt automatically stops and destroys pollTimer with root
}
