
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStringList>
#include <QStandardPaths>
#include <QThread>

#ifdef Q_OS_WIN
#include <QApplication>
#include <QLabel>
#include <QProgressBar>
#include <QPushButton>
#include <QVBoxLayout>
#include <QWidget>
#include <windows.h>
#include <tlhelp32.h>
#else
#include <QCoreApplication>
#include <signal.h>
#include <unistd.h>
#endif

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <limits>

namespace {

constexpr qint64 kLogMaximumBytes = 1024 * 1024;
constexpr int kParentWaitMs = 10 * 60 * 1000;
constexpr int kOtherInstancesWaitMs = 60 * 1000;
constexpr int kCopyRetryCount = 10;
constexpr int kCopyRetryDelayMs = 500;

struct Options {
    QString root;
    QString archive;
    QString manifest;
    QString executable;
    QString workingDirectory;
    QString platform;
    QString version;
    QString restartArguments;
    QString marker;
    qint64 parentPid = -1;
    bool delta = false;
};

struct ManifestFile {
    QString path;
    qint64 size = -1;
    QByteArray sha256;
};

struct Manifest {
    int schemaVersion = 0;
    QString version;
    QString platform;
    QString fullPackageAsset;
    QString deltaAsset;
    QList<ManifestFile> files;
    QStringList removed;
    QHash<QString, ManifestFile> byPath;
};

struct BackupEntry {
    QString relativePath;
    QString backupPath;
    bool existed = false;
};

class Logger {
public:
    static Logger &instance() {
        static Logger logger;
        return logger;
    }

    void initialize() {
        QString directory =
            QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);

        if (directory.isEmpty())
            directory = QDir::home().filePath(QStringLiteral(".local/share/Velune"));

        QDir().mkpath(directory);
        m_path = QDir(directory).filePath(QStringLiteral("updater.log"));

        QFile file(m_path);
        if (file.exists() && file.size() > kLogMaximumBytes) {
            file.open(QIODevice::WriteOnly | QIODevice::Truncate);
            file.close();
        }

        log(QStringLiteral("Updater helper started"));
    }

    void log(const QString &message) {
        const QString line =
            QStringLiteral("[%1] %2\n")
                .arg(QDateTime::currentDateTime().toString(Qt::ISODateWithMs),
                     message);

        std::fprintf(stderr, "%s", qPrintable(line));
        std::fflush(stderr);

        if (m_path.isEmpty())
            return;

        QFile file(m_path);
        if (file.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
            file.write(line.toUtf8());
            file.close();
        }
    }

private:
    QString m_path;
};

void logMessage(const QString &message) {
    Logger::instance().log(message);
}

QString errorText(const QString &message) {
    return QStringLiteral("Updater error: %1").arg(message);
}

bool fail(const QString &message) {
    logMessage(errorText(message));
    return false;
}

class MarkerGuard {
public:
    explicit MarkerGuard(const QString &path)
        : m_path(path) {
        if (m_path.isEmpty())
            return;

        QFile file(m_path);
        if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
            logMessage(QStringLiteral("Could not create update marker: %1: %2")
                           .arg(m_path, file.errorString()));
            return;
        }

        file.write(QByteArray::number(QCoreApplication::applicationPid()));
        file.write("\n");
        file.close();
        m_created = true;
        logMessage(QStringLiteral("Update marker created"));
    }

    ~MarkerGuard() {
        if (m_created) {
            if (QFile::remove(m_path))
                logMessage(QStringLiteral("Update marker removed"));
            else
                logMessage(QStringLiteral("WARNING: Could not remove update marker"));
        }
    }

    bool isValid() const {
        return m_created;
    }

private:
    QString m_path;
    bool m_created = false;
};

#ifdef Q_OS_WIN
class ProgressWindow final : public QWidget {
public:
    ProgressWindow() {
        setWindowTitle(QStringLiteral("Velune Update"));
        setWindowFlags(Qt::Window
                       | Qt::WindowStaysOnTopHint
                       | Qt::CustomizeWindowHint
                       | Qt::WindowTitleHint);
        setFixedWidth(420);

        auto *layout = new QVBoxLayout(this);
        layout->setContentsMargins(18, 16, 18, 16);
        layout->setSpacing(12);

        m_status = new QLabel(QStringLiteral("Preparing update…"), this);
        m_status->setWordWrap(true);

        m_progress = new QProgressBar(this);
        m_progress->setRange(0, 1);
        m_progress->setValue(0);
        m_progress->setTextVisible(true);
        m_progress->setFormat(QStringLiteral("%v / %m files"));

        m_close = new QPushButton(QStringLiteral("Close"), this);
        m_close->setVisible(false);
        QObject::connect(m_close, &QPushButton::clicked, this, &QWidget::close);

        layout->addWidget(m_status);
        layout->addWidget(m_progress);
        layout->addWidget(m_close);

        setMinimumHeight(125);
        show();
        raise();
        activateWindow();
        QApplication::processEvents();
    }

    void setStatus(const QString &status) {
        m_status->setText(status);
        QApplication::processEvents();
    }

    void setTotal(int total) {
        m_progress->setRange(0, qMax(1, total));
        m_progress->setValue(0);
        m_progress->setFormat(QStringLiteral("%v / %m files"));
        QApplication::processEvents();
    }

    void setProgress(int completed, int total, const QString &status) {
        m_progress->setRange(0, qMax(1, total));
        m_progress->setValue(qBound(0, completed, qMax(1, total)));
        m_status->setText(status);
        QApplication::processEvents();
    }

    void showFailure(const QString &message) {
        m_status->setText(
            QStringLiteral("The update could not be completed.\n\n%1")
                .arg(message));
        m_progress->setFormat(QStringLiteral("Update failed"));
        m_close->setVisible(true);
        adjustSize();
        raise();
        activateWindow();
        QApplication::processEvents();

        // Keep the marker in place until the user closes the failure window.
        // The application must not start against a potentially partial install.
        while (isVisible())
            QApplication::processEvents(QEventLoop::AllEvents, 100);
    }

