
#include "DesktopUpdater.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>
#include <QProcess>
#include <QSaveFile>
#include <QSet>
#include <QSysInfo>
#include <QTimer>
#include <QUrlQuery>
#include <QVersionNumber>
#include <QRegularExpression>

namespace velune {

namespace {

constexpr int kNetworkTimeoutMs = 120000;

QString helperExecutableName()
{
#ifdef Q_OS_WIN
    return QStringLiteral("velune-updater-helper.exe");
#else
    return QStringLiteral("velune-updater-helper");
#endif
}

QString updaterMarkerPath(const QString &installationRoot)
{
    const QString normalizedRoot =
        QDir::cleanPath(QFileInfo(installationRoot).absoluteFilePath());

    const QByteArray digest =
        QCryptographicHash::hash(normalizedRoot.toUtf8(),
                                 QCryptographicHash::Sha256)
            .toHex()
            .left(16);

    return QDir(QDir::tempPath()).filePath(
        QStringLiteral("velune-updater-%1.lock")
            .arg(QString::fromLatin1(digest)));
}

QUrl releaseDownloadUrl(const QString &tag, const QString &assetName)
{
    return QUrl(QStringLiteral(
        "https://github.com/mohamedbassem612/Velune/releases/download/%1/%2")
                    .arg(QString::fromLatin1(QUrl::toPercentEncoding(tag)),
                         QString::fromLatin1(QUrl::toPercentEncoding(assetName))));
}

bool isValidHttpsUrl(const QUrl &url)
{
    return url.isValid() &&
           url.scheme() == QStringLiteral("https") &&
           url.host().compare(QStringLiteral("github.com"),
                              Qt::CaseInsensitive) == 0 &&
           url.userInfo().isEmpty();
}

QString currentVersion()
{
#if VELUNE_HAS_RELEASE_VERSION
    return QStringLiteral(VELUNE_VERSION);
#else
    return {};
#endif
}

bool extractReleaseVersion(const QString &tag, QString *version)
{
    QString extracted;

    if (tag.startsWith(QStringLiteral("desktop-v"))) {
        extracted = tag.mid(QStringLiteral("desktop-v").size());
    } else if (tag.startsWith(QLatin1Char('v'))) {
        extracted = tag.mid(1);
    } else {
        return false;
    }

    static const QRegularExpression versionPattern(
        QStringLiteral("^[0-9]+\\.[0-9]+\\.[0-9]+$"));

    if (!versionPattern.match(extracted).hasMatch())
        return false;

    const QVersionNumber parsed = QVersionNumber::fromString(extracted);

    if (parsed.isNull() || parsed.segmentCount() != 3)
        return false;

    if (version)
        *version = extracted;

    return true;
}

bool releaseHasAsset(const QJsonObject &release, const QString &assetName)
{
    const QJsonArray assets =
        release.value(QStringLiteral("assets")).toArray();

    for (const QJsonValue &value : assets) {
        if (!value.isObject())
            continue;

        if (value.toObject().value(QStringLiteral("name")).toString() ==
            assetName) {
            return true;
        }
    }

    return false;
}

} // namespace

DesktopUpdater::DesktopUpdater(QObject *parent)
    : QObject(parent)
{
#if VELUNE_HAS_RELEASE_VERSION
    QTimer::singleShot(1800, this, &DesktopUpdater::checkForUpdates);
#else
    m_status =
        QStringLiteral("Development build — release updates are disabled.");
#endif
}

DesktopUpdater::~DesktopUpdater()
{
    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }
}

QString DesktopUpdater::releaseApiUrl()
{
    return QStringLiteral(
        "https://api.github.com/repos/mohamedbassem612/Velune/releases?per_page=100");
}

QString DesktopUpdater::releasePageUrl()
{
    return QStringLiteral(
        "https://github.com/mohamedbassem612/Velune/releases/latest");
}

QString DesktopUpdater::normalizedVersion(QString version)
{
    version = version.trimmed();

    if (version.startsWith(QStringLiteral("desktop-v")))
        version.remove(0, QStringLiteral("desktop-v").size());
    else if (version.startsWith(QLatin1Char('v'), Qt::CaseInsensitive))
        version.remove(0, 1);

    return version;
}

