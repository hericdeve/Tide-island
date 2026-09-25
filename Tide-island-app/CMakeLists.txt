cmake_minimum_required(VERSION 3.16)
project(tide-island-config-app LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)
set(CMAKE_AUTOUIC ON)

include(GNUInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS
    Gui
    Qml
    Quick
    QuickControls2
    QuickDialogs2
    Test
)

qt_add_executable(tide-island-config-app
    main.cpp
    backend.hpp
    backend.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/../backend/CredentialStorage.h
    ${CMAKE_CURRENT_SOURCE_DIR}/../backend/CredentialStorage.cpp
    resources.qrc
)

target_include_directories(tide-island-config-app PRIVATE
    ${CMAKE_CURRENT_SOURCE_DIR}/../backend
)

target_link_libraries(tide-island-config-app PRIVATE
    Qt6::Gui
    Qt6::Qml
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::QuickDialogs2
    PkgConfig::LIBSECRET
    OpenSSL::Crypto
)

if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tests/shortcut_config_tests.cpp")
    add_executable(tide_island_shortcut_config_tests
        tests/shortcut_config_tests.cpp
        backend.hpp
        backend.cpp
        ${CMAKE_CURRENT_SOURCE_DIR}/../backend/CredentialStorage.h
        ${CMAKE_CURRENT_SOURCE_DIR}/../backend/CredentialStorage.cpp
    )

    target_include_directories(tide_island_shortcut_config_tests PRIVATE
        ${CMAKE_CURRENT_SOURCE_DIR}
        ${CMAKE_CURRENT_SOURCE_DIR}/../backend
    )

    target_link_libraries(tide_island_shortcut_config_tests PRIVATE
        Qt6::Gui
        Qt6::Test
        PkgConfig::LIBSECRET
        OpenSSL::Crypto
    )

    add_test(NAME tide_island_shortcut_config COMMAND tide_island_shortcut_config_tests)
endif()

set_source_files_properties(Theme.qml ConfigStore.qml PROPERTIES
    QT_QML_SINGLETON_TYPE TRUE
)

qt_add_qml_module(tide-island-config-app
    URI TideIsland
    VERSION 1.0
    RESOURCE_PREFIX /qt/qml

    QML_FILES
        Main.qml
        Theme.qml
        ConfigStore.qml
        PagePanel.qml
        ConfigTextField.qml
        HiddenPathDialog.qml
        General.qml
        Wallpaper.qml
        WallpaperSettings.qml
        TlpSettings.qml
        WeatherSettings.qml
        FontSettings.qml
        Interaction.qml
        GesturesSettings.qml
        AnimationsSettings.qml
        Shortcut.qml
        ApplicationLauncherSettings.qml
        NotchSettings.qml
        WidgetsSettings.qml
        Document.qml
        SettingsSliderRow.qml
        SettingsSpinBoxRow.qml
)

install(TARGETS tide-island-config-app
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

install(DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}/TideIsland
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/qt6/qml
    PATTERN "*.qrc" EXCLUDE
)

install(FILES tide-island-config.desktop
    DESTINATION ${CMAKE_INSTALL_DATADIR}/applications
)

add_test(NAME tide_island_config_qml
    COMMAND tide-island-config-app --validate-qml
)
set_tests_properties(tide_island_config_qml PROPERTIES
    ENVIRONMENT "QT_QPA_PLATFORM=offscreen"
)
