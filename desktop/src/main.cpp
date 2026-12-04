
#include "DesktopController.h"

#ifdef Q_OS_WIN
#include "platform/WindowsMediaIntegration.h"
#include <QQuickWindow>
#include <memory>
#endif

#include <QCommandLineParser>
#include <QCryptographicHash>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QProcess>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickStyle>
#include <QStandardPaths>
#include <QSysInfo>
#include <QThread>

using namespace velune;

namespace {

QString updaterMarkerPath(const QString &installationRoot)
{
    const QString normalizedRoot =
        QDir::cleanPath(QFileInfo(installationRoot).absoluteFilePath());

    const QByteArray digest =
        QCryptographicHash::hash(
            normalizedRoot.toUtf8(),
            QCryptographicHash::Sha256)
            .toHex()
            .left(16);

    return QDir(QDir::tempPath()).filePath(
        QStringLiteral("velune-updater-%1.lock")
            .arg(QString::fromLatin1(digest)));
}

bool waitForUpdaterAndRelaunch()
{
    const QString installationRoot =
        QDir::cleanPath(QCoreApplication::applicationDirPath());

    const QString markerPath =
        updaterMarkerPath(installationRoot);

    if (!QFileInfo::exists(markerPath))
        return false;

    qInfo().noquote()
        << "An update is currently being applied. Waiting for the updater.";

    QElapsedTimer timer;
    timer.start();

    constexpr qint64 timeoutMs = 120000;
    constexpr unsigned long pollIntervalMs = 250;

    while (QFileInfo::exists(markerPath) &&
           timer.elapsed() < timeoutMs) {
        QThread::msleep(pollIntervalMs);
    }

    if (QFileInfo::exists(markerPath)) {
        qWarning().noquote()
            << "Updater wait timed out. Continuing startup.";
        return false;
    }

    qInfo().noquote()
        << "Updater finished. Starting a fresh application process.";

    const QString executable =
        QCoreApplication::applicationFilePath();

    const QStringList arguments =
        QCoreApplication::arguments().mid(1);

    if (QProcess::startDetached(
            executable,
            arguments,
            QDir::currentPath())) {
        return true;
    }

    qWarning().noquote()
        << "Could not start the replacement application process. "
           "Continuing startup in the current process.";

    return false;
}

} // namespace

int main(int argc, char **argv)
{
#ifdef Q_OS_LINUX
    // QML file/folder dialogs use the platform theme's native picker.
    // Without a theme on GTK desktops Qt falls back to its own Quick file browser.
    if (qEnvironmentVariableIsEmpty("QT_QPA_PLATFORMTHEME")) {
        const auto desktop = qgetenv("XDG_CURRENT_DESKTOP").toLower();

        if (desktop.contains("gnome") ||
            desktop.contains("xfce") ||
            desktop.contains("cinnamon") ||
            desktop.contains("mate")) {
            qputenv("QT_QPA_PLATFORMTHEME", "gtk3");
        }
    }
#endif

    QGuiApplication app(argc, argv);

    app.setApplicationName("Velune");
    app.setOrganizationName("Velune");

#if VELUNE_HAS_RELEASE_VERSION
    app.setApplicationVersion(QStringLiteral(VELUNE_VERSION));
#else
    app.setApplicationVersion(QStringLiteral("dev"));
#endif

    app.setDesktopFileName("velune");
    app.setWindowIcon(QIcon(":/assets/velune.svg"));

    // A manually launched instance must not load application files while
    // the updater is replacing them. Once the updater releases its marker,
    // start a fresh process so all application files are loaded cleanly.
    if (waitForUpdaterAndRelaunch())
        return 0;

    for (const auto &file :
         QDir(QCoreApplication::applicationDirPath() + "/fonts")
             .entryList({"*.otf", "*.ttf"}, QDir::Files)) {
        QFontDatabase::addApplicationFont(
            QCoreApplication::applicationDirPath() + "/fonts/" + file);
    }

    QQuickStyle::setStyle("Basic");

    QCommandLineParser parser;
    parser.addHelpOption();
    parser.addVersionOption();
    parser.addOption({"data-dir", "Use a separate library directory.", "path"});
    parser.addOption({"preview", "Use a separate preview library."});
    parser.process(app);

    auto dir = parser.value("data-dir");

    if (dir.isEmpty()) {
        dir = QStandardPaths::writableLocation(
                  QStandardPaths::AppDataLocation) +
              (parser.isSet("preview") ? "-preview" : "");
    }

    QDir().mkpath(dir);

    QString restoreError;

    if (!BackupService::applyPending(dir, &restoreError)) {
        qCritical().noquote() << restoreError;
        return 1;
    }

    int result = 0;

    {
        Library library(dir);
        ConnectClient client(&library);
        MusicService music(&library, &client);
        Discovery discovery;

        auto advertise = [&] {
            discovery.advertise(
                client.identity(),
                client.listeningPort(),
                QSysInfo::machineHostName());
        };

        QObject::connect(
            &client,
            &ConnectClient::serverChanged,
            &discovery,
            advertise);

        advertise();

        DesktopController backend(
            &library,
            &music,
            &client,
            &discovery);

        QQmlApplicationEngine engine;

        // Make the QML module at :/Velune/qmldir discoverable.
        engine.addImportPath(QStringLiteral(":/"));

        engine.rootContext()->setContextProperty(
            "backend",
            &backend);

        engine.load(QUrl(QStringLiteral("qrc:/Velune/qml/Main.qml")));

        if (engine.rootObjects().isEmpty()) {
            qCritical().noquote()
                << "Failed to load the Velune QML application.";
            return 1;
        }

#ifdef Q_OS_WIN
        std::unique_ptr<WindowsMediaIntegration> windowsMedia;

        if (auto *window =
                qobject_cast<QQuickWindow *>(
                    engine.rootObjects().constFirst())) {
            try {
                window->winId();

                windowsMedia =
                    std::make_unique<WindowsMediaIntegration>(
                        window,
                        &backend);
            } catch (...) {
                qWarning().noquote()
                    << "Windows Media Integration initialization failed. "
                       "Continuing without Windows media integration.";
                windowsMedia.reset();
            }
        }
#endif

        result = app.exec();
    }

    if (result == 42) {
        if (!BackupService::applyPending(dir, &restoreError)) {
            qCritical().noquote() << restoreError;
            return 1;
        }

        return QProcess::startDetached(
                   QCoreApplication::applicationFilePath(),
                   QCoreApplication::arguments().mid(1))
                   ? 0
                   : 1;
    }

    // Exit code 43 is reserved for the standalone updater helper.
    // The helper waits for this process to terminate before replacing files.
    if (result == 43)
        return 0;

    return result;
}

