#pragma once

#include <QtGlobal>

#ifdef Q_OS_WIN

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QVariantMap>
#include <QWinEventNotifier>

#include <windows.h>
#include <shobjidl.h>

#include <winrt/Windows.Media.h>
#include <winrt/Windows.Foundation.h>

class QQuickWindow;

namespace velune {

class DesktopController;

class WindowsMediaIntegration final : public QObject,
                                      public QAbstractNativeEventFilter {
public:
    enum TaskbarButtonId {
        PreviousButton = 1,
        PlayPauseButton = 2,
        NextButton = 3
    };

    WindowsMediaIntegration(QQuickWindow *window,
                            DesktopController *controller);
    ~WindowsMediaIntegration() override;

    WindowsMediaIntegration(const WindowsMediaIntegration &) = delete;
    WindowsMediaIntegration &operator=(const WindowsMediaIntegration &) = delete;

    bool nativeEventFilter(const QByteArray &eventType,
                           void *message,
                           qintptr *result) override;

private:
    void initializeSystemMediaControls(HWND hwnd);
    void initializeTaskbarButtons(HWND hwnd);

    void updateFromController();
    void updateSystemMediaControls(const QVariantMap &state);
    void updateTaskbarButtons(bool playing);

    void dispatchAction(const QString &action);

    HICON createButtonIcon(TaskbarButtonId button, bool playing) const;
    void destroyIcons();

    QQuickWindow *m_window = nullptr;
    DesktopController *m_controller = nullptr;

    winrt::Windows::Media::SystemMediaTransportControls m_smtc{nullptr};
    winrt::event_token m_buttonPressedToken{};
    bool m_hasButtonPressedToken = false;

    ITaskbarList3 *m_taskbar = nullptr;
    HWND m_hwnd = nullptr;
    bool m_taskbarButtonsAdded = false;

    HICON m_previousIcon = nullptr;
    HICON m_playPauseIcon = nullptr;
    HICON m_nextIcon = nullptr;

    QString m_lastTitle;
    QString m_lastArtist;
    QString m_lastArtwork;
    bool m_lastPlaying = false;
};

} // namespace velune

#endif // Q_OS_WIN
