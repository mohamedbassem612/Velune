#pragma once

#include <QObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QString>

namespace velune {

class DesktopUpdater : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool updateAvailable READ updateAvailable NOTIFY changed)
    Q_PROPERTY(bool checking READ checking NOTIFY changed)
    Q_PROPERTY(QString latestVersion READ latestVersion NOTIFY changed)
    Q_PROPERTY(QString status READ status NOTIFY changed)

public:
    explicit DesktopUpdater(QObject *parent = nullptr);

    bool updateAvailable() const { return m_updateAvailable; }
    bool checking() const { return m_checking; }
    QString latestVersion() const { return m_latestVersion; }
    QString status() const { return m_status; }

    Q_INVOKABLE void checkForUpdates();
    Q_INVOKABLE void openReleasePage();

signals:
    void changed();

private:
    static QString releaseApiUrl();
    static QString releasePageUrl();

    QNetworkAccessManager m_network;
    QNetworkReply *m_reply = nullptr;
    bool m_updateAvailable = false;
    bool m_checking = false;
    QString m_latestVersion;
    QString m_status = QStringLiteral("Not checked yet");
};

} // namespace velune