QString DesktopUpdater::platformId() const
{
#ifdef Q_OS_WIN
    return QStringLiteral("windows-x64");
#elif defined(Q_OS_LINUX)
    return QStringLiteral("linux-x86_64");
#else
    return {};
#endif
}

QString DesktopUpdater::manifestAssetName() const
{
    if (m_platform == QStringLiteral("windows-x64"))
        return QStringLiteral("Velune-Desktop-windows-x64-manifest.json");

    if (m_platform == QStringLiteral("linux-x86_64"))
        return QStringLiteral("Velune-Desktop-linux-x86_64-manifest.json");

    return {};
}

QString DesktopUpdater::deltaAssetName() const
{
    if (m_platform == QStringLiteral("windows-x64"))
        return QStringLiteral("Velune-Desktop-windows-x64-delta.zip");

    if (m_platform == QStringLiteral("linux-x86_64"))
        return QStringLiteral("Velune-Desktop-linux-x86_64-delta.zip");

    return {};
}

QString DesktopUpdater::fullPackageAssetName() const
{
    if (m_platform == QStringLiteral("windows-x64"))
        return QStringLiteral("Velune-Desktop-windows-x64.zip");

    if (m_platform == QStringLiteral("linux-x86_64"))
        return QStringLiteral("Velune-Desktop-linux-x86_64.tar.gz");

    return {};
}

void DesktopUpdater::setStatus(const QString &status)
{
    if (m_status == status)
        return;

    m_status = status;
    emit changed();
}

void DesktopUpdater::setChecking(bool checking)
{
    if (m_checking == checking)
        return;

    m_checking = checking;
    emit changed();
}

void DesktopUpdater::setDownloading(bool downloading)
{
    if (m_downloading == downloading)
        return;

    m_downloading = downloading;
    emit changed();
}

void DesktopUpdater::setProgress(int progress)
{
    progress = qBound(0, progress, 100);

    if (m_progress == progress)
        return;

    m_progress = progress;
    emit changed();
}

void DesktopUpdater::checkForUpdates()
{
#if !VELUNE_HAS_RELEASE_VERSION
    m_updateAvailable = false;
    m_checking = false;
    m_downloading = false;
    m_progress = 0;
    m_latestVersion.clear();
    m_latestTag.clear();
    setStatus(QStringLiteral(
        "Development build — release updates are disabled."));
    emit changed();
    return;
#endif

    if (m_checking || m_downloading)
        return;

    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }

    m_platform = platformId();

    if (m_platform.isEmpty()) {
        m_updateAvailable = false;
        setStatus(QStringLiteral(
            "Automatic updates are not supported on this platform."));
        return;
    }

    m_updateAvailable = false;
    m_latestVersion.clear();
    m_latestTag.clear();
    m_manifestData.clear();
    m_manifestPath.clear();
    m_archivePath.clear();
    m_selectedArchiveName.clear();
    m_usingDelta = false;
    m_progress = 0;

    setChecking(true);
    setStatus(QStringLiteral("Checking for updates…"));

    QNetworkRequest request{QUrl(releaseApiUrl())};
    request.setRawHeader("Accept", "application/vnd.github+json");
    request.setRawHeader("X-GitHub-Api-Version", "2022-11-28");
    request.setRawHeader("User-Agent", "Velune-Desktop-Updater");
    request.setTransferTimeout(20000);
    request.setAttribute(
        QNetworkRequest::RedirectPolicyAttribute,
        QNetworkRequest::NoLessSafeRedirectPolicy);

    m_requestKind = RequestKind::Release;
    m_reply = m_network.get(request);

    connect(m_reply, &QNetworkReply::finished, this, [this] {
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;
        m_requestKind = RequestKind::None;

        if (!reply)
            return;

        handleReleaseReply(reply);
        reply->deleteLater();
    });
}

