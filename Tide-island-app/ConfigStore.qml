pragma Singleton
import QtQuick

QtObject {
    readonly property string path: backend.userConfigPath
    readonly property string errorString: backend.errorString
    property var map: backend.userConfig
    property int revision: 0
    signal configChanged(string key, var value)
    signal saved(bool success)

    function value(key, fallback) {
        revision;
        const currentValue = map[key];
        return currentValue === undefined || currentValue === null ? fallback : currentValue;
    }

    function setValue(key, value) {
        map[key] = value;
        revision += 1;
        configChanged(key, value);
    }

    function remove(key) {
        map[key] = undefined;
        revision += 1;
        configChanged(key, undefined);
    }

    function save() {
        const ok = backend.save(map);
        saved(ok);
        return ok;
    }
}
