
cmake_minimum_required(VERSION 3.21)
project(VeluneDesktop VERSION 0.3.0 LANGUAGES CXX)

if(WIN32)
    enable_language(RC)
endif()

# A release workflow passes the release tag without its leading "v".
# Local and ordinary CI builds intentionally remain unversioned ("dev").
set(VELUNE_RELEASE_VERSION "" CACHE STRING "Version baked into a release package")
if(VELUNE_RELEASE_VERSION AND NOT VELUNE_RELEASE_VERSION MATCHES "^[0-9]+\\.[0-9]+\\.[0-9]+$")
    message(FATAL_ERROR "VELUNE_RELEASE_VERSION must be a semantic version without a leading v")
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 WebEngineQuick)
find_package(OpenSSL REQUIRED)
find_package(Qt6Keychain REQUIRED)

qt_standard_project_setup()
add_subdirectory(native)

add_library(velune_core
    src/core/Library.cpp
    src/playback/IPlaybackEngine.h
    src/playback/ProcessPlaybackEngine.cpp
    src/playback/PlaybackEngineFactory.cpp
    src/playback/PlaybackTrace.cpp
    src/playback/CrossfadePlaybackEngine.cpp
    src/services/ConnectMesh.cpp
    src/services/ConnectClient.cpp
    src/services/ConnectHost.cpp
    src/services/ConnectMediaCache.cpp
    src/services/ConnectMediaProvider.cpp
    src/services/Discovery.cpp
    src/services/EmbeddedSession.cpp
    src/services/LibraryCatalog.cpp
    src/services/SearchEngine.cpp
    src/services/MusicService.cpp
    src/services/MusicServiceConnect.cpp
    src/services/AudioResolver.cpp
    src/services/NativeAudioResolver.cpp
    src/services/AudioStream.cpp
    src/services/DownloadService.cpp
    src/services/Mp3Tags.cpp
    src/services/CacheStorage.cpp
    src/services/BackupService.cpp
    src/shade/ShadeText.cpp
    src/shade/ShadeLibrary.cpp
    src/shade/ShadeSearch.cpp
    src/LibrarySort.cpp
)

target_include_directories(velune_core PUBLIC src)
target_compile_definitions(velune_core PRIVATE VELUNE_KEYCHAIN)
target_link_libraries(velune_core
    PUBLIC Qt6::Gui Qt6::Network OpenSSL::Crypto
    PRIVATE qt6keychain
)

qt_add_executable(velune
    src/main.cpp
    src/DesktopController.cpp
    src/DesktopUpdater.cpp
    src/DesktopUpdater.h
)

target_link_libraries(velune PRIVATE
    velune_core
    Qt6::Quick
    Qt6::QuickControls2
)

target_compile_definitions(velune PRIVATE
    VELUNE_VERSION="${VELUNE_RELEASE_VERSION}"
    VELUNE_HAS_RELEASE_VERSION=$<BOOL:${VELUNE_RELEASE_VERSION}>
)

if(WIN32)
    target_sources(velune PRIVATE
        src/velune.rc
        src/platform/WindowsMediaIntegration.h
        src/platform/WindowsMediaIntegration.cpp
    )

    target_link_libraries(velune PRIVATE
        ole32
        shell32
        runtimeobject
    )

    target_compile_definitions(velune PRIVATE
        WINVER=0x0A00
        _WIN32_WINNT=0x0A00
    )
endif()

# Separate process: the GUI starts this after it exits.
# It is a Qt Core application on every platform. On Windows it shows a small native
# Win32 progress window (src/UpdaterWindowWin.h) while applying the update, so it does not
# depend on Qt Widgets/Gui DLLs or a Qt platform plugin from the directory it is replacing.
add_executable(velune-updater-helper
    src/UpdaterHelper.cpp
)
target_link_libraries(velune-updater-helper PRIVATE Qt6::Core)

if(WIN32)
    target_link_libraries(velune-updater-helper PRIVATE comctl32 user32 gdi32)
    target_compile_definitions(velune-updater-helper PRIVATE
        WINVER=0x0A00
        _WIN32_WINNT=0x0A00
    )
endif()

set_source_files_properties(
    qml/theme/Theme.qml
    qml/theme/Metrics.qml
    qml/theme/Motion.qml
    PROPERTIES
        QT_QML_SINGLETON_TYPE TRUE
)
set_source_files_properties(
    qml/components/media/TrackRow.qml
    PROPERTIES QT_QML_SOURCE_TYPENAME MediaTrackRow
)

qt_add_qml_module(velune
    URI Velune
    VERSION 1.0
    RESOURCE_PREFIX /
    QML_FILES
        qml/components/buttons/ToggleButton.qml
        qml/components/navigation/NavigationItem.qml
        qml/components/navigation/SidebarSection.qml

        qml/components/media/MediaCard.qml
        qml/components/media/ArtistCard.qml
        qml/components/media/AlbumCard.qml
        qml/components/media/TrackRow.qml
        qml/components/panels/Surface.qml
        qml/components/panels/ContextMenu.qml
        qml/components/panels/PopupPanel.qml
        qml/components/feedback/Toast.qml
        qml/components/feedback/LoadingSkeleton.qml
        qml/components/feedback/EmptyState.qml
        qml/shell/AppTitleBar.qml
        qml/shell/AppSidebar.qml
        qml/shell/MainContent.qml
        qml/shell/PlayerBar.qml
        qml/shell/QueuePanel.qml
        qml/shell/OverlayHost.qml
        qml/shell/AppDialogs.qml
        qml/shell/TrackContextMenu.qml
        qml/shell/WindowResizeGrips.qml
        qml/pages/HomePage.qml
    qml/pages/LibraryOverviewPage.qml
    qml/pages/LibraryShadePage.qml
        qml/pages/SearchPage.qml
        qml/pages/LibraryBrowsePage.qml
        qml/pages/ExplorePage.qml
        qml/pages/DevicesPage.qml
        qml/pages/DownloadsPage.qml
        qml/pages/CollectionPage.qml
        qml/pages/ArtistPage.qml
        qml/theme/Theme.qml
        qml/theme/Metrics.qml
        qml/theme/Motion.qml

        qml/LibraryPage.qml
        qml/GraphicIcon.qml
        qml/IconButton.qml
        qml/Main.qml
        qml/ActionButton.qml
        qml/TrackRow.qml
        qml/Artwork.qml
        qml/SettingsPage.qml
        qml/SettingsGroup.qml
        qml/SettingsToggle.qml
        qml/SettingsChoice.qml
)