void DesktopUpdater::handleReleaseReply(QNetworkReply *reply)
{
    const QByteArray body = reply->readAll();
    const QNetworkReply::NetworkError networkError = reply->error();
    const int httpStatus =
        reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();

    if (networkError != QNetworkReply::NoError ||
        httpStatus < 200 || httpStatus >= 300) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "Could not check for updates. Open the release page to check manually."));
        return;
    }

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(body, &parseError);

    if (parseError.error != QJsonParseError::NoError ||
        !document.isArray()) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "The release information could not be read."));
        return;
    }

    const QString expectedManifest = manifestAssetName();

    if (expectedManifest.isEmpty()) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "Automatic updates are not supported on this platform."));
        return;
    }

    QJsonObject selectedRelease;
    QString selectedTag;
    QString selectedVersion;
    QVersionNumber selectedVersionNumber;
    bool selectedIsDesktopTag = false;

    const QJsonArray releases = document.array();

    for (const QJsonValue &value : releases) {
        if (!value.isObject())
            continue;

        const QJsonObject release = value.toObject();

        if (release.value(QStringLiteral("draft")).toBool() ||
            release.value(QStringLiteral("prerelease")).toBool()) {
            continue;
        }

        const QString tag =
            release.value(QStringLiteral("tag_name")).toString().trimmed();

        QString version;

        if (!extractReleaseVersion(tag, &version))
            continue;

        if (!releaseHasAsset(release, expectedManifest))
            continue;

        const QVersionNumber versionNumber =
            QVersionNumber::fromString(version);

        const bool isDesktopTag =
            tag.startsWith(QStringLiteral("desktop-v"));

        const int comparison =
            QVersionNumber::compare(versionNumber, selectedVersionNumber);

        if (selectedRelease.isEmpty() ||
            comparison > 0 ||
            (comparison == 0 && isDesktopTag && !selectedIsDesktopTag)) {
            selectedRelease = release;
            selectedTag = tag;
            selectedVersion = version;
            selectedVersionNumber = versionNumber;
            selectedIsDesktopTag = isDesktopTag;
        }
    }

    if (selectedTag.isEmpty()) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "No published stable desktop release with the required manifest was found."));
        return;
    }

    const QString current = normalizedVersion(currentVersion());

    if (current.isEmpty()) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral("The current application version is invalid."));
        return;
    }

    const QVersionNumber latestNumber =
        QVersionNumber::fromString(selectedVersion);
    const QVersionNumber currentNumber =
        QVersionNumber::fromString(current);

    if (latestNumber.isNull() || currentNumber.isNull()) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "Could not compare release versions."));
        return;
    }

    m_latestTag = selectedTag;
    m_latestVersion = selectedVersion;

    m_updateAvailable =
        QVersionNumber::compare(latestNumber, currentNumber) > 0;

    if (!m_updateAvailable) {
        setChecking(false);
        setStatus(QStringLiteral("Velune is up to date."));
        emit changed();
        return;
    }

    const QString expectedFullPackage = fullPackageAssetName();

    if (!releaseHasAsset(selectedRelease, expectedFullPackage)) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral(
            "This release does not contain the required full update package."));
        emit changed();
        return;
    }

    const QUrl manifestUrl =
        releaseDownloadUrl(m_latestTag, expectedManifest);

    if (!isValidHttpsUrl(manifestUrl)) {
        m_updateAvailable = false;
        setChecking(false);
        setStatus(QStringLiteral("The update manifest URL is invalid."));
        return;
    }

    setStatus(QStringLiteral("Update %1 is available.").arg(m_latestVersion));
    requestManifest(manifestUrl);
}

void DesktopUpdater::requestManifest(const QUrl &url)
{
    if (!isValidHttpsUrl(url)) {
        setChecking(false);
        setStatus(QStringLiteral("The update manifest URL is invalid."));
        return;
    }

    m_manifestUrl = url;

    QNetworkRequest request{url};
    request.setRawHeader("Accept", "application/json");
    request.setRawHeader("User-Agent", "Velune-Desktop-Updater");
    request.setTransferTimeout(kNetworkTimeoutMs);
    request.setAttribute(
        QNetworkRequest::RedirectPolicyAttribute,
        QNetworkRequest::NoLessSafeRedirectPolicy);

    m_requestKind = RequestKind::Manifest;
    m_reply = m_network.get(request);

    connect(m_reply, &QNetworkReply::finished, this, [this] {
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;
        m_requestKind = RequestKind::None;

        if (!reply)
            return;

        handleManifestReply(reply);
        reply->deleteLater();
    });
}

