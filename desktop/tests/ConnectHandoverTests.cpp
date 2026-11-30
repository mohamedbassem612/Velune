#include "services/Discovery.h"
#include "services/ConnectHost.h"
#include "services/MusicService.h"
#include <QDataStream>
#include <QFile>
#include <QTemporaryDir>
#include <QtTest>
using namespace velune;

// Real TLS/framing/session services, isolated data, and a controllable audio acknowledgement.
class HandoverEngine : public IPlaybackEngine {
  public:
    QUrl url;
    PlaybackRequest request = 0;
    qint64 pos = 0;
    bool playing = false, failLoad = false, acknowledge = true;
    int releases = 0, readyDelayMs = 0;
    float level = .75f, rate = 1;
    bool available() const override {
        return true;
    }
    void load(const QUrl &u, PlaybackRequest id) override {
        url = u;
        request = id;
        playing = false;
        QTimer::singleShot(readyDelayMs, this, [this, id] {
            if (id != request)
                return;
            if (failLoad)
                emit errorOccurred(id, "Fixture preparation failure");
            else
                emit mediaReady(id);
        });
    }
    void play() override {
        playing = true;
        emit stateChanged(request, PlaybackState::Playing);
    }
    void pause() override {
        playing = false;
        emit stateChanged(request, PlaybackState::Paused);
    }
    void release() override {
        ++releases;
        pause();
        if (acknowledge)
            confirm();
    }
    void confirm() {
        emit pauseConfirmed(request);
    }
    void resume() override {
        play();
    }
    void stop() override {
        pause();
    }
    void cancel() override {
        playing = false;
        url = QUrl();
        request = 0;
    }
    void seek(qint64 p) override {
        pos = p;
        emit positionChanged(request, p);
    }
    void setVolume(float v) override {
        level = v;
    }
    void setSpeed(float v) override {
        rate = v;
    }
    float volume() const override {
        return level;
    }
    qint64 position() const override {
        return pos;
    }
    qint64 duration() const override {
        return 180000;
    }
    bool seekable() const override {
        return true;
    }
    QUrl source() const override {
        return url;
    }
    PlaybackState state() const override {
        return playing ? PlaybackState::Playing : PlaybackState::Paused;
    }
};
struct PlaybackDevice {
    QTemporaryDir data;
    Library library{data.path()};
    ConnectClient client{&library};
    HandoverEngine *audio = new HandoverEngine;
    MusicService music{&library, &client, std::unique_ptr<IPlaybackEngine>(audio)};
    PlaybackDevice() {
        // Keep authentication/keyring restoration outside this isolated protocol test.
        QCoreApplication::removePostedEvents(music.findChild<EmbeddedSession *>(), QEvent::MetaCall);
    }
    void cache(const QList<Track> &tracks) {
        for (const auto &track : tracks) {
            QFile file(data.filePath(track.id + ".mp3"));
            if (!file.open(QIODevice::WriteOnly))
                qFatal("Cannot create fixture");
            file.write("Audio is supplied by the fake engine");
            file.close();
            library.registerMedia(track, file.fileName(), false);
        }
    }
};
class ConnectHandoverTests : public QObject {
    Q_OBJECT
    QList<Track> tracks() {
        QList<Track> result;
        for (auto id : {"abcdefghijk", "12345678901", "abcdefghij2"}) {
            Track t;
            t.id = id;
            t.title = id;
            t.duration = 180;
            result.append(t);
        }
        return result;
    }
  private slots:
    void likedLookupTracksSavedLibraryChanges() {
        QTemporaryDir localData, remoteData;
        QVERIFY(localData.isValid());
        QVERIFY(remoteData.isValid());
        const auto items = tracks();
        Library local(localData.path()), remote(remoteData.path());
        local.setLiked(items[0], true);
        local.importTracks({items[1]}, false);
        local.rememberTracks({items[2]}, true);
        QVERIFY(local.liked(items[0].id));
        QVERIFY(!local.liked(items[1].id));
        QVERIFY(local.liked(items[2].id));

        QVERIFY(remote.merge(local.snapshot()));
        remote.setLiked(items[0], false);
        remote.setLiked(items[1], true);
        QVERIFY(local.merge(remote.snapshot()));
        QVERIFY(!local.liked(items[0].id));
        QVERIFY(local.liked(items[1].id));

        Library reopened(localData.path());
        QVERIFY(!reopened.liked(items[0].id));
        QVERIFY(reopened.liked(items[1].id));
        QVERIFY(reopened.liked(items[2].id));
    }
    void discoveryOnlyNotifiesWhenDevicesChange() {
        Discovery discovery;
        QSignalSpy changes(&discovery, &Discovery::changed);
        auto name = [](const QByteArray &domain) {
            QByteArray encoded;
            for (const auto &label : domain.split('.')) {
                encoded.append(char(label.size()));
                encoded.append(label);
            }
            return encoded.append('\0');
        };
        const auto service = name("_velune-player._tcp.local");
        const auto instance = name("Test player._velune-player._tcp.local");
        const auto host = name("test-player.local");
        const QByteArray identity(64, 'a');
        const QByteArray txt = QByteArray(1, 67) + "id=" + identity + QByteArray(1, 10) + "protocol=4";
        auto header = [](char answers) {
            QByteArray packet(12, 0);
            packet[2] = char(0x84);
            packet[7] = answers;
            return packet;
        };
        auto record = [](QByteArray &packet, const QByteArray &owner, quint16 type, quint32 ttl,
                         const QByteArray &data) {
            QDataStream stream(&packet, QIODevice::Append);
            stream.writeRawData(owner.constData(), owner.size());
            stream << type << quint16(1) << ttl << quint16(data.size());
            stream.writeRawData(data.constData(), data.size());
        };
        auto unrelated = header(1);
        record(unrelated, name("printer.local"), 1, 120, QByteArray::fromHex("c0a80103"));
        discovery.ingest(unrelated);
        QCOMPARE(changes.size(), 0);

        auto peer = header(3);
        record(peer, service, 12, 120, instance);
        record(peer, instance, 33, 120, QByteArray::fromHex("000000003039") + host);
        record(peer, instance, 16, 120, txt);
        discovery.ingest(peer);
        QVERIFY(discovery.devices().isEmpty());
        QCOMPARE(changes.size(), 0);

        auto address = header(1);
        record(address, host, 1, 120, QByteArray::fromHex("c0a80102"));
        discovery.ingest(address);
        QCOMPARE(discovery.devices().size(), 1);
        QCOMPARE(discovery.devices().first().id, QString::fromLatin1(identity));
        QCOMPARE(discovery.devices().first().host, QString("192.168.1.2"));
        QCOMPARE(changes.size(), 1);
        for (int i = 0; i < 40; ++i) {
            discovery.ingest(peer);
            discovery.ingest(address);
            discovery.ingest(unrelated);
        }
        QCOMPARE(changes.size(), 1);

        auto goodbye = header(1);
        record(goodbye, service, 12, 0, instance);
        discovery.ingest(goodbye);
        QVERIFY(discovery.devices().isEmpty());
        QCOMPARE(changes.size(), 2);
    }
    void controllerTransfersFromPlayingLaptopToNewlyDiscoveredTv() {
        PlaybackDevice phone, laptop, tv;
        const auto songs = tracks();
        for (auto device : {&phone, &laptop, &tv})
            device->cache(songs);
        phone.music.play(songs, 1);
        phone.client.attach("127.0.0.1", laptop.client.listeningPort(), laptop.client.identity());
        QTRY_VERIFY(laptop.audio->playing && phone.client.connected() && !phone.audio->playing);
        const auto session = laptop.client.playback()["sessionId"].toString();
        QTRY_COMPARE(phone.client.playback()["rendererId"].toString(), laptop.client.identity());
        phone.music.seek(42000);
        QTRY_COMPARE(laptop.audio->pos, 42000);

        tv.music.play(songs, 0);
        QTRY_VERIFY(tv.audio->playing);
        QSignalSpy errors(&phone.client, &ConnectClient::error);
        auto selectTv = [&] {
            phone.client.attach("127.0.0.1", tv.client.listeningPort(), tv.client.identity());
        };
        selectTv();
        QTRY_VERIFY(!errors.isEmpty());
        QCOMPARE(phone.client.playback()["sessionId"].toString(), session);
        QVERIFY(laptop.audio->playing);
        tv.music.action("pause");
        QTRY_VERIFY(!tv.audio->playing);
        laptop.audio->acknowledge = false;
        selectTv();
        QTRY_VERIFY(laptop.audio->releases > 0);
        QVERIFY(!tv.audio->playing);
        laptop.audio->confirm();
        QTRY_VERIFY(tv.audio->playing && !laptop.audio->playing && !phone.audio->playing);
        for (auto device : {&phone, &laptop, &tv}) {
            QTRY_COMPARE(device->client.playback()["rendererId"].toString(), tv.client.identity());
            QCOMPARE(device->client.playback()["sessionId"].toString(), session);
        }
        QCOMPARE(tv.audio->pos, 42000);
    }
    void threeDevicesShareRendererTrackAndSeek() {
        PlaybackDevice coordinator, phone, computer;
        const auto songs = tracks();
        for (auto device : {&coordinator, &phone, &computer})
            device->cache(songs);
        phone.music.play(songs, 1);
        const auto port = coordinator.client.listeningPort();
        const auto id = coordinator.client.identity();
        phone.client.attach("127.0.0.1", port, id);
        QTRY_VERIFY_WITH_TIMEOUT(coordinator.client.rendersLocally() && coordinator.audio->playing, 6000);
        const auto session = coordinator.client.playback()["sessionId"].toString();

        computer.music.play(songs, 2);
        computer.client.attach("127.0.0.1", port, id, false);
        QTRY_VERIFY(computer.client.connected() && phone.client.peerInfo().size() == 2);
        QCOMPARE(computer.client.playback()["sessionId"].toString(), session);
        QCOMPARE(computer.client.playback()["index"].toInt(), 1);
        QVERIFY(!computer.audio->playing);

        computer.music.seek(56000);
        QTRY_COMPARE(phone.client.playback()["position"].toInt(), 56000);
        QCOMPARE(coordinator.audio->pos, 56000);
        phone.client.chooseOutput(computer.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(computer.client.rendersLocally() && computer.audio->playing, 6000);
        QVERIFY(!coordinator.audio->playing);
        QVERIFY(!phone.audio->playing);
        QCOMPARE(computer.audio->pos, 56000);
        QTRY_COMPARE(phone.client.playback()["rendererId"].toString(), computer.client.identity());

        coordinator.music.seek(93000);
        QTRY_COMPARE(phone.client.playback()["position"].toInt(), 93000);
        QCOMPARE(computer.audio->pos, 93000);
        phone.music.action("next");
        QTRY_COMPARE(coordinator.client.playback()["song"].toObject()["id"].toString(), songs[2].id);
        QTRY_COMPARE(phone.client.playback()["song"].toObject()["id"].toString(), songs[2].id);
        QCOMPARE(computer.music.playback()["song"].toObject()["id"].toString(), songs[2].id);
        phone.client.detach();
        QTRY_COMPARE(computer.client.peerInfo().size(), 1);
        QVERIFY(computer.audio->playing);
    }
    void meshPeersExchangeCachedAudioDirectlyAndReconnectAnInterruptedLink() {
        PlaybackDevice coordinator, first, second;
        const auto songs = tracks();
        for (auto device : {&coordinator, &first, &second})
            device->cache(songs);
        first.music.play(songs);
        first.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(coordinator.audio->playing, 6000);
        second.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity(), false);
        QTRY_VERIFY_WITH_TIMEOUT(first.client.meshPeers().contains(second.client.identity()), 8000);
        QTRY_VERIFY(second.client.meshPeers().contains(first.client.identity()));

        auto directRead = [](PlaybackDevice &reader, PlaybackDevice &provider, QString song) {
            QJsonObject result;
            bool done = false;
            reader.client.requestMedia(provider.client.identity(),
                {{"operation", "open"}, {"song", song}, {"position", 0}, {"length", -1}, {"cachedOnly", true}},
                [&](QJsonObject reply) { result = reply; done = true; });
            QTRY_VERIFY(done);
            QVERIFY(result["ok"].toBool());
            const auto handle = result["handle"].toString();
            done = false;
            reader.client.requestMedia(provider.client.identity(), {{"operation", "read"}, {"handle", handle}},
                [&](QJsonObject reply) { result = reply; done = true; });
            QTRY_VERIFY(done);
            QVERIFY(result["ok"].toBool());
            QCOMPARE(QByteArray::fromBase64(result["data"].toString().toLatin1()),
                     QByteArray("Audio is supplied by the fake engine"));
            done = false;
            reader.client.requestMedia(provider.client.identity(), {{"operation", "close"}, {"handle", handle}},
                [&](QJsonObject reply) { result = reply; done = true; });
            QTRY_VERIFY(done);
            QVERIFY(result["ok"].toBool());
        };
        // These bytes exist only on the providing member, never on the coordinator.
        auto unique = songs[0];
        unique.id = "mesh-only-1";
        first.cache({unique});
        QVERIFY(!QFileInfo::exists(coordinator.data.filePath(unique.id + ".mp3")));
        directRead(second, first, unique.id);
        unique.id = "mesh-only-2";
        second.cache({unique});
        directRead(first, second, unique.id);

        // Close just the incoming auxiliary connection; the main session stays intact.
        auto receiver = first.client.identity() < second.client.identity() ? &second : &first;
        auto sender = receiver == &first ? &second : &first;
        auto host = receiver->client.findChild<ConnectHost *>();
        QVERIFY(host);
        host->setMeshSession({}, {});
        QTRY_VERIFY(sender->client.meshPeers().isEmpty());
        QVERIFY(coordinator.audio->playing);
        host->setMeshSession(coordinator.client.playback()["sessionId"].toString(),
                             QJsonArray{QJsonObject{{"id", sender->client.identity()}}});
        QTRY_VERIFY_WITH_TIMEOUT(first.client.meshPeers().contains(second.client.identity()), 10000);
        QTRY_VERIFY(second.client.meshPeers().contains(first.client.identity()));
        directRead(first, second, unique.id);
        QVERIFY(coordinator.audio->playing);
        second.client.detach();
        QTRY_VERIFY(first.client.meshPeers().isEmpty());
        QVERIFY(coordinator.audio->playing);
    }
    void presenceFindsPlayingDeviceWithoutJoiningAndPullPreservesItsQueue() {
        PlaybackDevice source, observer;
        const auto songs = tracks();
        source.cache(songs);
        observer.cache(songs);
        source.library.setLiked(songs[0], true);
        source.music.play(songs, 1);
        source.music.seek(38000);
        observer.music.play(songs, 2);
        observer.music.action("pause");
        observer.client.probeDevices(QJsonArray{QJsonObject{{"id", source.client.identity()},
            {"host", "127.0.0.1"}, {"port", source.client.listeningPort()}}});
        QTRY_VERIFY_WITH_TIMEOUT(observer.client.devicePresence(source.client.identity())["playing"].toBool(), 6000);
        const auto presence = observer.client.devicePresence(source.client.identity());
        QVERIFY(presence["hasQueue"].toBool());
        QCOMPARE(presence["rendererId"].toString(), source.client.identity());
        QVERIFY(!observer.client.connected() && !source.client.connected());
        QVERIFY(!observer.library.liked(songs[0].id)); // Status does not trigger library exchange.
        QVERIFY(source.audio->playing && !observer.audio->playing);
        observer.client.attach("127.0.0.1", source.client.listeningPort(), source.client.identity(),
                               true, observer.client.identity(), true);
        QTRY_VERIFY_WITH_TIMEOUT(observer.audio->playing && observer.client.rendersLocally(), 6000);
        QVERIFY(!source.audio->playing);
        QCOMPARE(observer.client.playback()["index"].toInt(), 1); // Not observer's stale index 2.
        QCOMPARE(observer.audio->pos, 38000);
        QCOMPARE(source.client.playback()["rendererId"].toString(), observer.client.identity());
        QSignalSpy peerLoss(source.client.findChild<ConnectHost *>(), &ConnectHost::peerLost);
        observer.client.probeDevices({});
        QTest::qWait(50);
        QVERIFY(peerLoss.isEmpty()); // Closing the probe cannot cancel the primary audio channel.
        QVERIFY(observer.audio->playing);
    }
    void desktopCannotChangePhoneVolumeButPhoneCanChangeDesktopVolumeThroughCoordinator() {
        PlaybackDevice coordinator, phone, desktop;
        const auto songs = tracks();
        for (auto device : {&coordinator, &phone, &desktop})
            device->cache(songs);
        phone.music.play(songs);
        phone.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(coordinator.audio->playing, 6000);
        desktop.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity(), false);
        QTRY_VERIFY(desktop.client.connected());
        phone.client.chooseThisComputer();
        QTRY_VERIFY_WITH_TIMEOUT(phone.audio->playing && phone.client.rendersLocally(), 6000);
        auto frame = phone.client.playback();
        auto volume = frame["deviceVolume"].toObject();
        volume["remoteControllable"] = false;
        frame["deviceVolume"] = volume;
        phone.client.publishRendererState(frame); // The phone advertises its own receiver policy.
        QTRY_VERIFY(!desktop.client.canControlVolume() && !coordinator.client.canControlVolume());
        QSignalSpy rejected(&desktop.client, &ConnectClient::error);
        const auto phoneLevel = phone.audio->level;
        desktop.music.volume(15);
        coordinator.music.volume(25);
        QTRY_VERIFY(!rejected.isEmpty());
        QCOMPARE(phone.audio->level, phoneLevel);
        QVERIFY(phone.client.canControlVolume()); // Local phone controls remain allowed.
        phone.client.chooseOutput(desktop.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(desktop.audio->playing && desktop.client.rendersLocally(), 6000);
        QTRY_VERIFY(phone.client.canControlVolume());
        phone.client.command({{"name", "deviceVolume"}, {"operation", "set"}, {"value", 37}});
        QTRY_COMPARE(desktop.audio->level, .37f);
        QCOMPARE(phone.audio->level, phoneLevel);
    }
    void memberKeepsItsAdvertisedPortAndRoutesSelectionToTheSameSession() {
        PlaybackDevice tv, computer, phone;
        const auto songs = tracks();
        for (auto device : {&tv, &computer, &phone})
            device->cache(songs);
        const auto computerPort = computer.client.listeningPort();
        QVERIFY(computerPort > 0);
        computer.music.play(songs, 1);
        computer.client.attach("127.0.0.1", tv.client.listeningPort(), tv.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(tv.audio->playing && computer.client.connected(), 6000);
        QCOMPARE(computer.client.listeningPort(), computerPort);
        tv.music.seek(47000);
        QTRY_COMPARE(computer.client.playback()["position"].toInt(), 47000);
        const auto session = tv.client.playback()["sessionId"].toString();

        // Phone selects a member's advertised endpoint, with no local queue of its own.
        phone.client.attach("127.0.0.1", computerPort, computer.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(computer.audio->playing && phone.client.connected(), 6000);
        QVERIFY(!tv.audio->playing);
        QVERIFY(!phone.audio->playing);
        QCOMPARE(computer.audio->pos, 47000);
        QCOMPARE(phone.client.playback()["sessionId"].toString(), session);
        QCOMPARE(phone.client.playback()["index"].toInt(), 1);
        QCOMPARE(tv.client.playback()["rendererId"].toString(), computer.client.identity());
        QCOMPARE(computer.client.listeningPort(), computerPort);

        // Selecting an already joined member must transfer, never tear down the session.
        computer.client.attach("127.0.0.1", phone.client.listeningPort(), phone.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(phone.audio->playing, 6000);
        QVERIFY(!computer.audio->playing);
        QCOMPARE(phone.audio->pos, 47000);
        QCOMPARE(computer.client.playback()["sessionId"].toString(), session);
        tv.music.action("next");
        QTRY_COMPARE(phone.client.playback()["index"].toInt(), 2);
        QTRY_COMPARE(computer.client.playback()["index"].toInt(), 2);
        computer.client.detach();
        QCOMPARE(computer.client.listeningPort(), computerPort);
        QVERIFY(phone.audio->playing);
    }
    void redirectedPreparationFailureKeepsSourceAndRetriesWithoutReplacingQueue() {
        PlaybackDevice tv, computer, phone;
        const auto songs = tracks();
        for (auto device : {&tv, &computer, &phone})
            device->cache(songs);
        computer.music.play(songs, 1);
        computer.client.attach("127.0.0.1", tv.client.listeningPort(), tv.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(tv.audio->playing, 6000);
        const auto session = tv.client.playback()["sessionId"].toString();
        computer.audio->failLoad = true;
        QSignalSpy errors(&tv.client, &ConnectClient::error);
        phone.music.play(songs, 2); // Joining a populated session must preserve its queue/index.
        phone.client.attach("127.0.0.1", computer.client.listeningPort(), computer.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(!errors.isEmpty(), 6000);
        QVERIFY(tv.audio->playing);
        QVERIFY(!computer.audio->playing);
        QCOMPARE(tv.client.playback()["index"].toInt(), 1);
        QCOMPARE(tv.client.playback()["sessionId"].toString(), session);
        computer.audio->failLoad = false;
        phone.client.attach("127.0.0.1", computer.client.listeningPort(), computer.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(computer.audio->playing, 6000);
        QVERIFY(!tv.audio->playing);
        QCOMPARE(computer.client.playback()["index"].toInt(), 1);
    }
    void peerPreparationCanTakeLongerThanTheOldTwentyFourSecondDeadline() {
        PlaybackDevice coordinator, phone, computer;
        const auto songs = tracks();
        for (auto device : {&coordinator, &phone, &computer})
            device->cache(songs);
        phone.music.play(songs, 1);
        phone.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(coordinator.audio->playing, 6000);
        computer.client.attach("127.0.0.1", coordinator.client.listeningPort(), coordinator.client.identity(), false);
        QTRY_VERIFY(computer.client.connected());
        computer.audio->readyDelayMs = 26000;
        phone.client.chooseOutput(computer.client.identity());
        QTRY_VERIFY(!computer.audio->source().isEmpty());
        QVERIFY(coordinator.audio->playing); // Source continues throughout destination preparation.
        QTRY_VERIFY_WITH_TIMEOUT(computer.audio->playing, 32000);
        QVERIFY(!coordinator.audio->playing && !phone.audio->playing);
        QCOMPARE(computer.client.playback()["index"].toInt(), 1);
    }
    void cyclicSessionRoutesKeepTheUnreleasedLocalSourceAndItsListeningPorts() {
        PlaybackDevice first, second, source;
        const auto firstPort = first.client.listeningPort();
        const auto secondPort = second.client.listeningPort();
        auto a = first.client.findChild<ConnectHost *>();
        auto b = second.client.findChild<ConnectHost *>();
        QVERIFY(a && b);
        a->setCoordinator({{"id", second.client.identity()}, {"host", "127.0.0.1"}, {"port", secondPort}});
        b->setCoordinator({{"id", first.client.identity()}, {"host", "127.0.0.1"}, {"port", firstPort}});
        source.cache(tracks());
        source.music.play(tracks());
        QSignalSpy errors(&source.client, &ConnectClient::error);
        source.client.attach("127.0.0.1", firstPort, first.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(!errors.isEmpty(), 6000);
        QVERIFY(errors.last().first().toString().contains("cyclic"));
        QVERIFY(source.audio->playing);
        QCOMPARE(source.music.playback()["queue"].toArray().size(), 3);
        QVERIFY(!first.audio->playing && !second.audio->playing);
        QCOMPARE(first.client.listeningPort(), firstPort);
        QCOMPARE(second.client.listeningPort(), secondPort);
        source.client.detach();
    }
    void roundTripAndAndroidCommands() {
        PlaybackDevice host, source;
        auto songs = tracks();
        host.cache(songs);
        source.cache(songs);
        source.music.play(songs, 1);
        source.music.seek(42000);
        source.music.command({{"name", "speed"}, {"speed", 1.25}});
        source.music.command({{"name", "repeat"}, {"mode", 2}});
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(host.client.rendersLocally() && host.audio->playing, 6000);
        QVERIFY(!source.audio->playing);
        QTRY_COMPARE(source.client.playback()["rendererId"].toString(), host.client.identity());
        QCOMPARE(host.audio->pos, 42000);
        QCOMPARE(host.audio->rate, 1.25f);
        QCOMPARE(host.music.playback()["repeat"].toInt(), 2);
        QCOMPARE(host.music.playback()["index"].toInt(), 1);
        source.client.command({{"name", "shuffle"}, {"enabled", true}});
        const QJsonArray order{1, 0, 2};
        source.client.command({{"name", "order"}, {"order", order}}); // Android wire name.
        QTRY_COMPARE(host.music.playback()["order"].toArray(), order);
        source.client.command(
            {{"name", "sleepTimer"},
             {"timer", QJsonObject{{"id", "timer"}, {"remainingMs", -1}, {"endOfSong", true}}}});
        QTRY_COMPARE(host.music.playback()["sleepTimer"].toObject()["id"].toString(), QString("timer"));
        source.client.chooseThisComputer();
        QTRY_VERIFY_WITH_TIMEOUT(source.client.rendersLocally() && source.audio->playing, 6000);
        QVERIFY(!host.audio->playing);
        QCOMPARE(source.audio->pos, 42000);
        QCOMPARE(source.audio->rate, 1.25f);
        QCOMPARE(source.music.playback()["order"].toArray(), order);
        QVERIFY(source.music.playback()["sleepTimer"].toObject()["endOfSong"].toBool());
        source.music.action("next");
        QTRY_COMPARE(source.music.playback()["index"].toInt(), 0);
    }
    void waitsForReleaseAndIgnoresStaleAcknowledgement() {
        PlaybackDevice host, source;
        auto songs = tracks();
        host.cache(songs);
        source.cache(songs);
        source.audio->acknowledge = false;
        source.music.play(songs);
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_COMPARE_WITH_TIMEOUT(source.audio->releases, 1, 6000);
        QVERIFY(!host.audio->playing);
        QVERIFY(source.client.rendersLocally());
        emit source.audio->pauseConfirmed(source.audio->request + 100);
        QTest::qWait(50);
        QVERIFY(!host.audio->playing);
        source.audio->confirm();
        QTRY_VERIFY(host.audio->playing);
        QVERIFY(!source.audio->playing);
    }
    void transfersPeerAudioBeforeReleasingSource() {
        PlaybackDevice host, source;
        auto songs = tracks();
        source.cache(songs);
        source.music.play(songs);
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(host.client.rendersLocally() && host.audio->playing, 6000);
        QVERIFY(!source.audio->playing);
        QFile received(host.audio->source().toLocalFile());
        QVERIFY(received.open(QIODevice::ReadOnly));
        QCOMPARE(received.readAll(), QByteArray("Audio is supplied by the fake engine"));
        source.client.detach();
        QTRY_VERIFY(host.client.peerInfo().isEmpty());
        QVERIFY(host.audio->playing);
        QVERIFY(QFileInfo::exists(host.audio->source().toLocalFile()));
    }
    void releaseTimeoutStaysPausedAndCanRetry() {
        PlaybackDevice host, source;
        auto songs = tracks();
        host.cache(songs);
        source.cache(songs);
        source.audio->acknowledge = false;
        source.music.play(songs);
        QSignalSpy errors(&host.client, &ConnectClient::error);
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_COMPARE_WITH_TIMEOUT(source.audio->releases, 1, 6000);
        QTRY_VERIFY_WITH_TIMEOUT(!errors.isEmpty(), 10000);
        QVERIFY(!host.audio->playing);
        QVERIFY(!source.audio->playing);
        source.audio->confirm(); // Late acknowledgement cannot commit an aborted transfer.
        QTest::qWait(50);
        QVERIFY(!host.client.rendersLocally());
        source.audio->acknowledge = true;
        source.music.action("resume");
        QTRY_VERIFY(source.audio->playing);
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(host.audio->playing, 6000);
        QVERIFY(!source.audio->playing);
    }
    void pausedTransferAndControllerDisconnect() {
        PlaybackDevice host, source;
        auto songs = tracks();
        host.cache(songs);
        source.cache(songs);
        source.music.play(songs);
        source.music.seek(23000);
        source.music.action("pause");
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(host.client.rendersLocally(), 6000);
        QVERIFY(!host.audio->playing);
        QVERIFY(!source.audio->playing);
        QCOMPARE(host.audio->pos, 23000);
        QTRY_COMPARE(source.client.playback()["rendererId"].toString(), host.client.identity());
        source.music.action("resume");
        QTRY_VERIFY(host.audio->playing);
        source.client.detach();
        QTRY_VERIFY(host.client.peerInfo().isEmpty());
        QVERIFY(host.audio->playing);
        QVERIFY(!source.audio->playing);
        QCOMPARE(host.music.playback()["queue"].toArray().size(), 3);
    }
    void preparationFailureKeepsSourceAndCanRetry() {
        PlaybackDevice host, source;
        auto songs = tracks();
        host.cache(songs);
        source.cache(songs);
        host.audio->failLoad = true;
        QSignalSpy errors(&host.client, &ConnectClient::error);
        source.music.play(songs);
        QTRY_VERIFY(source.audio->playing);
        const auto originalRequest = source.audio->request;
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(!errors.isEmpty(), 6000);
        QVERIFY(source.audio->playing);
        QVERIFY(!host.audio->playing);
        QCOMPARE(source.audio->releases, 0);
        QCOMPARE(source.audio->request, originalRequest); // Joining must not reopen the source.
        host.audio->failLoad = false;
        source.client.attach("127.0.0.1", host.client.listeningPort(), host.client.identity());
        QTRY_VERIFY_WITH_TIMEOUT(host.audio->playing, 6000);
        QVERIFY(!source.audio->playing);
    }
};
QTEST_GUILESS_MAIN(ConnectHandoverTests)
#include "ConnectHandoverTests.moc"