    void finishSuccessfully() {
        setStatus(QStringLiteral("Update complete. Restarting Velune…"));
        close();
        QApplication::processEvents();
    }

private:
    QLabel *m_status = nullptr;
    QProgressBar *m_progress = nullptr;
    QPushButton *m_close = nullptr;
};
#endif

bool parseOptions(const QStringList &arguments, Options *options) {
    if (!options)
        return false;

    QHash<QString, QString> values;

    for (qsizetype i = 1; i < arguments.size(); ++i) {
        const QString key = arguments.at(i);

        if (!key.startsWith(QStringLiteral("--")))
            return fail(QStringLiteral("Unexpected argument: %1").arg(key));

        if (i + 1 >= arguments.size())
            return fail(QStringLiteral("Missing value for %1").arg(key));

        if (values.contains(key))
            return fail(QStringLiteral("Duplicate argument: %1").arg(key));

        values.insert(key, arguments.at(++i));
    }

    const QStringList required = {
        QStringLiteral("--root"),
        QStringLiteral("--archive"),
        QStringLiteral("--manifest"),
        QStringLiteral("--pid"),
        QStringLiteral("--executable"),
        QStringLiteral("--working-directory"),
        QStringLiteral("--platform"),
        QStringLiteral("--version"),
        QStringLiteral("--delta"),
        QStringLiteral("--restart-args"),
        QStringLiteral("--marker")
    };

    for (const QString &key : required) {
        if (!values.contains(key))
            return fail(QStringLiteral("Missing required argument: %1").arg(key));
    }

    bool pidOk = false;
    options->parentPid = values.value(QStringLiteral("--pid")).toLongLong(&pidOk);

    if (!pidOk || options->parentPid <= 0)
        return fail(QStringLiteral("Invalid parent process ID"));

    const QString deltaValue = values.value(QStringLiteral("--delta"));
    if (deltaValue != QStringLiteral("0") && deltaValue != QStringLiteral("1"))
        return fail(QStringLiteral("--delta must be 0 or 1"));

    options->delta = deltaValue == QStringLiteral("1");
    options->root = QDir::cleanPath(values.value(QStringLiteral("--root")));
    options->archive = QDir::cleanPath(values.value(QStringLiteral("--archive")));
    options->manifest = QDir::cleanPath(values.value(QStringLiteral("--manifest")));
    options->executable = QDir::cleanPath(values.value(QStringLiteral("--executable")));
    options->workingDirectory =
        QDir::cleanPath(values.value(QStringLiteral("--working-directory")));
    options->platform = values.value(QStringLiteral("--platform"));
    options->version = values.value(QStringLiteral("--version"));
    options->restartArguments = values.value(QStringLiteral("--restart-args"));
    options->marker = QDir::cleanPath(values.value(QStringLiteral("--marker")));

    if (options->platform != QStringLiteral("linux-x86_64")
        && options->platform != QStringLiteral("windows-x64")) {
        return fail(QStringLiteral("Unsupported platform"));
    }

#ifdef Q_OS_WIN
    if (options->platform != QStringLiteral("windows-x64"))
        return fail(QStringLiteral("Platform does not match this updater binary"));
#else
    if (options->platform != QStringLiteral("linux-x86_64"))
        return fail(QStringLiteral("Platform does not match this updater binary"));
#endif

    if (options->version.isEmpty()
        || options->version.contains(QRegularExpression(QStringLiteral("\\s")))) {
        return fail(QStringLiteral("Invalid target version"));
    }

    if (options->marker.isEmpty())
        return fail(QStringLiteral("Update marker path is empty"));

    return true;
}

bool safeRelativePath(const QString &input, QString *normalized = nullptr) {
    if (input.isEmpty()
        || input.startsWith(QLatin1Char('/'))
        || input.contains(QLatin1Char('\\'))
        || input.contains(QChar::Null)
        || input.contains(QRegularExpression(QStringLiteral("[\\r\\n]")))) {
        return false;
    }

    const QStringList parts = input.split(QLatin1Char('/'), Qt::KeepEmptyParts);

    if (parts.isEmpty())
        return false;

    for (const QString &part : parts) {
        if (part.isEmpty() || part == QStringLiteral(".")
            || part == QStringLiteral("..") || part.contains(QLatin1Char(':'))) {
            return false;
        }
    }

    if (normalized)
        *normalized = parts.join(QLatin1Char('/'));

    return true;
}

QString absoluteCleanPath(const QString &path) {
    return QDir::cleanPath(QFileInfo(path).absoluteFilePath());
}

QString pathFor(const QString &root, const QString &relative) {
    return QDir(root).filePath(relative);
}

QByteArray sha256File(const QString &path, QString *error = nullptr) {
    QFile file(path);

    if (!file.open(QIODevice::ReadOnly)) {
        if (error)
            *error = QStringLiteral("Cannot read %1: %2").arg(path, file.errorString());
        return {};
    }

    QCryptographicHash hash(QCryptographicHash::Sha256);

    while (!file.atEnd()) {
        const QByteArray chunk = file.read(1024 * 1024);

        if (chunk.isEmpty() && file.error() != QFileDevice::NoError) {
            if (error)
                *error = QStringLiteral("Read failed for %1").arg(path);
            return {};
        }

        hash.addData(chunk);
    }

    return hash.result().toHex();
}