void DesktopUpdater::handleManifestReply(QNetworkReply *reply)
{
    const QByteArray body = reply->readAll();
    const QNetworkReply::NetworkError networkError = reply->error();
    const int httpStatus =
        reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();

    if (networkError != QNetworkReply::NoError ||
        httpStatus < 200 || httpStatus >= 300) {
        setChecking(false);
        setStatus(QStringLiteral(
            "Could not download the update manifest."));
        return;
    }

    QString errorMessage;

    if (!validateManifest(body, &errorMessage)) {
        setChecking(false);
        setStatus(QStringLiteral("Invalid update manifest: %1")
                      .arg(errorMessage));
        return;
    }

    m_manifestData = body;

    if (!m_workDirectory.isValid()) {
        setChecking(false);
        setStatus(QStringLiteral(
            "Could not create a temporary update directory."));
        return;
    }

    m_manifestPath =
        m_workDirectory.filePath(QStringLiteral("manifest.json"));

    QSaveFile manifestFile(m_manifestPath);

    if (!manifestFile.open(QIODevice::WriteOnly) ||
        manifestFile.write(m_manifestData) != m_manifestData.size() ||
        !manifestFile.commit()) {
        setChecking(false);
        setStatus(QStringLiteral(
            "Could not save the downloaded update manifest."));
        return;
    }

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(m_manifestData, &parseError);

    if (parseError.error != QJsonParseError::NoError ||
        !document.isObject()) {
        setChecking(false);
        setStatus(QStringLiteral("The update manifest is invalid."));
        return;
    }

    const QJsonObject manifest = document.object();
    const QString deltaName =
        manifest.value(QStringLiteral("deltaAsset")).toString();
    const QString fullName =
        manifest.value(QStringLiteral("fullPackageAsset")).toString();

    const QString expectedDelta = deltaAssetName();
    const QString expectedFull = fullPackageAssetName();

    if (fullName != expectedFull) {
        setChecking(false);
        setStatus(QStringLiteral(
            "The manifest references an unexpected full package."));
        return;
    }

    if (!deltaName.isEmpty() && deltaName != expectedDelta) {
        setChecking(false);
        setStatus(QStringLiteral(
            "The manifest references an unexpected delta package."));
        return;
    }

    if (!deltaName.isEmpty()) {
        m_usingDelta = true;
        m_selectedArchiveName = deltaName;
    } else {
        m_usingDelta = false;
        m_selectedArchiveName = fullName;
    }

    const QUrl archiveUrl =
        releaseDownloadUrl(m_latestTag, m_selectedArchiveName);

    if (!isValidHttpsUrl(archiveUrl)) {
        setChecking(false);
        setStatus(QStringLiteral("The update archive URL is invalid."));
        return;
    }

    setChecking(false);
    requestArchive(archiveUrl);
}

