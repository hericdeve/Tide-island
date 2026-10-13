## Context
The user launched Tide-island and observed several warnings and errors in the Quickshell logs. The application failed to resolve `TaskDetailDrawer` and `StatsView`, causing the `todoist` widget to break. Additionally, `WifiController` and `BluetoothPairingAgent` singleton factories returned null, leading to undefined property bindings in `ControlCenterLayer`. Finally, `swaync-client` caused missing-binary warnings on systems without it.

## Approach
1. **Fix QML Type Resolution for Todoist Widget:**
   - Create `qml/widgets/todoist/qmldir`.
   - Export all QML files (`Full`, `Minimum`, `Circle`, `StatsView`, `TaskDetailDrawer`, `TaskRow`).
   - This ensures reliable sibling resolution when `Full.qml` is dynamically loaded by `WidgetRegistry.qml`.
2. **Fix Null Singleton Factories:**
   - In `backend/WifiController.h`, remove the `QML_UNCREATABLE("Singleton")` macro.
   - In `backend/BluetoothPairingAgent.h`, remove the `QML_UNCREATABLE("Singleton")` macro.
   - Qt 6 requires `QML_SINGLETON` classes to either provide a factory or be creatable; using `QML_UNCREATABLE` suppresses the Qt-generated factory and causes the QML engine to receive a null pointer, breaking `ControlCenterLayer`'s property bindings.
3. **Suppress Missing Binary Warnings for `swaync-client`:**
   - In `qml/controlcenter/ControlCenterLayer.qml`, update the `Process` definitions that invoke `swaync-client`.
   - Change the commands to run via a shell check: `["sh", "-c", "command -v swaync-client >/dev/null && swaync-client <args>"]`.
   - This prevents Quickshell from emitting "binary could not be found" warnings on systems where swaync is not installed.
4. **Desktop Entry Warnings:**
   - The warning about invalid lines in `[Desktop Entry]` originates from Quickshell parsing third-party system files containing carriage returns (CRLF). This is an environmental issue and requires no changes to Tide-island.

## Critical files & anchors
- `qml/widgets/todoist/qmldir` (New file): Add module exports for the 6 QML files.
- `backend/WifiController.h` (`QML_UNCREATABLE`): Remove macro to restore factory.
- `backend/BluetoothPairingAgent.h` (`QML_UNCREATABLE`): Remove macro to restore factory.
- `qml/controlcenter/ControlCenterLayer.qml` (`swaync-client` Process calls): Update command arrays.

## Verification
- Rebuild the backend and run `tide-island` locally using `env QML_IMPORT_PATH=$PWD/build QML2_IMPORT_PATH=$PWD/build LD_LIBRARY_PATH=$PWD/build timeout 4s quickshell -p shell.qml 2>&1`.
- Verify the logs no longer contain `TaskDetailDrawer is not a type`, `StatsView is not a type`, `callback function returns a null pointer`, `Unable to assign [undefined]`, or `Process failed to start`.