bool readManifest(const QString &path, Manifest *manifest) {
    if (!manifest)
        return false;

    QFile file(path);

    if (!file.open(QIODevice::ReadOnly))
        return fail(QStringLiteral("Cannot open update manifest: %1").arg(file.errorString()));

    QJsonParseError parseError;
    const QJsonDocument document =
        QJsonDocument::fromJson(file.readAll(), &parseError);

    if (parseError.error != QJsonParseError::NoError || !document.isObject())
        return fail(QStringLiteral("Update manifest is not valid JSON"));

    const QJsonObject object = document.object();

    if (!object.value(QStringLiteral("schemaVersion")).isDouble()
        || object.value(QStringLiteral("schemaVersion")).toInt() != 1) {
        return fail(QStringLiteral("Unsupported manifest schema version"));
    }

    manifest->schemaVersion = 1;
    manifest->version = object.value(QStringLiteral("version")).toString();
    manifest->platform = object.value(QStringLiteral("platform")).toString();
    manifest->deltaAsset = object.value(QStringLiteral("deltaAsset")).toString();
    manifest->fullPackageAsset =
        object.value(QStringLiteral("fullPackageAsset")).toString();

    if (manifest->version.isEmpty() || manifest->platform.isEmpty())
        return fail(QStringLiteral("Manifest is missing version or platform"));

    if (!object.value(QStringLiteral("files")).isArray())
        return fail(QStringLiteral("Manifest files field is missing or invalid"));

    const QJsonArray files = object.value(QStringLiteral("files")).toArray();

    if (files.isEmpty())
        return fail(QStringLiteral("Manifest contains no files"));

    for (const QJsonValue &value : files) {
        if (!value.isObject())
            return fail(QStringLiteral("Manifest contains an invalid file entry"));

        const QJsonObject item = value.toObject();
        const QString originalPath = item.value(QStringLiteral("path")).toString();
        QString relativePath;

        if (!safeRelativePath(originalPath, &relativePath))
            return fail(QStringLiteral("Manifest contains an unsafe file path"));

        if (!item.value(QStringLiteral("size")).isDouble())
            return fail(QStringLiteral("Manifest file size is missing"));

        const double rawSize = item.value(QStringLiteral("size")).toDouble();

        if (rawSize < 0
            || rawSize > static_cast<double>((std::numeric_limits<qint64>::max)())
            || rawSize != static_cast<double>(static_cast<qint64>(rawSize))) {
            return fail(QStringLiteral("Manifest contains an invalid file size"));
        }

        const QString digest =
            item.value(QStringLiteral("sha256")).toString().toLower();

        if (!QRegularExpression(QStringLiteral("^[0-9a-f]{64}$"))
                 .match(digest).hasMatch()) {
            return fail(QStringLiteral("Manifest contains an invalid SHA-256"));
        }

        if (manifest->byPath.contains(relativePath))
            return fail(QStringLiteral("Manifest contains duplicate paths"));

        ManifestFile entry;
        entry.path = relativePath;
        entry.size = static_cast<qint64>(rawSize);
        entry.sha256 = digest.toLatin1();

        manifest->files.append(entry);
        manifest->byPath.insert(relativePath, entry);
    }

    const QJsonValue removedValue = object.value(QStringLiteral("removed"));

    if (!removedValue.isUndefined() && !removedValue.isArray())
        return fail(QStringLiteral("Manifest removed field is invalid"));

    const QJsonArray removed = removedValue.toArray();
    QSet<QString> removedSet;

    for (const QJsonValue &value : removed) {
        if (!value.isString())
            return fail(QStringLiteral("Manifest contains an invalid removed path"));

        QString relativePath;

        if (!safeRelativePath(value.toString(), &relativePath))
            return fail(QStringLiteral("Manifest contains an unsafe removed path"));

        if (manifest->byPath.contains(relativePath) || removedSet.contains(relativePath))
            return fail(QStringLiteral("Manifest contains conflicting removed paths"));

        removedSet.insert(relativePath);
        manifest->removed.append(relativePath);
    }

    return true;
}

bool waitForParent(qint64 pid) {
    logMessage(QStringLiteral("Waiting for parent process %1 to exit").arg(pid));

#ifdef Q_OS_WIN
    HANDLE process = OpenProcess(SYNCHRONIZE, FALSE, static_cast<DWORD>(pid));

    if (!process) {
        const DWORD error = GetLastError();
        if (error == ERROR_INVALID_PARAMETER) {
            logMessage(QStringLiteral("Parent process no longer exists"));
            return true;
        }
        return fail(QStringLiteral("Cannot open parent process (Windows error %1)")
                        .arg(error));
    }

    const DWORD result = WaitForSingleObject(process, kParentWaitMs);
    CloseHandle(process);

    if (result != WAIT_OBJECT_0)
        return fail(QStringLiteral("Timed out waiting for the application to exit"));

    logMessage(QStringLiteral("Parent process exited"));
    return true;
#else
    qint64 elapsed = 0;

    while (elapsed < kParentWaitMs) {
        if (kill(static_cast<pid_t>(pid), 0) != 0 && errno == ESRCH) {
            logMessage(QStringLiteral("Parent process exited"));
            return true;
        }

        QThread::msleep(200);
        elapsed += 200;
    }

    return fail(QStringLiteral("Timed out waiting for the application to exit"));
#endif
}

#ifdef Q_OS_WIN
bool veluneProcessIsRunning(QString *error = nullptr) {
    HANDLE snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);

    if (snapshot == INVALID_HANDLE_VALUE) {
        if (error)
            *error = QStringLiteral("Could not inspect running processes (Windows error %1)")
                         .arg(GetLastError());
        return true;
    }

    PROCESSENTRY32W entry{};
    entry.dwSize = sizeof(entry);

    bool found = false;

    if (Process32FirstW(snapshot, &entry)) {
        do {
            if (entry.th32ProcessID == GetCurrentProcessId())
                continue;

            if (_wcsicmp(entry.szExeFile, L"velune.exe") == 0) {
                found = true;
                break;
            }
        } while (Process32NextW(snapshot, &entry));
    }

    CloseHandle(snapshot);
    return found;
}

bool waitForOtherVeluneInstances() {
    logMessage(QStringLiteral("Checking for other Velune processes"));

    qint64 elapsed = 0;

    while (elapsed <= kOtherInstancesWaitMs) {
        QString inspectionError;
        const bool running = veluneProcessIsRunning(&inspectionError);

        if (!inspectionError.isEmpty())
            return fail(inspectionError);

        if (!running) {
            logMessage(QStringLiteral("No other Velune process is running"));
            return true;
        }

        QThread::msleep(250);
        elapsed += 250;
    }

    return fail(QStringLiteral(
        "Another Velune instance is still running. No installation files were changed."));
}
#else
bool waitForOtherVeluneInstances() {
    return true;
}
#endif