# Standalone visual/runtime gallery for reusable QML components.
# Built and launched explicitly; does not replace the production entry point.

qt_add_executable(velune-component-gallery
    tests/qml/main.cpp
)

target_link_libraries(velune-component-gallery PRIVATE
    Qt6::Quick
    Qt6::QuickControls2
)

qt_add_qml_module(velune-component-gallery
    URI Velune
    VERSION 1.0
    RESOURCE_PREFIX /component-gallery
    OUTPUT_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}/component-gallery/Velune"
    QML_FILES
        qml/theme/Theme.qml
        qml/theme/Metrics.qml
        qml/theme/Motion.qml

        qml/components/media/TrackRow.qml
        qml/components/panels/Surface.qml
        qml/components/panels/ContextMenu.qml
        qml/components/panels/PopupPanel.qml
        qml/components/feedback/Toast.qml
        qml/components/feedback/LoadingSkeleton.qml
        qml/components/feedback/EmptyState.qml

        tests/qml/ComponentGallery.qml
)

qt_add_executable(velune-login src/login/main.cpp)
target_link_libraries(velune-login PRIVATE
    Qt6::Quick
    Qt6::QuickControls2
    Qt6::WebEngineQuick
)

qt_add_qml_module(velune-login
    URI VeluneLogin
    VERSION 1.0
    RESOURCE_PREFIX /
    QML_FILES qml/Login.qml
)

qt_add_resources(velune assets
    PREFIX /
    FILES
        assets/velune.svg
        assets/fonts/BricolageGrotesque.ttf
        assets/fonts/JetBrainsMono.ttf
        assets/icons/heart.svg
        assets/icons/pin.svg
        assets/icons/playlist.svg
        assets/icons/plus.svg
        assets/icons/import.svg
        assets/icons/refresh.svg
        assets/icons/back.svg
        assets/icons/library.svg
        assets/icons/home.svg
        assets/icons/search.svg
        assets/icons/explore.svg
        assets/icons/download.svg
        assets/icons/devices.svg
        assets/icons/settings.svg
        assets/icons/more.svg
)

# GUI applications must not open a console window.
if(WIN32)
    set_target_properties(
        velune
        velune-login
        velune-updater-helper
        PROPERTIES WIN32_EXECUTABLE ON
    )
else()
    set_target_properties(velune velune-login PROPERTIES WIN32_EXECUTABLE ON)
endif()

install(TARGETS
    velune
    velune-login
    velune-updater-helper
    RUNTIME DESTINATION bin
)

option(VELUNE_DOWNLOAD_TESTS "Build downloads and Android MP3 compatibility tests" OFF)

if(VELUNE_DOWNLOAD_TESTS)
    find_package(Qt6 REQUIRED COMPONENTS Test)
    enable_testing()

    qt_add_executable(velune-connect-tests tests/ConnectHandoverTests.cpp)
    target_link_libraries(velune-connect-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME connect-handover COMMAND velune-connect-tests)

    qt_add_executable(velune-download-tests tests/DownloadFeatureTests.cpp)
    target_link_libraries(velune-download-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME downloads COMMAND velune-download-tests)

    qt_add_executable(velune-resume-tests tests/PlaybackResumeTests.cpp)
    target_link_libraries(velune-resume-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME playback-resume COMMAND velune-resume-tests)

    qt_add_executable(velune-storage-tests tests/StorageFeatureTests.cpp)
    target_link_libraries(velune-storage-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME storage COMMAND velune-storage-tests)

    qt_add_executable(velune-shade-tests tests/ShadeSearchLibraryTests.cpp)
    target_link_libraries(velune-shade-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME shade-search-library COMMAND velune-shade-tests)

    qt_add_executable(velune-crossfade-tests tests/CrossfadeTests.cpp)
    target_link_libraries(velune-crossfade-tests PRIVATE velune_core Qt6::Test)
    add_test(NAME crossfade COMMAND velune-crossfade-tests)

    qt_add_executable(velune-settings-ui-tests tests/SettingsUiTests.cpp)
    target_link_libraries(velune-settings-ui-tests PRIVATE
        Qt6::Quick
        Qt6::QuickControls2
        Qt6::Test
    )
    target_compile_definitions(velune-settings-ui-tests PRIVATE
        VELUNE_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}"
    )
    add_test(NAME settings-ui COMMAND velune-settings-ui-tests)
    set_tests_properties(settings-ui PROPERTIES
        ENVIRONMENT "QT_QPA_PLATFORM=offscreen;QT_QUICK_CONTROLS_STYLE=Basic"
    )
endif()