bool DesktopUpdater::validateManifest(
    const QByteArray &data,
    QString *errorMessage) const
{
    auto failValidation = [errorMessage](const QString &message) {
        if (errorMessage)
            *errorMessage = message;
        return false;
    };

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(data, &parseError);

    if (parseError.error != QJsonParseError::NoError ||
        !document.isObject()) {
        return failValidation(QStringLiteral("Invalid JSON"));
    }

    const QJsonObject root = document.object();

    if (root.value(QStringLiteral("schemaVersion")).toInt() != 1)
        return failValidation(QStringLiteral("Unsupported schema version"));

    if (root.value(QStringLiteral("version")).toString() != m_latestVersion)
        return failValidation(QStringLiteral("Version does not match release"));

    if (root.value(QStringLiteral("platform")).toString() != m_platform)
        return failValidation(QStringLiteral("Platform does not match this build"));

    if (root.value(QStringLiteral("fullPackageAsset")).toString() !=
        fullPackageAssetName()) {
        return failValidation(QStringLiteral("Unexpected full package asset"));
    }

    const QJsonArray files =
        root.value(QStringLiteral("files")).toArray();

    if (files.isEmpty())
        return failValidation(QStringLiteral("Manifest contains no files"));

    auto safeRelativePath = [](const QString &path) {
        if (path.isEmpty() || path.contains(QChar::Null) ||
            path.startsWith(QLatin1Char('/')) ||
            path.startsWith(QLatin1Char('\\')) ||
            path.contains(QLatin1Char('\\')) ||
            path.contains(QLatin1Char(':'))) {
            return false;
        }

        const QStringList parts =
            path.split(QLatin1Char('/'), Qt::KeepEmptyParts);

        if (parts.isEmpty())
            return false;

        for (const QString &part : parts) {
            if (part.isEmpty() ||
                part == QStringLiteral(".") ||
                part == QStringLiteral("..")) {
                return false;
            }
        }

        return true;
    };

    QSet<QString> seen;

    for (const QJsonValue &value : files) {
        if (!value.isObject())
            return failValidation(QStringLiteral("Invalid file entry"));

        const QJsonObject object = value.toObject();
        const QString path =
            object.value(QStringLiteral("path")).toString();

        const QJsonValue sizeValue =
            object.value(QStringLiteral("size"));
        const QJsonValue hashValue =
            object.value(QStringLiteral("sha256"));

        if (!safeRelativePath(path))
            return failValidation(QStringLiteral("Unsafe file path"));

        if (!sizeValue.isDouble() ||
            sizeValue.toDouble() < 0 ||
            sizeValue.toDouble() !=
                static_cast<double>(
                    static_cast<qint64>(sizeValue.toDouble()))) {
            return failValidation(QStringLiteral("Invalid file size"));
        }

        const QString hash = hashValue.toString().toLower();

        if (hash.size() != 64)
            return failValidation(QStringLiteral("Invalid SHA-256"));

        for (const QChar c : hash) {
            const ushort u = c.unicode();
            if (!((u >= '0' && u <= '9') ||
                  (u >= 'a' && u <= 'f'))) {
                return failValidation(QStringLiteral("Invalid SHA-256"));
            }
        }

        if (seen.contains(path))
            return failValidation(QStringLiteral("Duplicate file path"));

        seen.insert(path);
    }

    const QJsonArray removed =
        root.value(QStringLiteral("removed")).toArray();

    QSet<QString> removedSeen;

    for (const QJsonValue &value : removed) {
        if (!value.isString())
            return failValidation(QStringLiteral("Invalid removed entry"));

        const QString path = value.toString();

        if (!safeRelativePath(path) ||
            seen.contains(path) ||
            removedSeen.contains(path)) {
            return failValidation(QStringLiteral(
                "Unsafe, duplicate, or conflicting removed path"));
        }

        removedSeen.insert(path);
    }

    const QString deltaName =
        root.value(QStringLiteral("deltaAsset")).toString();

    if (!deltaName.isEmpty() && deltaName != deltaAssetName())
        return failValidation(QStringLiteral("Unexpected delta asset"));

    return true;
}