bool runProcess(const QString &program,
                const QStringList &arguments,
                const QString &workingDirectory,
                QString *error = nullptr) {
    QProcess process;
    process.setProgram(program);
    process.setArguments(arguments);

    if (!workingDirectory.isEmpty())
        process.setWorkingDirectory(workingDirectory);

    process.setProcessChannelMode(QProcess::MergedChannels);
    process.start();

    if (!process.waitForStarted(15000)) {
        if (error)
            *error = QStringLiteral("Could not start %1: %2")
                         .arg(program, process.errorString());
        return false;
    }

    if (!process.waitForFinished(10 * 60 * 1000)) {
        process.kill();
        process.waitForFinished();

        if (error)
            *error = QStringLiteral("%1 timed out").arg(program);
        return false;
    }

    if (process.exitStatus() != QProcess::NormalExit || process.exitCode() != 0) {
        if (error) {
            *error = QStringLiteral("%1 failed with exit code %2:\n%3")
                         .arg(program)
                         .arg(process.exitCode())
                         .arg(QString::fromLocal8Bit(process.readAll()));
        }
        return false;
    }

    return true;
}

quint16 readU16(const QByteArray &data, qsizetype offset, bool *ok) {
    if (offset < 0 || offset + 2 > data.size()) {
        *ok = false;
        return 0;
    }

    const auto *p = reinterpret_cast<const uchar *>(data.constData() + offset);
    return static_cast<quint16>(p[0] | (static_cast<quint16>(p[1]) << 8));
}

quint32 readU32(const QByteArray &data, qsizetype offset, bool *ok) {
    if (offset < 0 || offset + 4 > data.size()) {
        *ok = false;
        return 0;
    }

    const auto *p = reinterpret_cast<const uchar *>(data.constData() + offset);
    return static_cast<quint32>(p[0])
        | (static_cast<quint32>(p[1]) << 8)
        | (static_cast<quint32>(p[2]) << 16)
        | (static_cast<quint32>(p[3]) << 24);
}

bool validateZipEntries(const QString &archivePath,
                        QStringList *entries,
                        QString *error) {
    QFile file(archivePath);

    if (!file.open(QIODevice::ReadOnly)) {
        if (error)
            *error = QStringLiteral("Cannot open ZIP archive");
        return false;
    }

    const qint64 fileSize = file.size();
    const qint64 searchSize = qMin<qint64>(fileSize, 65557);

    if (fileSize < 22 || !file.seek(fileSize - searchSize)) {
        if (error)
            *error = QStringLiteral("Invalid ZIP archive");
        return false;
    }

    const QByteArray tail = file.read(searchSize);
    const qsizetype eocd = tail.lastIndexOf(QByteArray::fromHex("504b0506"));

    if (eocd < 0 || eocd + 22 > tail.size()) {
        if (error)
            *error = QStringLiteral("ZIP end-of-central-directory record not found");
        return false;
    }

    bool ok = true;
    const quint16 diskNumber = readU16(tail, eocd + 4, &ok);
    const quint16 centralDisk = readU16(tail, eocd + 6, &ok);
    const quint16 diskEntries = readU16(tail, eocd + 8, &ok);
    const quint16 totalEntries = readU16(tail, eocd + 10, &ok);
    const quint32 centralSize = readU32(tail, eocd + 12, &ok);
    const quint32 centralOffset = readU32(tail, eocd + 16, &ok);

    if (!ok || diskNumber != 0 || centralDisk != 0
        || diskEntries != totalEntries
        || totalEntries == 0xffff
        || centralSize == 0xffffffff
        || centralOffset == 0xffffffff) {
        if (error)
            *error = QStringLiteral("Multi-disk and ZIP64 archives are not supported");
        return false;
    }

    if (centralOffset > static_cast<quint64>(fileSize)
        || centralSize > static_cast<quint64>(fileSize) - centralOffset
        || !file.seek(centralOffset)) {
        if (error)
            *error = QStringLiteral("Invalid ZIP central directory bounds");
        return false;
    }

    const QByteArray central = file.read(centralSize);

    if (central.size() != static_cast<qsizetype>(centralSize)) {
        if (error)
            *error = QStringLiteral("Truncated ZIP central directory");
        return false;
    }

    QSet<quint32> localOffsets;
    qsizetype offset = 0;

    for (quint16 index = 0; index < totalEntries; ++index) {
        if (offset + 46 > central.size()
            || central.mid(offset, 4) != QByteArray::fromHex("504b0102")) {
            if (error)
                *error = QStringLiteral("Invalid ZIP central directory entry");
            return false;
        }

        const quint16 madeBy = readU16(central, offset + 4, &ok);
        const quint16 nameLength = readU16(central, offset + 28, &ok);
        const quint16 extraLength = readU16(central, offset + 30, &ok);
        const quint16 commentLength = readU16(central, offset + 32, &ok);
        const quint32 externalAttributes = readU32(central, offset + 38, &ok);
        const quint32 localOffset = readU32(central, offset + 42, &ok);

        const qsizetype recordLength =
            46 + nameLength + extraLength + commentLength;

        if (!ok || nameLength == 0 || offset + recordLength > central.size()) {
            if (error)
                *error = QStringLiteral("Malformed ZIP directory entry");
            return false;
        }

        const QString name = QString::fromUtf8(
            central.constData() + offset + 46, nameLength);

        const bool directoryEntry = name.endsWith(QLatin1Char('/'));
        const QString pathToValidate = directoryEntry
            ? name.left(name.size() - 1)
            : name;

        if (!safeRelativePath(pathToValidate)) {
            if (error)
                *error = QStringLiteral("ZIP contains an unsafe path");
            return false;
        }

        const quint16 creatorSystem = madeBy >> 8;
        const quint32 unixMode = externalAttributes >> 16;
        const quint32 fileType = unixMode & 0170000;

        if (creatorSystem == 3) {
            if (directoryEntry) {
                if (fileType != 0 && fileType != 0040000) {
                    if (error)
                        *error = QStringLiteral("ZIP contains a non-directory special entry");
                    return false;
                }
            } else if (fileType != 0 && fileType != 0100000) {
                if (error)
                    *error = QStringLiteral("ZIP contains a symlink or special file");
                return false;
            }
        }

        if (localOffsets.contains(localOffset)) {
            if (error)
                *error = QStringLiteral("ZIP contains aliased local file entries");
            return false;
        }

        localOffsets.insert(localOffset);

        if (entries)
            entries->append(pathToValidate);

        offset += recordLength;
    }

    if (offset != central.size()) {
        if (error)
            *error = QStringLiteral("Unexpected data in ZIP central directory");
        return false;
    }

    return true;
}

