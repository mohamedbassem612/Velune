#include "WindowsMediaIntegration.h"

#ifdef Q_OS_WIN

#include "DesktopController.h"

#include <QCoreApplication>
#include <QImage>
#include <QMetaObject>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QUrl>

#include <roapi.h>
#include <systemmediatransportcontrolsinterop.h>

#include <winrt/Windows.Storage.Streams.h>

#include <algorithm>
#include <cstring>

using namespace winrt;
using namespace winrt::Windows::Foundation;
using namespace winrt::Windows::Media;
using namespace winrt::Windows::Storage::Streams;

namespace velune {
namespace {

constexpr int IconSize = 24;

QString stringValue(const QVariantMap &map,
                    const QString &key,
                    const QString &fallback = {})
{
    const QString value = map.value(key).toString().trimmed();
    return value.isEmpty() ? fallback : value;
}

QUrl artworkUrl(const QString &value)
{
    if (value.trimmed().isEmpty())
        return {};

    QUrl url(value);

    if (url.scheme().isEmpty())
        url = QUrl::fromLocalFile(value);

    if (!url.isValid() || url.isEmpty())
        return {};

    return url;
}

HICON createNativeIcon(const QImage &source)
{
    if (source.isNull())
        return nullptr;

    QImage image = source.convertToFormat(QImage::Format_ARGB32);

    BITMAPINFO bitmapInfo{};
    bitmapInfo.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bitmapInfo.bmiHeader.biWidth = image.width();
    bitmapInfo.bmiHeader.biHeight = -image.height();
    bitmapInfo.bmiHeader.biPlanes = 1;
    bitmapInfo.bmiHeader.biBitCount = 32;
    bitmapInfo.bmiHeader.biCompression = BI_RGB;

    void *pixels = nullptr;

    HBITMAP colorBitmap = CreateDIBSection(
        nullptr,
        &bitmapInfo,
        DIB_RGB_COLORS,
        &pixels,
        nullptr,
        0);

    if (!colorBitmap || !pixels) {
        if (colorBitmap)
            DeleteObject(colorBitmap);
        return nullptr;
    }

    std::memcpy(
        pixels,
        image.constBits(),
        static_cast<size_t>(image.sizeInBytes()));

    HBITMAP maskBitmap = CreateBitmap(
        image.width(),
        image.height(),
        1,
        1,
        nullptr);

    if (!maskBitmap) {
        DeleteObject(colorBitmap);
        return nullptr;
    }

    ICONINFO iconInfo{};
    iconInfo.fIcon = TRUE;
    iconInfo.hbmColor = colorBitmap;
    iconInfo.hbmMask = maskBitmap;

    HICON icon = CreateIconIndirect(&iconInfo);

    DeleteObject(colorBitmap);
    DeleteObject(maskBitmap);

    return icon;
}

QImage drawButtonIcon(WindowsMediaIntegration::TaskbarButtonId button,
                      bool playing)
{
    QImage image(IconSize, IconSize, QImage::Format_ARGB32);
    image.fill(Qt::transparent);

    QPainter painter(&image);
    painter.setRenderHint(QPainter::Antialiasing, true);
    painter.setPen(Qt::NoPen);
    painter.setBrush(Qt::white);

    QPainterPath path;

    switch (button) {
    case WindowsMediaIntegration::PreviousButton:
        // Previous: vertical bar followed by a left-facing triangle.
        path.moveTo(17, 5);
        path.lineTo(7, 12);
        path.lineTo(17, 19);
        path.closeSubpath();
        painter.drawPath(path);
        painter.drawRect(QRectF(4, 5, 2, 14));
        break;

    case WindowsMediaIntegration::PlayPauseButton:
        if (playing) {
            painter.drawRoundedRect(QRectF(6, 5, 4, 14), 1, 1);
            painter.drawRoundedRect(QRectF(14, 5, 4, 14), 1, 1);
        } else {
            path.moveTo(7, 4);
            path.lineTo(19, 12);
            path.lineTo(7, 20);
            path.closeSubpath();
            painter.drawPath(path);
        }
        break;

    case WindowsMediaIntegration::NextButton:
        // Next: right-facing triangle followed by a vertical bar.
        path.moveTo(7, 5);
        path.lineTo(17, 12);
        path.lineTo(7, 19);
        path.closeSubpath();
        painter.drawPath(path);
        painter.drawRect(QRectF(18, 5, 2, 14));
        break;
    }

    painter.end();
    return image;
}

} // namespace

WindowsMediaIntegration::WindowsMediaIntegration(
    QQuickWindow *window,
    DesktopController *controller)
    : QObject(window),
      m_window(window),
      m_controller(controller)
{
    if (!m_window || !m_controller)
        return;

    m_hwnd = reinterpret_cast<HWND>(m_window->winId());

    if (!m_hwnd)
        return;

    initializeSystemMediaControls(m_hwnd);
    initializeTaskbarButtons(m_hwnd);

    QCoreApplication::instance()->installNativeEventFilter(this);

    connect(m_controller,
            &DesktopController::changed,
            this,
            [this] {
                updateFromController();
            });

    connect(m_controller,
            &DesktopController::playbackPositionChanged,
            this,
            [this] {
                updateFromController();
            });

    updateFromController();
}

WindowsMediaIntegration::~WindowsMediaIntegration()
{
    if (QCoreApplication::instance())
        QCoreApplication::instance()->removeNativeEventFilter(this);

    if (m_smtc && m_hasButtonPressedToken) {
        try {
            m_smtc.ButtonPressed(m_buttonPressedToken);
        } catch (...) {
        }
    }

    if (m_smtc) {
        try {
            m_smtc.IsEnabled(false);
            m_smtc.PlaybackStatus(MediaPlaybackStatus::Closed);
        } catch (...) {
        }
    }

    destroyIcons();

    if (m_taskbar) {
        m_taskbar->Release();
        m_taskbar = nullptr;
    }
}

void WindowsMediaIntegration::initializeSystemMediaControls(HWND hwnd)
{
    try {
        // Qt may already have initialized COM on this thread. In that case,
        // RPC_E_CHANGED_MODE is acceptable: the existing apartment remains
        // usable for these calls.
        const HRESULT initResult = RoInitialize(RO_INIT_MULTITHREADED);
        Q_UNUSED(initResult);

        auto factory =
            winrt::get_activation_factory<SystemMediaTransportControls>();

        auto interop =
            factory.as<ISystemMediaTransportControlsInterop>();

        SystemMediaTransportControls controls{nullptr};

        winrt::check_hresult(
            interop->GetForWindow(
                hwnd,
                winrt::guid_of<SystemMediaTransportControls>(),
                winrt::put_abi(controls)));

        m_smtc = controls;

        m_smtc.IsEnabled(true);
        m_smtc.IsPlayEnabled(true);
        m_smtc.IsPauseEnabled(true);
        m_smtc.IsNextEnabled(true);
        m_smtc.IsPreviousEnabled(true);

        m_buttonPressedToken = m_smtc.ButtonPressed(
            [this](const SystemMediaTransportControls &,
                   const SystemMediaTransportControlsButtonPressedEventArgs &args) {
                QString action;

                switch (args.Button()) {
                case SystemMediaTransportControlsButton::Play:
                    action = QStringLiteral("resume");
                    break;

                case SystemMediaTransportControlsButton::Pause:
                    action = QStringLiteral("pause");
                    break;

                case SystemMediaTransportControlsButton::Next:
                    action = QStringLiteral("next");
                    break;

                case SystemMediaTransportControlsButton::Previous:
                    action = QStringLiteral("previous");
                    break;

                default:
                    break;
                }

                if (!action.isEmpty()) {
                    QMetaObject::invokeMethod(
                        this,
                        [this, action] {
                            dispatchAction(action);
                        },
                        Qt::QueuedConnection);
                }
            });

        m_hasButtonPressedToken = true;

    } catch (const winrt::hresult_error &) {
        // SMTC is optional. The desktop application must continue working
        // even if Windows media integration is unavailable.
        m_smtc = nullptr;
    } catch (...) {
        m_smtc = nullptr;
    }
}

void WindowsMediaIntegration::initializeTaskbarButtons(HWND hwnd)
{
    const HRESULT createResult = CoCreateInstance(
        CLSID_TaskbarList,
        nullptr,
        CLSCTX_INPROC_SERVER,
        IID_PPV_ARGS(&m_taskbar));

    if (FAILED(createResult) || !m_taskbar) {
        m_taskbar = nullptr;
        return;
    }

    if (FAILED(m_taskbar->HrInit())) {
        m_taskbar->Release();
        m_taskbar = nullptr;
        return;
    }

    m_previousIcon = createButtonIcon(PreviousButton, false);
    m_playPauseIcon = createButtonIcon(PlayPauseButton, false);
    m_nextIcon = createButtonIcon(NextButton, false);

    if (!m_previousIcon || !m_playPauseIcon || !m_nextIcon) {
        destroyIcons();
        m_taskbar->Release();
        m_taskbar = nullptr;
        return;
    }

    // Keep the logical order explicitly LTR:
    // Previous | Play/Pause | Next.
    // Each HICON contains an explicitly drawn, unmirrored bitmap.
    THUMBBUTTON buttons[3]{};

    const auto configureButton = [](THUMBBUTTON &button,
                                    UINT id,
                                    HICON icon,
                                    const wchar_t *tooltip) {
        button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
        button.iId = id;
        button.hIcon = icon;
        button.dwFlags = THBF_ENABLED;
        wcscpy_s(button.szTip, tooltip);
    };

    configureButton(
        buttons[0],
        PreviousButton,
        m_previousIcon,
        L"Previous");

    configureButton(
        buttons[1],
        PlayPauseButton,
        m_playPauseIcon,
        L"Play");

    configureButton(
        buttons[2],
        NextButton,
        m_nextIcon,
        L"Next");

    if (SUCCEEDED(m_taskbar->ThumbBarAddButtons(hwnd, 3, buttons)))
        m_taskbarButtonsAdded = true;
}

void WindowsMediaIntegration::updateFromController()
{
    if (!m_controller)
        return;

    updateSystemMediaControls(m_controller->state());
}

void WindowsMediaIntegration::updateSystemMediaControls(
    const QVariantMap &state)
{
    const QVariantMap playback = state.value(QStringLiteral("playback")).toMap();
    const QVariantMap song = state.value(QStringLiteral("song")).toMap();

    const bool playing = playback.value(QStringLiteral("playing")).toBool();

    const QString title = stringValue(
        song,
        QStringLiteral("title"),
        QStringLiteral("Velune"));

    const QString artist = stringValue(
        song,
        QStringLiteral("artist"),
        QStringLiteral(""));

    const QString artwork = stringValue(
        song,
        QStringLiteral("artwork"),
        QStringLiteral(""));

    if (playing != m_lastPlaying) {
        m_lastPlaying = playing;
        updateTaskbarButtons(playing);
    }

    if (!m_smtc)
        return;

    try {
        if (song.isEmpty()) {
            m_smtc.PlaybackStatus(MediaPlaybackStatus::Closed);
            return;
        }

        m_smtc.PlaybackStatus(
            playing
                ? MediaPlaybackStatus::Playing
                : MediaPlaybackStatus::Paused);

        const bool metadataChanged =
            title != m_lastTitle ||
            artist != m_lastArtist ||
            artwork != m_lastArtwork;

        if (!metadataChanged)
            return;

        auto updater = m_smtc.DisplayUpdater();
        updater.Type(MediaPlaybackType::Music);

        auto properties = updater.MusicProperties();
        properties.Title(title.toStdWString());
        properties.Artist(artist.toStdWString());

        const QUrl url = artworkUrl(artwork);

        if (url.isValid()) {
            try {
                const Uri uri(url.toString(QUrl::FullyEncoded).toStdWString());
                updater.Thumbnail(
                    RandomAccessStreamReference::CreateFromUri(uri));
            } catch (...) {
                // Metadata remains useful even if the artwork URI cannot
                // be converted into a Windows Runtime stream reference.
            }
        }

        updater.Update();

        m_lastTitle = title;
        m_lastArtist = artist;
        m_lastArtwork = artwork;

    } catch (const winrt::hresult_error &) {
        // Metadata failures must not affect playback.
    } catch (...) {
    }
}

void WindowsMediaIntegration::updateTaskbarButtons(bool playing)
{
    if (!m_taskbar || !m_taskbarButtonsAdded)
        return;

    HICON newIcon = createButtonIcon(PlayPauseButton, playing);
    if (!newIcon)
        return;

    THUMBBUTTON button{};
    button.dwMask = THB_ICON | THB_TOOLTIP | THB_FLAGS;
    button.iId = PlayPauseButton;
    button.hIcon = newIcon;
    button.dwFlags = THBF_ENABLED;

    wcscpy_s(
        button.szTip,
        playing ? L"Pause" : L"Play");

    const HRESULT result =
        m_taskbar->ThumbBarUpdateButtons(m_hwnd, 1, &button);

    if (SUCCEEDED(result)) {
        if (m_playPauseIcon)
            DestroyIcon(m_playPauseIcon);

        m_playPauseIcon = newIcon;
    } else {
        DestroyIcon(newIcon);
    }
}

bool WindowsMediaIntegration::nativeEventFilter(
    const QByteArray &eventType,
    void *message,
    qintptr *result)
{
    if (eventType != "windows_generic_MSG" || !message)
        return false;

    const auto *msg = static_cast<const MSG *>(message);

    if (msg->message != WM_COMMAND)
        return false;

    if (HIWORD(msg->wParam) != THBN_CLICKED)
        return false;

    const UINT buttonId = LOWORD(msg->wParam);

    switch (buttonId) {
    case PreviousButton:
        dispatchAction(QStringLiteral("previous"));
        break;

    case PlayPauseButton:
        dispatchAction(
            m_lastPlaying
                ? QStringLiteral("pause")
                : QStringLiteral("resume"));
        break;

    case NextButton:
        dispatchAction(QStringLiteral("next"));
        break;

    default:
        return false;
    }

    if (result)
        *result = 0;

    return true;
}

void WindowsMediaIntegration::dispatchAction(const QString &action)
{
    if (m_controller)
        m_controller->action(action);
}

HICON WindowsMediaIntegration::createButtonIcon(
    TaskbarButtonId button,
    bool playing) const
{
    return createNativeIcon(drawButtonIcon(button, playing));
}

void WindowsMediaIntegration::destroyIcons()
{
    if (m_previousIcon) {
        DestroyIcon(m_previousIcon);
        m_previousIcon = nullptr;
    }

    if (m_playPauseIcon) {
        DestroyIcon(m_playPauseIcon);
        m_playPauseIcon = nullptr;
    }

    if (m_nextIcon) {
        DestroyIcon(m_nextIcon);
        m_nextIcon = nullptr;
    }
}

} // namespace velune

#endif // Q_OS_WIN