void DesktopUpdater::requestArchive(const QUrl &url)
{
    if (!isValidHttpsUrl(url)) {
        setDownloading(false);
        setStatus(QStringLiteral("The update archive URL is invalid."));
        return;
    }

    m_archiveUrl = url;
    m_archivePath =
        m_workDirectory.filePath(m_selectedArchiveName);

    auto output = std::make_shared<QSaveFile>(m_archivePath);

    if (!output->open(QIODevice::WriteOnly)) {
        setDownloading(false);
        setStatus(QStringLiteral(
            "Could not create the temporary update archive."));
        return;
    }

    QNetworkRequest request{url};
    request.setRawHeader("User-Agent", "Velune-Desktop-Updater");
    request.setTransferTimeout(kNetworkTimeoutMs);
    request.setAttribute(
        QNetworkRequest::RedirectPolicyAttribute,
        QNetworkRequest::NoLessSafeRedirectPolicy);

    setDownloading(true);
    setProgress(0);
    setStatus(QStringLiteral("Downloading update…"));

    m_requestKind = RequestKind::Archive;
    m_reply = m_network.get(request);

    connect(m_reply, &QNetworkReply::readyRead, this,
            [this, output] {
        if (!m_reply)
            return;

        const QByteArray chunk = m_reply->readAll();

        if (!chunk.isEmpty() &&
            output->write(chunk) != chunk.size()) {
            m_reply->abort();
        }
    });

    connect(m_reply, &QNetworkReply::downloadProgress, this,
            [this](qint64 received, qint64 total) {
        if (total > 0) {
            const int percent = static_cast<int>(
                (received * 100) / total);
            setProgress(percent);
            setStatus(QStringLiteral("Downloading update… %1%")
                          .arg(percent));
        }
    });

    connect(m_reply, &QNetworkReply::finished, this,
            [this, output] {
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;
        m_requestKind = RequestKind::None;

        if (!reply)
            return;

        const QByteArray remaining = reply->readAll();

        if (!remaining.isEmpty() &&
            output->write(remaining) != remaining.size()) {
            reply->abort();
        }

        const QNetworkReply::NetworkError networkError = reply->error();
        const int httpStatus =
            reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();

        const bool networkSuccess =
            networkError == QNetworkReply::NoError &&
            httpStatus >= 200 && httpStatus < 300;

        const bool fileSuccess =
            networkSuccess && output->commit();

        reply->deleteLater();

        if (!fileSuccess) {
            output->cancelWriting();

            if (m_usingDelta) {
                setDownloading(false);
                setProgress(0);
                setStatus(QStringLiteral(
                    "Delta download failed. Downloading the full package…"));

                m_usingDelta = false;
                m_selectedArchiveName = fullPackageAssetName();

                const QUrl fullUrl =
                    releaseDownloadUrl(m_latestTag,
                                       m_selectedArchiveName);

                requestArchive(fullUrl);
                return;
            }

            setDownloading(false);
            setProgress(0);
            setStatus(QStringLiteral(
                "The update package could not be downloaded."));
            return;
        }

        handleArchiveReply(reply);
    });
}

void DesktopUpdater::handleArchiveReply(QNetworkReply *reply)
{
    Q_UNUSED(reply);

    QString errorMessage;

    if (!verifyDownloadedArchive(&errorMessage)) {
        if (m_usingDelta) {
            QFile::remove(m_archivePath);

            setDownloading(false);
            setProgress(0);
            setStatus(QStringLiteral(
                "Delta package verification failed. Downloading the full package…"));

            m_usingDelta = false;
            m_selectedArchiveName = fullPackageAssetName();

            requestArchive(releaseDownloadUrl(
                m_latestTag, m_selectedArchiveName));
            return;
        }

        setDownloading(false);
        setProgress(0);
        setStatus(QStringLiteral("Update package verification failed: %1")
                      .arg(errorMessage));
        return;
    }

    setProgress(100);
    setStatus(QStringLiteral("Update downloaded and verified."));
    startHelper();
}

bool DesktopUpdater::verifyDownloadedArchive(
    QString *errorMessage) const
{
    auto failVerification = [errorMessage](const QString &message) {
        if (errorMessage)
            *errorMessage = message;
        return false;
    };

    const QFileInfo info(m_archivePath);

    if (!info.exists() || !info.isFile() || info.size() <= 0)
        return failVerification(QStringLiteral("Archive is missing or empty"));

    QFile file(m_archivePath);

    if (!file.open(QIODevice::ReadOnly))
        return failVerification(QStringLiteral("Could not read archive"));

    const QByteArray prefix = file.peek(512);

    if (prefix.left(14).compare(
            QByteArrayLiteral("<!DOCTYPE html"), Qt::CaseInsensitive) == 0 ||
        prefix.left(5).compare(
            QByteArrayLiteral("<html"), Qt::CaseInsensitive) == 0 ||
        prefix.startsWith("{\"message\"")) {
        return failVerification(QStringLiteral(
            "The server returned an error document instead of an archive"));
    }

    if (m_selectedArchiveName.endsWith(QStringLiteral(".zip"),
                                       Qt::CaseInsensitive)) {
        if (prefix.size() < 4 ||
            !(prefix.startsWith("PK\x03\x04") ||
              prefix.startsWith("PK\x05\x06") ||
              prefix.startsWith("PK\x07\x08"))) {
            return failVerification(QStringLiteral(
                "Downloaded file is not a valid ZIP archive"));
        }
    } else if (m_selectedArchiveName.endsWith(
                   QStringLiteral(".tar.gz"),
                   Qt::CaseInsensitive)) {
        if (prefix.size() < 2 ||
            static_cast<unsigned char>(prefix.at(0)) != 0x1f ||
            static_cast<unsigned char>(prefix.at(1)) != 0x8b) {
            return failVerification(QStringLiteral(
                "Downloaded file is not a valid gzip archive"));
        }
    } else {
        return failVerification(QStringLiteral(
            "Unknown update archive format"));
    }

    return true;
}