bool validateTarEntries(const QString &archivePath,
                        QStringList *entries,
                        QString *error) {
#ifndef Q_OS_WIN
    QProcess process;
    process.setProgram(QStringLiteral("tar"));
    process.setArguments({
        QStringLiteral("-tvzf"),
        archivePath,
        QStringLiteral("--quoting-style=escape")
    });
    process.start();

    if (!process.waitForStarted(10000)
        || !process.waitForFinished(10 * 60 * 1000)
        || process.exitStatus() != QProcess::NormalExit
        || process.exitCode() != 0) {
        if (error)
            *error = QStringLiteral("Cannot list tar archive");
        return false;
    }

    const QStringList lines =
        QString::fromLocal8Bit(process.readAllStandardOutput())
            .split(QLatin1Char('\n'), Qt::SkipEmptyParts);

    for (const QString &line : lines) {
        if (line.isEmpty())
            continue;

        const QChar type = line.at(0);

        if (type != QLatin1Char('-') && type != QLatin1Char('d')) {
            if (error)
                *error = QStringLiteral("Tar archive contains a link or special file");
            return false;
        }
    }

    Q_UNUSED(entries);
    return true;
#else
    Q_UNUSED(archivePath);
    Q_UNUSED(entries);
    if (error)
        *error = QStringLiteral("Tar archives are not supported on Windows");
    return false;
#endif
}

bool validateArchive(const Options &options, QString *error) {
    const QFileInfo archiveInfo(options.archive);

    if (!archiveInfo.isFile() || archiveInfo.isSymLink()) {
        if (error)
            *error = QStringLiteral("Update archive is missing or is a symbolic link");
        return false;
    }

    if (options.delta || options.platform == QStringLiteral("windows-x64")) {
        QStringList entries;
        return validateZipEntries(options.archive, &entries, error);
    }

    return validateTarEntries(options.archive, nullptr, error);
}

bool extractArchive(const Options &options,
                    const QString &destination,
                    QString *error) {
    if (!QDir().mkpath(destination)) {
        if (error)
            *error = QStringLiteral("Cannot create extraction directory");
        return false;
    }

    logMessage(QStringLiteral("Extracting update archive"));

#ifdef Q_OS_WIN
    QString escapedArchive = options.archive;
    escapedArchive.replace(QLatin1Char('\''), QStringLiteral("''"));

    QString escapedDestination = destination;
    escapedDestination.replace(QLatin1Char('\''), QStringLiteral("''"));

    const QString script =
        QStringLiteral(
            "Add-Type -AssemblyName System.IO.Compression.FileSystem; "
            "[System.IO.Compression.ZipFile]::ExtractToDirectory('%1','%2');")
            .arg(escapedArchive, escapedDestination);

    const bool result = runProcess(
        QStringLiteral("powershell.exe"),
        {
            QStringLiteral("-NoProfile"),
            QStringLiteral("-NonInteractive"),
            QStringLiteral("-ExecutionPolicy"),
            QStringLiteral("Bypass"),
            QStringLiteral("-Command"),
            script
        },
        QString(),
        error);
#else
    const bool result = options.delta
        ? runProcess(
              QStringLiteral("unzip"),
              {
                  QStringLiteral("-qq"),
                  QStringLiteral("-o"),
                  options.archive,
                  QStringLiteral("-d"),
                  destination
              },
              QString(),
              error)
        : runProcess(
              QStringLiteral("tar"),
              {
                  QStringLiteral("-xzf"),
                  options.archive,
                  QStringLiteral("-C"),
                  destination,
                  QStringLiteral("--no-same-owner"),
                  QStringLiteral("--no-same-permissions")
              },
              QString(),
              error);
#endif

    if (result)
        logMessage(QStringLiteral("Archive extraction completed"));
    else
        logMessage(QStringLiteral("Archive extraction failed: %1").arg(error ? *error : QString()));

    return result;
}

QString packageRoot(const QString &extractionRoot, bool delta) {
    QDir root(extractionRoot);

    if (delta)
        return root.absolutePath();

    const QString nested = root.filePath(QStringLiteral("Velune-Desktop"));

    if (QFileInfo(nested).isDir())
        return QDir(nested).absolutePath();

    return root.absolutePath();
}

