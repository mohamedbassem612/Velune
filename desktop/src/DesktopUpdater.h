#pragma once

#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QTemporaryDir>
#include <QUrl>

#include <memory>

namespace velune {

class DesktopUpdater final : public QObject {
    Q_OBJECT

    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY changed)
    Q_PROPERTY(bool checking READ checking NOTIFY changed)
    Q_PROPERTY(bool downloading READ downloading NOTIFY changed)
    Q_PROPERTY(int progress READ progress NOTIFY changed)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)

public:
    explicit DesktopUpdater(QObject *parent = nullptr);
    ~DesktopUpdater() override;

    bool updateAvailable() const { return m_updateAvailable; }
    bool checking() const { return m_checking; }
    bool downloading() const { return m_downloading; }
    int progress() const { return m_progress; }
    QString latestVersion() const { return m_latestVersion; }
    QString status() const { return m_status; }

    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void openReleasePage();
    Q_INVOKABLE void installUpdate();

signals:
    void changed();

    // The GUI process must exit with code 43 after the helper has started.
    // The helper waits for this process to terminate before replacing files.
    void restartRequested();

private:
    enum class RequestKind {
        None,
        Release,
        Manifest,
        Archive
    };

    void setStatus(const QString &status);
    void setChecking(bool checking);
    void setDownloading(bool downloading);
    void setProgress(int progress);

    void handleReleaseReply(QNetworkReply *reply);
    void handleManifestReply(QNetworkReply *reply);
    void handleArchiveReply(QNetworkReply *reply);

    void requestManifest(const QUrl &url);
    void requestArchive(const QUrl &url);
    void startHelper();

    QString platformId() const;
    QString manifestAssetName() const;
    QString deltaAssetName() const;
    QString fullPackageAssetName() const;

    bool validateManifest(const QByteArray &data,
                          QString *errorMessage) const;
    bool verifyDownloadedArchive(QString *errorMessage) const;

    static QString releaseApiUrl();
    static QString releasePageUrl();
    static QString normalizedVersion(QString version);

    QNetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    RequestKind m_requestKind = RequestKind::None;

    bool m_updateAvailable = false;
    bool m_checking = false;
    bool m_downloading = false;
    int m_progress = 0;

    QString m_latestVersion;
    QString m_latestTag;
    QString m_status = QStringLiteral("Not checked yet");

    QUrl m_manifestUrl;
    QUrl m_archiveUrl;

    QByteArray m_manifestData;
    QString m_manifestPath;
    QString m_archivePath;

    QString m_selectedArchiveName;
    QString m_platform;
    bool m_usingDelta = false;

    // The helper needs these files after this GUI process exits. Before
    // handing off, auto-removal is disabled; the helper owns final cleanup.
    QTemporaryDir m_workDirectory;
};

} // namespace velune