void DesktopUpdater::installUpdate()
{
    if (!m_updateAvailable) {
        setStatus(QStringLiteral("There is no update available to install."));
        return;
    }

    if (m_checking || m_downloading) {
        setStatus(QStringLiteral(
            "Please wait for the current update operation to finish."));
        return;
    }

    if (!m_manifestData.isEmpty() &&
        QFileInfo::exists(m_archivePath) &&
        verifyDownloadedArchive(nullptr)) {
        startHelper();
        return;
    }

    if (m_manifestData.isEmpty()) {
        checkForUpdates();
        return;
    }

    requestArchive(m_archiveUrl);
}

void DesktopUpdater::startHelper()
{
    if (m_manifestPath.isEmpty() ||
        m_archivePath.isEmpty() ||
        !QFileInfo::exists(m_manifestPath) ||
        !QFileInfo::exists(m_archivePath)) {
        setDownloading(false);
        setStatus(QStringLiteral(
            "The downloaded update files are incomplete."));
        return;
    }

    const QString applicationDirectory =
        QCoreApplication::applicationDirPath();

    const QString helperPath =
        QDir(applicationDirectory).filePath(helperExecutableName());

    if (!QFileInfo(helperPath).isFile()) {
        setDownloading(false);
        setStatus(QStringLiteral(
            "The updater helper is missing from the installation."));
        return;
    }

    const QString root =
        QDir::cleanPath(applicationDirectory);

    const QString executable =
        QDir::cleanPath(QCoreApplication::applicationFilePath());

    const QString workingDirectory =
        QDir::cleanPath(QDir::currentPath());

    const QString markerPath = updaterMarkerPath(root);

    QJsonArray restartArguments;

    const QStringList originalArguments =
        QCoreApplication::arguments().mid(1);

    for (const QString &argument : originalArguments)
        restartArguments.append(argument);

    const QString encodedRestartArguments =
        QString::fromUtf8(
            QJsonDocument(restartArguments).toJson(QJsonDocument::Compact));

    QStringList arguments;
    arguments
        << QStringLiteral("--root") << root
        << QStringLiteral("--archive") << m_archivePath
        << QStringLiteral("--manifest") << m_manifestPath
        << QStringLiteral("--pid")
        << QString::number(QCoreApplication::applicationPid())
        << QStringLiteral("--executable") << executable
        << QStringLiteral("--working-directory") << workingDirectory
        << QStringLiteral("--platform") << m_platform
        << QStringLiteral("--version") << m_latestVersion
        << QStringLiteral("--delta")
        << (m_usingDelta ? QStringLiteral("1") : QStringLiteral("0"))
        << QStringLiteral("--marker") << markerPath
        << QStringLiteral("--restart-args")
        << encodedRestartArguments;

    m_workDirectory.setAutoRemove(false);

    qint64 helperPid = 0;

    if (!QProcess::startDetached(helperPath, arguments,
                                 applicationDirectory, &helperPid)) {
        m_workDirectory.setAutoRemove(true);
        setDownloading(false);
        setStatus(QStringLiteral(
            "Could not start the updater helper."));
        return;
    }

    setDownloading(false);
    setStatus(QStringLiteral(
        "Update helper started. Velune is restarting to install the update…"));

    emit changed();
    emit restartRequested();
}

void DesktopUpdater::openReleasePage()
{
    const QString url = m_latestTag.isEmpty()
        ? releasePageUrl()
        : QStringLiteral(
              "https://github.com/mohamedbassem612/Velune/releases/tag/%1")
              .arg(QString::fromLatin1(QUrl::toPercentEncoding(m_latestTag)));

    if (!QDesktopServices::openUrl(QUrl(url))) {
        setStatus(QStringLiteral(
            "Could not open the release page. Visit "
            "github.com/mohamedbassem612/Velune/releases manually."));
    }
}

} // namespace velune