bool validateExtractedTree(const QString &root,
                           const Manifest &manifest,
                           bool delta,
                           QString *error) {
    QDirIterator iterator(root, QDir::AllEntries | QDir::NoDotAndDotDot,
                          QDirIterator::Subdirectories);

    QSet<QString> seen;

    while (iterator.hasNext()) {
        const QString absolutePath = iterator.next();
        const QFileInfo info(absolutePath);

        if (info.isSymLink()) {
            if (error)
                *error = QStringLiteral("Extracted archive contains a symbolic link");
            return false;
        }

        if (info.isDir())
            continue;

        if (!info.isFile()) {
            if (error)
                *error = QStringLiteral("Extracted archive contains a special file");
            return false;
        }

        const QString relative =
            QDir(root).relativeFilePath(absolutePath)
                .replace(QDir::separator(), QLatin1Char('/'));

        if (!safeRelativePath(relative)) {
            if (error)
                *error = QStringLiteral("Extracted archive contains an unsafe path");
            return false;
        }

        if (!manifest.byPath.contains(relative)) {
            if (error)
                *error = QStringLiteral("Archive contains a file absent from the manifest: %1")
                             .arg(relative);
            return false;
        }

        if (seen.contains(relative)) {
            if (error)
                *error = QStringLiteral("Archive contains duplicate file paths");
            return false;
        }

        seen.insert(relative);

        const ManifestFile expected = manifest.byPath.value(relative);

        if (info.size() != expected.size) {
            if (error)
                *error = QStringLiteral("Extracted file size does not match manifest: %1")
                             .arg(relative);
            return false;
        }

        QString hashError;
        const QByteArray actualHash = sha256File(absolutePath, &hashError);

        if (!hashError.isEmpty() || actualHash != expected.sha256) {
            if (error)
                *error = hashError.isEmpty()
                    ? QStringLiteral("Extracted file hash mismatch: %1").arg(relative)
                    : hashError;
            return false;
        }
    }

    if (!delta) {
        if (seen.size() != manifest.files.size()) {
            if (error)
                *error = QStringLiteral("Full package is missing files listed in the manifest");
            return false;
        }

        for (const ManifestFile &entry : manifest.files) {
            if (!seen.contains(entry.path)) {
                if (error)
                    *error = QStringLiteral("Full package is missing %1").arg(entry.path);
                return false;
            }
        }
    }

    return true;
}

bool verifyInstalledTree(const QString &root,
                         const Manifest &manifest,
                         QString *error,
#ifdef Q_OS_WIN
                         ProgressWindow *window
#else
                         void *window
#endif
                         ) {
    Q_UNUSED(window);
    int completed = 0;
    const int total = manifest.files.size();

    for (const ManifestFile &entry : manifest.files) {
        const QString absolutePath = pathFor(root, entry.path);
        const QFileInfo info(absolutePath);

        if (!info.isFile() || info.isSymLink() || info.size() != entry.size) {
            if (error)
                *error = QStringLiteral("Installed file is missing or has the wrong size: %1")
                             .arg(entry.path);
            return false;
        }

        QString hashError;
        const QByteArray actualHash = sha256File(absolutePath, &hashError);

        if (!hashError.isEmpty() || actualHash != entry.sha256) {
            if (error)
                *error = hashError.isEmpty()
                    ? QStringLiteral("Installed file hash mismatch: %1").arg(entry.path)
                    : hashError;
            return false;
        }

        ++completed;
#ifdef Q_OS_WIN
        if (window)
            window->setProgress(completed, total, QStringLiteral("Verifying installed files…"));
#endif
    }

    return true;
}

bool copyFile(const QString &source,
              const QString &destination,
              QString *error) {
    const QFileInfo sourceInfo(source);

    if (!sourceInfo.isFile() || sourceInfo.isSymLink()) {
        if (error)
            *error = QStringLiteral("Source is not a regular file: %1").arg(source);
        return false;
    }

    const QFileInfo destinationInfo(destination);

    if (!QDir().mkpath(destinationInfo.absolutePath())) {
        if (error)
            *error = QStringLiteral("Cannot create directory for %1").arg(destination);
        return false;
    }

    const QString temporaryPath =
        destination + QStringLiteral(".velune-update-")
        + QString::number(QCoreApplication::applicationPid());

    QFile::remove(temporaryPath);

    if (!QFile::copy(source, temporaryPath)) {
        if (error)
            *error = QStringLiteral("Cannot stage file %1").arg(destination);
        return false;
    }

#ifdef Q_OS_WIN
    bool installed = false;
    DWORD lastError = ERROR_SUCCESS;

    for (int attempt = 0; attempt < kCopyRetryCount; ++attempt) {
        const DWORD flags = MOVEFILE_WRITE_THROUGH
            | (QFileInfo::exists(destination) ? MOVEFILE_REPLACE_EXISTING : 0);

        if (MoveFileExW(reinterpret_cast<LPCWSTR>(temporaryPath.utf16()),
                        reinterpret_cast<LPCWSTR>(destination.utf16()),
                        flags)) {
            installed = true;
            break;
        }

        lastError = GetLastError();

        if (lastError != ERROR_ACCESS_DENIED
            && lastError != ERROR_SHARING_VIOLATION) {
            break;
        }

        if (attempt + 1 < kCopyRetryCount) {
            logMessage(QStringLiteral("Retrying locked file replacement (%1/%2): %3")
                           .arg(attempt + 1)
                           .arg(kCopyRetryCount)
                           .arg(destination));
            QThread::msleep(kCopyRetryDelayMs);
        }
    }

    if (!installed) {
        QFile::remove(temporaryPath);
        if (error)
            *error = QStringLiteral("Cannot install %1 (Windows error %2)")
                         .arg(destination)
                         .arg(lastError);
        return false;
    }
#else
    if (!QFile::rename(temporaryPath, destination)) {
        QFile::remove(temporaryPath);
        if (error)
            *error = QStringLiteral("Cannot atomically replace %1").arg(destination);
        return false;
    }
#endif

    QFile::setPermissions(destination, sourceInfo.permissions());
    return true;
}

bool removePath(const QString &path, QString *error) {
    const QFileInfo info(path);

    if (!info.exists() && !info.isSymLink())
        return true;

    if (info.isSymLink()) {
        if (error)
            *error = QStringLiteral("Refusing to remove a symbolic link: %1").arg(path);
        return false;
    }

    if (info.isDir()) {
        if (!QDir(path).removeRecursively()) {
            if (error)
                *error = QStringLiteral("Cannot remove directory: %1").arg(path);
            return false;
        }
        return true;
    }

    if (!QFile::remove(path)) {
        if (error)
            *error = QStringLiteral("Cannot remove file: %1").arg(path);
        return false;
    }

    return true;
}

