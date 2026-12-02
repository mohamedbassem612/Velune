#include "DesktopUpdater.h"

#include <QDesktopServices>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkRequest>
#include <QTimer>
#include <QUrl>
#include <QVersionNumber>

namespace velune {

namespace {
QString normalizedVersion(QString version) {
    version = version.trimmed();
    if (version.startsWith(QLatin1Char('v'), Qt::CaseInsensitive))
        version.remove(0, 1);
    return version;
}
} // namespace

DesktopUpdater::DesktopUpdater(QObject *parent)
    : QObject(parent) {
    // Development builds have no release version to compare against.
    // Give the main window and its QML scene time to appear before checking.
#if defined(VELUNE_VERSION) && VELUNE_VERSION[0] != '\0'
    QTimer::singleShot(1800, this, &DesktopUpdater::checkForUpdates);
#else
    m_status = QStringLiteral("Development build — release updates are disabled.");
#endif
}

QString DesktopUpdater::releaseApiUrl() {
    return QStringLiteral("https://api.github.com/repos/mohamedbassem612/Velune/releases/latest");
}

QString DesktopUpdater::releasePageUrl() {
    return QStringLiteral("https://github.com/mohamedbassem612/Velune/releases/latest");
}

void DesktopUpdater::checkForUpdates() {
#if !defined(VELUNE_VERSION) || VELUNE_VERSION[0] == '\0'
    m_updateAvailable = false;
    m_checking = false;
    m_status = QStringLiteral("Development build — release updates are disabled.");
    emit changed();
    return;
#endif
    if (m_checking)
        return;

    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }

    m_checking = true;
    m_status = QStringLiteral("Checking for updates…");
    emit changed();

    QNetworkRequest request{QUrl(releaseApiUrl())};
    request.setRawHeader("Accept", "application/vnd.github+json");
    request.setRawHeader("X-GitHub-Api-Version", "2022-11-28");
    request.setRawHeader("User-Agent", "Velune-Desktop-Updater");
    request.setTransferTimeout(20000);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);

    m_reply = m_network.get(request);
    connect(m_reply, &QNetworkReply::finished, this, [this] {
        QNetworkReply *reply = m_reply;
        m_reply = nullptr;

        const QByteArray body = reply->readAll();
        const auto networkError = reply->error();
        const int httpStatus =
            reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        reply->deleteLater();

        m_checking = false;

        if (networkError != QNetworkReply::NoError || httpStatus < 200 || httpStatus >= 300) {
            m_updateAvailable = false;
            m_status = QStringLiteral("Could not check for updates. Open the release page to check manually.");
            emit changed();
            return;
        }

        QJsonParseError parseError;
        const QJsonDocument document = QJsonDocument::fromJson(body, &parseError);
        if (parseError.error != QJsonParseError::NoError || !document.isObject()) {
            m_updateAvailable = false;
            m_status = QStringLiteral("The release information could not be read. Open the release page to check manually.");
            emit changed();
            return;
        }

        const QString tag = document.object().value(QStringLiteral("tag_name")).toString();
        const QString latest = normalizedVersion(tag);
        const QString current = normalizedVersion(QStringLiteral(VELUNE_VERSION));

        if (latest.isEmpty() || current.isEmpty()) {
            m_updateAvailable = false;
            m_status = QStringLiteral("The release version is invalid. Open the release page to check manually.");
            emit changed();
            return;
        }

        const QVersionNumber latestNumber = QVersionNumber::fromString(latest);
        const QVersionNumber currentNumber = QVersionNumber::fromString(current);
        if (latestNumber.isNull() || currentNumber.isNull()) {
            m_updateAvailable = false;
            m_status = QStringLiteral("Could not compare release versions. Open the release page to check manually.");
            emit changed();
            return;
        }

        m_latestVersion = latest;
        m_updateAvailable = QVersionNumber::compare(latestNumber, currentNumber) > 0;
        m_status = m_updateAvailable
                       ? QStringLiteral("Update available: %1").arg(latest)
                       : QStringLiteral("Velune is up to date.");
        emit changed();
    });
}

void DesktopUpdater::openReleasePage() {
    if (!QDesktopServices::openUrl(QUrl(releasePageUrl()))) {
        m_status = QStringLiteral("Could not open the release page. Visit github.com/mohamedbassem612/Velune/releases manually.");
        emit changed();
    }
}

} // namespace velune