bool makeBackup(const QString &root,
                const QString &backupRoot,
                const QStringList &paths,
                QList<BackupEntry> *backup,
                QString *error) {
    if (!backup)
        return false;

    QSet<QString> unique;

    for (const QString &relative : paths) {
        if (unique.contains(relative))
            continue;

        unique.insert(relative);

        const QString source = pathFor(root, relative);
        const QFileInfo sourceInfo(source);

        if (sourceInfo.isSymLink()) {
            if (error)
                *error = QStringLiteral("Existing installation contains a symlink: %1")
                             .arg(relative);
            return false;
        }

        BackupEntry entry;
        entry.relativePath = relative;
        entry.backupPath = pathFor(backupRoot, relative);
        entry.existed = sourceInfo.isFile();

        if (sourceInfo.exists() && !sourceInfo.isFile()) {
            if (error)
                *error = QStringLiteral("Cannot back up non-file installation entry: %1")
                             .arg(relative);
            return false;
        }

        if (entry.existed) {
            if (!QDir().mkpath(QFileInfo(entry.backupPath).absolutePath())
                || !QFile::copy(source, entry.backupPath)) {
                if (error)
                    *error = QStringLiteral("Cannot back up %1").arg(relative);
                return false;
            }
        }

        backup->append(entry);
    }

    logMessage(QStringLiteral("Backup completed for %1 installation paths")
                   .arg(backup->size()));
    return true;
}

bool rollback(const QString &root,
              const QList<BackupEntry> &backup,
              QString *error) {
    logMessage(QStringLiteral("Starting rollback"));

    bool success = true;
    QStringList errors;

    for (auto it = backup.crbegin(); it != backup.crend(); ++it) {
        const QString destination = pathFor(root, it->relativePath);

        if (it->existed) {
            QString copyError;

            if (!copyFile(it->backupPath, destination, &copyError)) {
                success = false;
                errors.append(copyError);
            }
        } else {
            QString removeError;

            if (!removePath(destination, &removeError)) {
                success = false;
                errors.append(removeError);
            }
        }
    }

    if (!success && error)
        *error = errors.join(QLatin1Char('\n'));

    logMessage(success ? QStringLiteral("Rollback completed")
                       : QStringLiteral("Rollback failed: %1").arg(errors.join("; ")));
    return success;
}

void removeEmptyDirectories(const QString &root) {
    QDirIterator iterator(root, QDir::Dirs | QDir::NoDotAndDotDot,
                          QDirIterator::Subdirectories);

    QStringList directories;

    while (iterator.hasNext())
        directories.append(iterator.next());

    std::sort(directories.begin(), directories.end(),
              [](const QString &a, const QString &b) {
                  return a.count(QDir::separator()) > b.count(QDir::separator());
              });

    for (const QString &directory : directories) {
        QDir dir(directory);

        if (dir.entryList(QDir::AllEntries | QDir::NoDotAndDotDot).isEmpty())
            dir.rmdir(QStringLiteral("."));
    }
}

bool restartApplication(const Options &options, QString *error) {
    QStringList arguments;

    if (!options.restartArguments.isEmpty()) {
        QJsonParseError parseError;
        const QJsonDocument document =
            QJsonDocument::fromJson(options.restartArguments.toUtf8(), &parseError);

        if (parseError.error != QJsonParseError::NoError || !document.isArray()) {
            if (error)
                *error = QStringLiteral("--restart-args must be a JSON string array");
            return false;
        }

        for (const QJsonValue &value : document.array()) {
            if (!value.isString()) {
                if (error)
                    *error = QStringLiteral("--restart-args contains a non-string value");
                return false;
            }
            arguments.append(value.toString());
        }
    }

    const QString executable = absoluteCleanPath(options.executable);

    if (!QFileInfo(executable).isFile() || QFileInfo(executable).isSymLink()) {
        if (error)
            *error = QStringLiteral("Updated executable was not found");
        return false;
    }

    qint64 newPid = -1;

    if (!QProcess::startDetached(
            executable,
            arguments,
            options.workingDirectory,
            &newPid)) {
        if (error)
            *error = QStringLiteral("Could not restart Velune");
        return false;
    }

    logMessage(QStringLiteral("Restarted Velune (PID %1)").arg(newPid));
    return true;
}

bool performUpdate(const Options &options
#ifdef Q_OS_WIN
                   , ProgressWindow *window
#endif
                   , QString *finalError) {
    auto setFailure = [&](const QString &message) {
        if (finalError)
            *finalError = message;
        logMessage(errorText(message));
        return false;
    };

    Manifest manifest;

    logMessage(QStringLiteral("Reading update manifest"));
    if (!readManifest(options.manifest, &manifest))
        return setFailure(QStringLiteral("Could not read or validate the update manifest"));

    if (manifest.version != options.version)
        return setFailure(QStringLiteral("Manifest version does not match requested version"));

    if (manifest.platform != options.platform)
        return setFailure(QStringLiteral("Manifest platform does not match this updater"));

    if (options.delta && manifest.deltaAsset.isEmpty())
        return setFailure(QStringLiteral("Manifest does not declare a delta package"));

    if (!options.delta && manifest.fullPackageAsset.isEmpty())
        return setFailure(QStringLiteral("Manifest does not declare a full package"));

    if (!QFileInfo(options.root).isDir())
        return setFailure(QStringLiteral("Installation root does not exist"));

    if (!QFileInfo(options.root).isWritable())
        return setFailure(QStringLiteral("Installation directory is not writable"));

#ifdef Q_OS_WIN
    if (window)
        window->setTotal(manifest.files.size());
#endif

    if (!waitForParent(options.parentPid))
        return setFailure(QStringLiteral("Timed out waiting for the previous Velune process"));

    // This check must happen before any installation file is modified.
    if (!waitForOtherVeluneInstances())
        return setFailure(QStringLiteral(
            "Another Velune instance is still running. Close it and retry the update."));

    QString archiveError;
    logMessage(QStringLiteral("Validating update archive"));

    if (!validateArchive(options, &archiveError))
        return setFailure(archiveError);

    logMessage(QStringLiteral("Archive validation completed"));

    const QString workRoot = QFileInfo(options.manifest).absolutePath();
    const QString extractionRoot = QDir(workRoot).filePath(QStringLiteral("extracted"));
    const QString backupRoot = QDir(workRoot).filePath(QStringLiteral("backup"));

    QDir(extractionRoot).removeRecursively();
    QDir(backupRoot).removeRecursively();

    if (!QDir().mkpath(extractionRoot) || !QDir().mkpath(backupRoot))
        return setFailure(QStringLiteral("Cannot create updater working directories"));

#ifdef Q_OS_WIN
    if (window)
        window->setStatus(QStringLiteral("Extracting update package…"));
#endif

    QString extractionError;

    if (!extractArchive(options, extractionRoot, &extractionError))
        return setFailure(extractionError);

#ifdef Q_OS_WIN
    if (window)
        window->setStatus(QStringLiteral("Checking extracted files…"));
#endif

    const QString sourceRoot = packageRoot(extractionRoot, options.delta);

    if (!validateExtractedTree(sourceRoot, manifest, options.delta, &extractionError))
        return setFailure(extractionError);

    logMessage(QStringLiteral("Extracted files validated"));

    QStringList pathsToBackup;

    for (const ManifestFile &entry : manifest.files) {
        const QString source = pathFor(sourceRoot, entry.path);

        if (QFileInfo::exists(source))
            pathsToBackup.append(entry.path);
        else if (!options.delta)
            return setFailure(QStringLiteral("Full package is missing %1").arg(entry.path));
    }

    if (options.delta) {
        for (const QString &removed : manifest.removed)
            pathsToBackup.append(removed);

        for (const ManifestFile &entry : manifest.files) {
            const QString source = pathFor(sourceRoot, entry.path);

            if (QFileInfo::exists(source))
                continue;

            const QString installed = pathFor(options.root, entry.path);
            const QFileInfo installedInfo(installed);

            if (!installedInfo.isFile() || installedInfo.isSymLink()
                || installedInfo.size() != entry.size) {
                return setFailure(
                    QStringLiteral("Delta base does not match target manifest: %1")
                        .arg(entry.path));
            }

            QString hashError;
            if (sha256File(installed, &hashError) != entry.sha256
                || !hashError.isEmpty()) {
                return setFailure(
                    QStringLiteral("Delta base is incompatible at %1").arg(entry.path));
            }
        }
    } else {
        for (const QString &removed : manifest.removed)
            pathsToBackup.append(removed);
    }

#ifdef Q_OS_WIN
    if (window)
        window->setStatus(QStringLiteral("Backing up current installation…"));
#endif

    QList<BackupEntry> backup;
    QString backupError;

    if (!makeBackup(options.root, backupRoot, pathsToBackup, &backup, &backupError))
        return setFailure(backupError);

    QString updateError;
    int completed = 0;
    const int total = manifest.files.size();

#ifdef Q_OS_WIN
    if (window)
        window->setProgress(0, total, QStringLiteral("Installing update files…"));
#endif

    logMessage(QStringLiteral("Starting installation copy"));

    for (const ManifestFile &entry : manifest.files) {
        const QString source = pathFor(sourceRoot, entry.path);

        if (QFileInfo::exists(source)) {
            const QString destination = pathFor(options.root, entry.path);

            if (!copyFile(source, destination, &updateError)) {
                QString rollbackError;
                const bool rolledBack = rollback(options.root, backup, &rollbackError);

                return setFailure(rolledBack
                    ? updateError
                    : updateError + QStringLiteral("\nRollback also failed:\n") + rollbackError);
            }
        }

        ++completed;
#ifdef Q_OS_WIN
        if (window)
            window->setProgress(completed, total,
                                QStringLiteral("Installing update files…"));
#endif
    }

    for (const QString &removed : manifest.removed) {
        const QString destination = pathFor(options.root, removed);

        if (!removePath(destination, &updateError)) {
            QString rollbackError;
            const bool rolledBack = rollback(options.root, backup, &rollbackError);

            return setFailure(rolledBack
                ? updateError
                : updateError + QStringLiteral("\nRollback also failed:\n") + rollbackError);
        }
    }

    removeEmptyDirectories(options.root);
    logMessage(QStringLiteral("Installation copy completed"));

#ifdef Q_OS_WIN
    if (window)
        window->setProgress(0, total, QStringLiteral("Verifying installed files…"));
#endif

    logMessage(QStringLiteral("Verifying installed files"));

    if (!verifyInstalledTree(options.root, manifest, &updateError,
#ifdef Q_OS_WIN
                             window
#else
                             nullptr
#endif
                             )) {
        QString rollbackError;
        const bool rolledBack = rollback(options.root, backup, &rollbackError);

        return setFailure(rolledBack
            ? updateError
            : updateError + QStringLiteral("\nRollback also failed:\n") + rollbackError);
    }

    logMessage(QStringLiteral("Installed files verified successfully"));

    QString restartError;

    if (!restartApplication(options, &restartError)) {
        QString rollbackError;
        const bool rolledBack = rollback(options.root, backup, &rollbackError);

        return setFailure(rolledBack
            ? restartError
            : restartError + QStringLiteral("\nRollback also failed:\n") + rollbackError);
    }

    logMessage(QStringLiteral("Update completed successfully: %1").arg(manifest.version));
    return true;
}

} // namespace

int main(int argc, char *argv[]) {
#ifdef Q_OS_WIN
    QApplication application(argc, argv);
#else
    QCoreApplication application(argc, argv);
#endif

    QCoreApplication::setApplicationName(QStringLiteral("Velune"));
    Logger::instance().initialize();

    Options options;

    if (!parseOptions(application.arguments(), &options))
        return 2;

    MarkerGuard marker(options.marker);

    if (!marker.isValid())
        return 2;

#ifdef Q_OS_WIN
    ProgressWindow window;
    QString error;

    if (!performUpdate(options, &window, &error)) {
        logMessage(QStringLiteral("Update failed; displaying failure details"));
        window.showFailure(error.isEmpty()
            ? QStringLiteral("An unexpected update error occurred. See updater.log.")
            : error);
        logMessage(QStringLiteral("Failure window closed by user"));
        return 1;
    }

    window.finishSuccessfully();
    return 0;
#else
    QString error;

    if (!performUpdate(options, &error))
        return 1;

    return 0;
#endif
}

