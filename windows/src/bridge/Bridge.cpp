#include "Bridge.h"
#include "FactoryDefaults.h"
#include "ReleaseUpdate.h"
#include "SettingsSchema.h"

#include <QBuffer>
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QFutureWatcher>
#include <QGuiApplication>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QJsonDocument>
#include <QNetworkProxy>
#include <QPalette>
#include <QSaveFile>
#include <QSslCertificate>
#include <QSslConfiguration>
#include <QSslError>
#include <QStandardPaths>
#include <QUuid>
#include <QtConcurrent>
#include <cmath>
#include <limits>

namespace {
Bridge *nativeOwner = nullptr;

void nativeCommand(const char *name, double value) {
    QString command = QString::fromUtf8(name);
    if (auto app = QCoreApplication::instance()) {
        QMetaObject::invokeMethod(
            app,
            [command, value] {
                if (nativeOwner)
                    nativeOwner->command(command, value);
            },
            Qt::QueuedConnection);
    }
}
} // namespace

Bridge::Bridge(QObject *parent) : QObject(parent), m_status(tr("Disconnected")) {
    m_updateNetwork.setProxyFactory(new ReleaseUpdate::SystemProxyFactory);
    m_cacheScan.setSingleShot(true);
    m_cacheScan.setInterval(250);
    connect(&m_cacheScan, &QTimer::timeout, this, &Bridge::refreshCacheUsage);
    m_cacheScan.start();

    m_smtcClock.setInterval(1000);
    connect(&m_smtcClock, &QTimer::timeout, this, [this] {
        if (m_online && playing() && setting("media/smtc", true).toBool())
            updateNative();
    });
    m_smtcClock.start();

    for (auto defaults = factoryDefaults(); auto key : defaults.keys()) {
        if (!m_settings.contains(key))
            m_settings.setValue(key, defaults.value(key).toVariant());
    }
    for (const auto &key : SettingsSchema::restartKeys())
        m_startupPreferences[key] = setting(key, SettingsSchema::descriptor(key).value("defaultValue"));

    if (!m_settings.value("preferences/lyrics/autoMatchMigration", false).toBool()) {
        m_settings.setValue("preferences/lyrics/online", true);
        m_settings.setValue("preferences/lyrics/autoMatch", true);
        m_settings.setValue("preferences/lyrics/autoMatchMigration", true);
    }
    if (!m_settings.contains("preferences/desktopLyrics/fontSize") &&
        m_settings.contains("preferences/lyricSize")) {
        m_settings.setValue("preferences/desktopLyrics/fontSize", m_settings.value("preferences/lyricSize"));
    }

    m_coverService = new CoverArtService(cachePath() + "/covers", this);
    m_publishedCover = new PublishedCoverArtProvider(this);
    m_publishedCoverDelay.setSingleShot(true);
    connect(&m_publishedCoverDelay, &QTimer::timeout, this, &Bridge::fetchPublishedCover);
    m_coverService->progress = [this](QString id, QVariantMap state) {
        m_coverStates[id] = state;
        emit coverProvidersChanged();
        m_cacheScan.start();
    };
    m_coverSearchService = new CoverArtService(cachePath() + "/covers", this);
    m_coverTestService = new CoverArtService(
        m_coverTestDirectory.isValid() ? m_coverTestDirectory.path() : cachePath() + "/cover-tests", this);
    m_coverTestService->setBudget(32);
    m_coverTestService->progress = [this](QString id, QVariantMap state) {
        m_coverTestStates[id] = state;
        emit coverProvidersChanged();
    };
    m_coverRetry.setSingleShot(true);
    connect(&m_coverRetry, &QTimer::timeout, this, [this] {
        m_coverRequestKey.clear();
        enhanceCover(true);
    });
    m_favoriteHoldTimer.setSingleShot(true);
    connect(&m_favoriteHoldTimer, &QTimer::timeout, this, [this] {
        if (m_favoriteHold.isValid()) {
            m_favoriteHold.invalidate();
            emit changed();
        }
    });

    // LAN discovery and phone traffic must bypass HTTP/SOCKS proxies.
    m_socket.setProxy(QNetworkProxy::NoProxy);
    m_mdns.setProxy(QNetworkProxy::NoProxy);
    // Portable Schannel/Android 11 autonegotiation failed in a real connection.
    // TLS 1.2 retains certificate/SAS verification and the platform cipher policy.
    auto linkTls = m_socket.sslConfiguration();
    linkTls.setProtocol(QSsl::TlsV1_2);
    m_socket.setSslConfiguration(linkTls);

    if (!m_settings.contains("identity/clientId"))
        m_settings.setValue("identity/clientId", QUuid::createUuid().toString(QUuid::WithoutBraces));

    m_lyricProviders = new LyricProviders(&m_network, this);
    m_lyricProviders->changed = [this] { emit lyricProvidersChanged(); };
    connect(this, &Bridge::settingsChanged, this, [this] { emit lyricProvidersChanged(); });

    m_socket.setMaxAllowedIncomingMessageSize(4 * 1024 * 1024);
    m_socket.setMaxAllowedIncomingFrameSize(4 * 1024 * 1024);

    connect(&m_socket, &QWebSocket::sslErrors, this, [this](const QList<QSslError> &errors) {
        const auto cert = m_socket.sslConfiguration().peerCertificate();
        const auto actual = QString::fromLatin1(cert.digest(QCryptographicHash::Sha256).toHex());
        if (cert.isNull()) {
            m_manual = true;
            m_socket.abort();
            return;
        }
        // Only the certificate on this connection gets temporary trust; credentials remain pinned.
        QList<QSslError> allowed;
        for (const auto &e : errors) {
            if (e.error() == QSslError::SelfSignedCertificate || e.error() == QSslError::HostNameMismatch ||
                e.error() == QSslError::UnableToGetLocalIssuerCertificate ||
                e.error() == QSslError::CertificateUntrusted) {
                allowed << e;
            } else {
                m_manual = true;
                setStatus(tr("Certificate rejected"));
                m_socket.abort();
                return;
            }
        }
        m_observedPin = actual;
        m_socket.ignoreSslErrors(allowed);
    });

    connect(&m_socket, &QWebSocket::connected, this, [this] {
        const auto cert = m_socket.sslConfiguration().peerCertificate();
        m_observedPin = QString::fromLatin1(cert.digest(QCryptographicHash::Sha256).toHex());
        if (cert.isNull()) {
            disconnectDevice();
            return;
        }
        m_backoff = 0;
        m_peerFeatures.clear();
        m_artworkRetryAttempts = 0;
        m_lastPong.start();
        m_heartbeat.start(15000);
        if (!m_pin.isEmpty() && m_observedPin == m_pin && !token().isEmpty()) {
            m_authSent = true;
            setStatus(tr("Authenticating"));
            send("auth", {{"clientId", m_settings.value("identity/clientId").toString()},
                          {"token", QString::fromUtf8(token())}});
        } else {
            if (!m_pin.isEmpty() && m_observedPin != m_pin)
                emit notification(tr("Device certificate changed. Compare the code on your phone again."));
            beginPairing();
        }
    });

    connect(&m_socket, &QWebSocket::textMessageReceived, this, &Bridge::receive);
    connect(&m_socket, &QWebSocket::disconnected, this, [this] {
        m_online = false;
        m_authSent = false;
        m_artworkRetry.stop();
        m_heartbeat.stop();
        if (m_pairing)
            m_manual = true;
        clearPairing();
        m_pending.clear();
        m_volumeRequest.clear();
        m_volumeQueued = false;
        emit changed();
        updateNative();
        if (!m_manual) {
            setStatus(tr("Reconnecting"));
            retry();
        }
    });
    connect(&m_socket, &QWebSocket::errorOccurred, this, [this](QAbstractSocket::SocketError) {
        setStatus(tr("Connection failed: %1").arg(m_socket.errorString()));
        if (!m_manual)
            retry();
    });

    m_pairTimeout.setSingleShot(true);
    connect(&m_pairTimeout, &QTimer::timeout, this, [this] {
        if (m_pairing) {
            cancelPairing();
            setStatus(tr("Pairing expired"));
        }
    });

    connect(&m_progress, &QTimer::timeout, this, [this] {
        emit progressChanged();
        updateLyricClock();
    });
    m_progress.start(250);

    m_artworkRetry.setSingleShot(true);
    connect(&m_artworkRetry, &QTimer::timeout, this, [this] {
        if (!m_online || !m_peerFeatures.contains("get_snapshot") || !m_artwork.isEmpty() ||
            title().isEmpty())
            return;
        send("get_snapshot");
        ++m_artworkRetryAttempts;
        const int delays[] = {800, 1800, 4000, 8000};
        if (m_artworkRetryAttempts < 4)
            m_artworkRetry.start(delays[m_artworkRetryAttempts]);
    });

    m_lyricClock.setTimerType(Qt::PreciseTimer);
    m_lyricClock.setInterval(16);
    connect(&m_lyricClock, &QTimer::timeout, this, [this] { updateLyricClock(); });
    connect(this, &Bridge::changed, this, &Bridge::updateLyricClock);
    connect(this, &Bridge::settingsChanged, this, &Bridge::updateLyricClock);

    connect(&m_heartbeat, &QTimer::timeout, this, [this] {
        if (m_lastPong.elapsed() > 45000) {
            m_socket.abort();
            return;
        }
        send("ping");
        const auto now = QDateTime::currentMSecsSinceEpoch();
        for (auto i = m_pending.begin(); i != m_pending.end();) {
            if (now - i.value() > 8000) {
                if (i.key() == m_volumeRequest) {
                    m_volumeRequest.clear();
                    m_volumeQueued = false;
                    emit changed();
                }
                if (i.key() == m_favoriteRequest) {
                    m_favoriteRequest.clear();
                    m_favoriteHold.invalidate();
                    m_favoriteHoldTimer.stop();
                    m_media["favorite"] = m_favoritePrevious;
                    m_media["favoriteKnown"] = m_favoritePreviousKnown;
                    emit changed();
                }
                if (i.key() == m_seekRequest) {
                    m_seekRequest.clear();
                    m_seekHold.invalidate();
                }
                emit commandFinished(i.key(), false, "timeout");
                emit notification(tr("Command timed out"));
                i = m_pending.erase(i);
            } else {
                ++i;
            }
        }
    });

    m_retry.setSingleShot(true);
    connect(&m_retry, &QTimer::timeout, this, [this] {
        if (!m_manual && setting("connection/autoReconnect", true).toBool())
            m_socket.open(QUrl(m_url));
    });

    connect(&m_mdns, &QUdpSocket::readyRead, this, [this] {
        while (m_mdns.hasPendingDatagrams()) {
            QByteArray data(int(m_mdns.pendingDatagramSize()), 0);
            m_mdns.readDatagram(data.data(), data.size());
            if (data.size() < 12)
                continue;
            auto word = [&](int at) -> quint16 {
                return at >= 0 && at + 1 < data.size() ? (quint8(data[at]) << 8) | quint8(data[at + 1]) : 0;
            };
            std::function<QString(int &, int)> name = [&](int &at, int depth) -> QString {
                if (depth > 20)
                    return {};
                QStringList parts;
                int labels = 0;
                while (at < data.size() && ++labels < 128) {
                    int length = quint8(data[at++]);
                    if (!length)
                        return parts.join('.');
                    if ((length & 0xc0) == 0xc0) {
                        if (at >= data.size())
                            return {};
                        int pointer = ((length & 0x3f) << 8) | quint8(data[at++]);
                        auto suffix = name(pointer, depth + 1);
                        if (suffix.isEmpty())
                            return {};
                        parts << suffix;
                        return parts.join('.');
                    }
                    if (length > 63 || at + length > data.size())
                        return {};
                    parts << QString::fromUtf8(data.mid(at, length));
                    at += length;
                }
                return {};
            };
            int at = 12;
            bool bad = false;
            for (int i = 0; i < word(4); ++i) {
                name(at, 0);
                if (at + 4 > data.size()) {
                    bad = true;
                    break;
                }
                at += 4;
            }
            if (bad)
                continue;
            auto &hosts = m_hosts;
            auto &services = m_services;
            if (hosts.size() > 512)
                hosts.clear();
            if (services.size() > 512)
                services.clear();
            if (m_discoveryInfo.size() > 512)
                m_discoveryInfo.clear();
            int count = word(6) + word(8) + word(10);
            for (int i = 0; i < count && i < 512; ++i) {
                auto displayOwner = name(at, 0);
                auto owner = displayOwner.toLower();
                if (at + 10 > data.size())
                    break;
                int type = word(at);
                int len = word(at + 8);
                at += 10;
                if (at + len > data.size())
                    break;
                int next = at + len;
                if (type == 1 && len == 4) {
                    hosts[owner] = QString("%1.%2.%3.%4")
                                       .arg(quint8(data[at]))
                                       .arg(quint8(data[at + 1]))
                                       .arg(quint8(data[at + 2]))
                                       .arg(quint8(data[at + 3]));
                }
                if (type == 16 && owner.endsWith("._droidmedialink._tcp.local")) {
                    QVariantMap info;
                    int cursor = at;
                    while (cursor < next) {
                        int size = quint8(data[cursor++]);
                        if (cursor + size > next)
                            break;
                        auto field = data.mid(cursor, size);
                        cursor += size;
                        int eq = field.indexOf('=');
                        if (eq > 0)
                            info[QString::fromUtf8(field.left(eq))] = QString::fromUtf8(field.mid(eq + 1));
                    }
                    m_discoveryInfo[owner] = info;
                }
                if (type == 33 && len >= 7 && owner.endsWith("._droidmedialink._tcp.local")) {
                    int port = word(at + 4);
                    int cursor = at + 6;
                    QString host = name(cursor, 0).toLower();
                    if (!host.isEmpty() && port > 0) {
                        services[owner] = {host, port};
                        if (!m_discoveryInfo[owner].contains("name")) {
                            m_discoveryInfo[owner]["name"] = displayOwner.section(
                                "._droidmedialink", 0, 0, QString::SectionCaseInsensitiveSeps);
                        }
                    }
                }
                at = next;
            }
            refreshDevices();
        }
    });

    refreshDevices();
    const auto saved = m_settings.value("connection/url").toString();
    if (!saved.isEmpty() && setting("connection/autoReconnect", true).toBool()) {
        QTimer::singleShot(0, this, &Bridge::discover);
        QTimer::singleShot(800, this,
                           [this] { connectDevice(m_settings.value("connection/url").toString()); });
    }
}

Bridge::~Bridge() {
    m_coverService->cancel();
    m_coverTestService->cancel();
    ++m_publishedCoverGeneration;
    if (m_publishedCover)
        m_publishedCover->cancel();
    cancelLyricRequest();
    if (m_lyricProviders) {
        m_lyricProviders->changed = {};
        delete m_lyricProviders;
        m_lyricProviders = nullptr;
    }
    if (nativeOwner == this) {
        nativeOwner = nullptr;
        using Shutdown = void (*)();
        if (auto shutdown = reinterpret_cast<Shutdown>(m_native.resolve("dml_smtc_shutdown")))
            shutdown();
    }
}

QStringList Bridge::commands() const {
    QStringList list;
    for (const auto &v : m_media.value("commands").toArray())
        list << v.toString();
    return list;
}

qint64 Bridge::position() const {
    qint64 value = m_position;
    if (playing() && m_anchor.isValid())
        value += qint64(m_anchor.elapsed() * qBound(-16., m_media.value("speed").toDouble(1), 16.));
    return qBound<qint64>(0, value, duration() > 0 ? duration() : std::numeric_limits<qint64>::max());
}

void Bridge::command(QString name, double value) {
    if (!QStringList{"play", "pause", "toggle", "next", "previous", "seek", "volume", "favorite"}.contains(
            name))
        return;
    if (!m_online || m_pending.size() >= 64)
        return;
    if (name == "volume" && !m_volumeRequest.isEmpty()) {
        if (std::isfinite(value)) {
            m_volumeTarget = qBound(0., value, 1.);
            m_volumeQueued = true;
            emit changed();
        }
        return;
    }
    if (name == "favorite" && favoritePending())
        return;
    static QElapsedTimer limit;
    static int burst = 0;
    if (!limit.isValid() || limit.elapsed() > 1000) {
        limit.restart();
        burst = 0;
    }
    if (++burst > 20)
        return;
    QString capability = name == "toggle" ? (playing() ? "pause" : "play") : name;
    if (!commands().contains(capability) && !commands().contains(name)) {
        emit notification(tr("Command unavailable"));
        return;
    }
    if (!std::isfinite(value) || (name == "favorite" && value != 0 && value != 1))
        return;
    const auto id = QUuid::createUuid().toString(QUuid::WithoutBraces);
    QJsonObject p{{"requestId", id}, {"command", name}, {"value", value}};
    if (name == "seek") {
        value = qBound(0., value, double(duration()));
        p["positionMs"] = value;
        p["value"] = value;
        m_seekPrevious = position();
        m_seekTarget = qRound64(value);
        m_seekTrackKey = title() + "|" + artist() + "|" + album();
        m_seekRequest = id;
        m_seekHold.start();
        m_position = m_seekTarget;
        m_anchor.restart();
        emit progressChanged();
        updateLyricClock();
        updateNative();
    }
    if (name == "volume")
        p["volume"] = qBound(0., value, 1.);
    if (name == "favorite") {
        p["sessionId"] = m_media.value("sessionId");
        p["title"] = title();
        p["artist"] = artist();
        p["album"] = album();
        m_favoritePrevious = favorited();
        m_favoritePreviousKnown = favoriteKnown();
        m_favoriteTarget = (value == 1.0);
        m_favoriteTrackKey = title() + "|" + artist() + "|" + album();
        m_favoriteRequest = id;
        m_favoriteHold.start();
        m_favoriteHoldTimer.start(1500);
        m_media["favorite"] = m_favoriteTarget;
        m_media["favoriteKnown"] = true;
        emit changed();
    }
    if (name == "volume") {
        m_volumeRequest = id;
        m_volumeTarget = qBound(0., value, 1.);
        emit changed();
    }
    m_pending[id] = QDateTime::currentMSecsSinceEpoch();
    send("command_request", p);
}

void Bridge::applyMedia(QJsonObject media) {
    if (m_dragging) {
        if (media.contains("positionMs"))
            m_dragReceipt.restart();
        for (auto it = media.begin(); it != media.end(); ++it)
            m_deferredMedia[it.key()] = it.value();
        return;
    }
    const auto oldLyricKey = lyricKey();
    const auto old = title() + "|" + artist() + "|" + album();
    const auto incomingTrack = media.value("title").toString(title()) + "|" +
                               media.value("artist").toString(artist()) + "|" +
                               media.value("album").toString(album());
    if (m_favoriteHold.isValid()) {
        if (incomingTrack != m_favoriteTrackKey || m_favoriteHold.elapsed() >= 1500) {
            m_favoriteHold.invalidate();
            m_favoriteHoldTimer.stop();
            if (incomingTrack != m_favoriteTrackKey)
                m_favoriteRequest.clear();
        } else if (media.contains("favorite")) {
            const bool confirmed = media.value("favoriteKnown").toBool() &&
                                   media.value("favorite").toBool() == m_favoriteTarget;
            if (confirmed) {
                m_favoriteHold.invalidate();
                m_favoriteHoldTimer.stop();
            } else {
                media["favorite"] = m_favoriteTarget;
                media["favoriteKnown"] = true;
            }
        }
    }
    bool suppressPosition = false;
    if (m_seekHold.isValid()) {
        if (incomingTrack != m_seekTrackKey || m_seekHold.elapsed() >= 1200) {
            m_seekHold.invalidate();
            if (incomingTrack != m_seekTrackKey)
                m_seekRequest.clear();
        } else if (media.contains("positionMs")) {
            const qint64 incomingPos = qMax<qint64>(0, media.value("positionMs").toInteger());
            const qint64 expectedPos = position();
            const qint64 tolerance = qBound(qint64(400), qAbs(m_seekTarget - m_seekPrevious) / 2, qint64(2500));
            if (qAbs(incomingPos - expectedPos) <= tolerance) {
                m_seekHold.invalidate();
            } else {
                suppressPosition = true;
            }
        }
    }
    const auto previousSession = m_media.value("sessionId");
    m_position = position();
    for (auto it = media.begin(); it != media.end(); ++it) {
        if (suppressPosition && it.key() == "positionMs")
            continue;
        m_media[it.key()] = it.value();
    }
    if (media.contains("positionMs") && !suppressPosition)
        m_position = qMax<qint64>(0, media.value("positionMs").toInteger());
    m_anchor.restart();
    if (previousSession != m_media.value("sessionId")) {
        m_publishedCoverActive = false;
        m_phonePixels = {};
        m_receivedArtworkDigest.clear();
    }
    auto clearArtwork = [this] {
        m_receivedArtworkDigest.clear();
        m_publishedCoverActive = false;
        m_nativeArtwork.clear();
        if (!m_phoneNativeArtwork.isEmpty())
            QFile::remove(QUrl(m_phoneNativeArtwork).toLocalFile());
        m_phoneNativeArtwork.clear();
        const auto previous = QUrl(m_phoneArtwork).toLocalFile();
        if (!previous.isEmpty())
            QFile::remove(previous);
        m_phoneArtwork.clear();
        m_phoneArtworkDigest.clear();
        m_phonePixels = {};
        m_enhancedPixels = {};
        m_artwork.clear();
        m_artworkDigest.clear();
        m_coverPalette = {};
        m_artworkAccent = "#9bc3c6";
    };
    if (old != title() + "|" + artist() + "|" + album()) {
        cancelCoverSearch();
        m_manualCoverIdentity.clear();
        ++m_publishedCoverGeneration;
        m_publishedCover->cancel();
        m_publishedCoverDelay.stop();
        m_publishedCoverKey.clear();
        clearArtwork();
        m_coverRetry.stop();
        m_coverRetryKey.clear();
        m_coverAttempts = 0;
        m_coverStates.clear();
        m_coverTestStates.clear();
        m_coverSource.clear();
        m_coverTestService->cancel();
        emit coverProvidersChanged();
        m_coverRequestKey.clear();
        m_coverService->cancel();
        m_pendingCover = {};
    }
    if (media.contains("artwork")) {
        const auto bytes = QByteArray::fromBase64(media.value("artwork").toString().toLatin1());
        const auto digest = QCryptographicHash::hash(bytes, QCryptographicHash::Sha256);
        // A media-state callback often repeats the same cover. Preserve its URL and
        // decoded texture so pause/progress updates do not trigger a crossfade/reload.
        if (m_phoneArtwork.isEmpty() || m_fromPublishedCover || digest != m_receivedArtworkDigest) {
            if (!m_fromPublishedCover)
                m_receivedArtworkDigest = digest;
            QImage image;
            QBuffer buffer;
            buffer.setData(bytes);
            buffer.open(QIODevice::ReadOnly);
            QImageReader reader(&buffer);
            const auto size = reader.size();
            if (bytes.size() <= 2 * 1024 * 1024 && size.isValid() && size.width() <= 4096 &&
                size.height() <= 4096 && qint64(size.width()) * size.height() <= 16777216 &&
                !(image = reader.read()).isNull() &&
                (!m_fromPublishedCover || m_phonePixels.isEmpty() ||
                 qMin(size.width(), size.height()) > qMin(m_phonePixels.width(), m_phonePixels.height())) &&
                !(m_publishedCoverActive && !m_fromPublishedCover &&
                  qMin(size.width(), size.height()) < qMin(m_phonePixels.width(), m_phonePixels.height()))) {
                if (m_enhancedPixels.isEmpty() && (!m_fromPublishedCover || m_phoneArtwork.isEmpty())) {
                    m_coverPalette = CoverPalette::fromImage(image);
                    m_artworkAccent = m_coverPalette.primary.name();
                }
                m_phonePixels = image.size();
                m_publishedCoverActive = m_fromPublishedCover;
                const auto path = cachePath() + "/phone-current.img";
                QSaveFile original(path);
                if (original.open(QIODevice::WriteOnly) && original.write(bytes) == bytes.size() &&
                    original.commit()) {
                    const auto nativePath = cachePath() + "/phone-native.jpg";
                    QSaveFile nativeImage(nativePath);
                    if (nativeImage.open(QIODevice::WriteOnly) &&
                        image
                            .scaled(qMin(512, image.width()), qMin(512, image.height()), Qt::KeepAspectRatio,
                                    Qt::SmoothTransformation)
                            .save(&nativeImage, "JPEG", 90) &&
                        nativeImage.commit()) {
                        m_phoneNativeArtwork = QUrl::fromLocalFile(nativePath).toString();
                    } else {
                        m_phoneNativeArtwork.clear();
                    }
                    const auto previous = QUrl(m_phoneArtwork).toLocalFile();
                    m_phoneArtworkDigest = digest;
                    m_phoneArtwork = QUrl::fromLocalFile(path).toString() +
                                     "?v=" + QString::fromLatin1(digest.toHex().left(16));
                    if (previous != path && !previous.isEmpty())
                        QFile::remove(previous);
                    emit coverProvidersChanged();
                    // Repeated snapshots must never replace an enhanced texture with a thumbnail.
                    if (m_manualCoverIdentity.isEmpty() &&
                        (m_coverRequestKey.isEmpty() || m_artwork == m_phoneArtwork || m_artwork.isEmpty() ||
                         !m_artwork.contains("/covers/") ||
                         (!m_enhancedPixels.isEmpty() &&
                          qMin(m_phonePixels.width(), m_phonePixels.height()) >=
                              qMin(m_enhancedPixels.width(), m_enhancedPixels.height())))) {
                        m_enhancedPixels = {};
                        m_nativeArtwork = m_phoneNativeArtwork;
                        m_artworkDigest = digest;
                        m_artwork = m_phoneArtwork;
                    }
                }
            } else if (!m_fromPublishedCover && !m_publishedCoverActive && m_enhancedPixels.isEmpty()) {
                clearArtwork();
            }
        }
    }
    if (old != title() + "|" + artist() + "|" + album()) {
        if (!media.contains("artwork"))
            clearArtwork();
    }
    if (old != title() + "|" + artist() + "|" + album() || previousSession != m_media.value("sessionId")) {
        m_artworkRetry.stop();
        m_artworkRetryAttempts = 0;
    }
    if (!m_artwork.isEmpty()) {
        m_artworkRetry.stop();
        m_artworkRetryAttempts = 0;
    } else if (m_online && m_peerFeatures.contains("get_snapshot") && !title().isEmpty() &&
               m_artworkRetryAttempts < 4 && !m_artworkRetry.isActive()) {
        const int delays[] = {800, 1800, 4000, 8000};
        m_artworkRetry.start(delays[m_artworkRetryAttempts]);
    }

    bool phoneLyricsChanged = false;
    if (media.contains("phoneLyrics")) {
        const auto text = media.value("phoneLyrics").toString();
        if (text.toUtf8().size() <= 65536) {
            phoneLyricsChanged = m_embeddedKey != lyricKey() || text != m_embeddedLyrics ||
                                 m_embeddedTranslation != media.value("phoneTranslation").toString();
            m_embeddedTranslation = media.value("phoneTranslation").toString();
            if (m_embeddedTranslation.toUtf8().size() + text.toUtf8().size() > 65536)
                m_embeddedTranslation.clear();
            m_embeddedLyrics = text;
            m_embeddedKey = lyricKey();
        }
    } else if (oldLyricKey != lyricKey()) {
        phoneLyricsChanged = !m_embeddedLyrics.isEmpty();
        m_embeddedLyrics.clear();
        m_embeddedTranslation.clear();
        m_embeddedKey.clear();
    }

    if (m_lyricKey != lyricKey()) {
        ++m_searchGeneration;
        if (m_lyricSearchReply)
            m_lyricSearchReply->abort();
        m_lyricResults.clear();
        emit lyricResultsChanged();
        fetchLyrics();
    } else if (phoneLyricsChanged && phoneLyricsEnabled()) {
        if (!m_settings.contains("lyrics/bindings/" + lyricIdentity()))
            fetchLyrics();
        else {
            cancelLyricRequest();
            supplementCurrentLyrics();
        }
    }
    if (phoneLyricsChanged)
        emit lyricProvidersChanged();
    if (!m_fromPublishedCover)
        schedulePublishedCover();
    enhanceCover();
    applyTheme();
    emit changed();
    emit progressChanged();
    updateNative();
}

QString Bridge::cachePath() const {
    const auto args = QCoreApplication::arguments();
    const auto profile = args.indexOf("--test-profile");
    auto path = profile >= 0 && profile + 1 < args.size()
                    ? QDir(args[profile + 1]).absoluteFilePath("cache")
                    : (m_settings.value("preferences/cache/directory").toString().isEmpty()
                           ? QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
                           : QDir(m_settings.value("preferences/cache/directory").toString())
                                 .absoluteFilePath("DroidMediaLink-cache"));
    QDir().mkpath(path);
    return path;
}

bool Bridge::initializeNative(quintptr hwnd) {
    m_native.setFileName(QCoreApplication::applicationDirPath() + "/WindowsNative.dll");
    using Init = int (*)(void *, void (*)(const char *, double));
    auto init = reinterpret_cast<Init>(m_native.resolve("dml_smtc_init"));
    m_nativeUpdate = reinterpret_cast<NativeUpdate>(m_native.resolve("dml_smtc_update"));
    if (!init || !m_nativeUpdate) {
        emit notification(tr("System media bridge unavailable"));
        return false;
    }
    nativeOwner = this;
    if (init(reinterpret_cast<void *>(hwnd), nativeCommand) != 1) {
        emit notification(tr("System media controls unavailable"));
        m_nativeUpdate = nullptr;
        return false;
    }
    updateNative();
    return true;
}

void Bridge::updateNative() {
    if (!m_nativeUpdate)
        return;
    auto media = m_media;
    media.remove("phoneLyrics");
    media.remove("phoneTranslation");
    media.remove("artworkUri");
    media["online"] = m_online && setting("media/smtc", true).toBool();
    media["positionMs"] = position();
    media["artwork"] =
        QDir::toNativeSeparators(QUrl(m_nativeArtwork.isEmpty() ? m_artwork : m_nativeArtwork).toLocalFile());
    media["artworkRevision"] = QString::fromLatin1(m_artworkDigest.toHex());
    const auto json = QJsonDocument(media).toJson(QJsonDocument::Compact);
    const auto previous = m_nativeStatus;
    m_nativeStatus = m_nativeUpdate(json.constData());
    if (m_nativeStatus != 0 && m_nativeStatus != previous)
        qWarning() << "SMTC update failed, HRESULT:" << Qt::hex << quint32(m_nativeStatus);
}

void Bridge::setUiVisible(bool visible) {
    m_uiVisible = visible;
    if (visible)
        m_progress.start(250);
    else
        m_progress.stop();
    updateLyricClock();
}

void Bridge::applyTheme() {
    const auto source = setting("theme/source", "auto").toString();
    QString brand = setting("theme/brand", m_media.value("packageName").toString()).toString().toLower();
    QColor color(m_artwork.isEmpty() ? "#9bc3c6" : m_artworkAccent);
    auto brandColor = [&]() -> QColor {
        if (brand.contains("spotify"))
            return QColor("#9ac8ab");
        if (brand.contains("netease"))
            return QColor("#c69b9e");
        if (brand.contains("qqmusic") || brand.contains("tencent"))
            return QColor("#9bc9bc");
        if (brand.contains("kugou"))
            return QColor("#9db9d2");
        if (brand.contains("youtube"))
            return QColor("#cba6a1");
        if (brand.contains("apple"))
            return QColor("#c6a4ba");
        return QColor("#9bc3c6");
    };
    if (source == "system")
        color = QGuiApplication::palette().color(QPalette::Highlight);
    else if (source == "brand" || (source == "auto" && m_artwork.isEmpty()))
        color = brandColor();
    const auto controlTone = setting("theme/controlTone", "auto").toString();
    if (controlTone == "light") {
        color.setHslF(color.hslHueF(), qBound(.30, color.hslSaturationF(), .62), .80);
    } else if (controlTone == "dark" && setting("light", false).toBool()) {
        color.setHslF(color.hslHueF(), qBound(.18, color.hslSaturationF(), .45), .52);
    } else {
        color.setHslF(color.hslHueF(), qBound(.12, color.hslSaturationF(), .35), .68);
    }
    m_accent = color.name();
}

void Bridge::setDragging(bool dragging) {
    if (m_dragging == dragging)
        return;
    m_dragging = dragging;
    if (dragging) {
        m_progress.stop();
        m_lyricClock.stop();
    } else {
        if (!m_deferredMedia.isEmpty()) {
            auto latest = m_deferredMedia;
            m_deferredMedia = {};
            if (m_dragReceipt.isValid() && latest.contains("positionMs") &&
                latest.value("state").toString(m_media.value("state").toString()) == "playing") {
                latest["positionMs"] =
                    latest.value("positionMs").toInteger() +
                    qint64(m_dragReceipt.elapsed() *
                           latest.value("speed").toDouble(m_media.value("speed").toDouble(1)));
            }
            m_dragReceipt.invalidate();
            applyMedia(latest);
        }
        if (!m_pendingCover.path.isEmpty()) {
            auto cover = m_pendingCover;
            m_pendingCover = {};
            applyEnhancedCover(cover);
        }
        setUiVisible(m_uiVisible);
        emit progressChanged();
        updateLyricClock();
    }
}

void Bridge::refreshCacheUsage() {
    if (m_cacheScanning) {
        m_cacheRescan = true;
        return;
    }
    m_cacheScanning = true;
    const auto root = cachePath();
    auto watcher = new QFutureWatcher<QVariantMap>(this);
    connect(watcher, &QFutureWatcher<QVariantMap>::finished, this, [this, watcher, root] {
        const auto result = watcher->result();
        watcher->deleteLater();
        m_cacheScanning = false;
        if (root == cachePath()) {
            m_cacheUsage = result;
            emit cacheUsageChanged();
        }
        if (m_cacheRescan) {
            m_cacheRescan = false;
            m_cacheScan.start();
        }
    });
    watcher->setFuture(QtConcurrent::run([root] {
        qint64 covers = 0, lyrics = 0;
        QDirIterator items(root, QDir::Files, QDirIterator::Subdirectories);
        while (items.hasNext()) {
            items.next();
            const auto file = items.fileInfo();
            if (file.isSymLink())
                continue;
            if (file.absoluteFilePath().startsWith(root + "/covers/"))
                covers += file.size();
            else if ((file.fileName().endsWith(".lrc") || file.fileName().endsWith(".lyrics.json")) &&
                     !file.fileName().endsWith(".manual.lrc"))
                lyrics += file.size();
        }
        return QVariantMap{{"coverBytes", covers}, {"lyricBytes", lyrics}};
    }));
}

void Bridge::setCacheDirectory(QUrl url) {
    const auto base = url.isEmpty() ? QString() : QDir::cleanPath(url.toLocalFile());
    if (!url.isEmpty() && (base.isEmpty() || !QFileInfo(base).isDir() || !QFileInfo(base).isWritable())) {
        emit notification(tr("Cache folder is not writable"));
        return;
    }
    if (base == m_settings.value("preferences/cache/directory").toString())
        return;
    const auto oldRoot = cachePath();
    const auto newRoot = base.isEmpty() ? QStandardPaths::writableLocation(QStandardPaths::CacheLocation)
                                        : QDir(base).absoluteFilePath("DroidMediaLink-cache");
    for (const auto &path : QStringList{newRoot, newRoot + "/covers"}) {
        const QFileInfo info(path);
        if (info.isSymLink() || info.isJunction() || (info.exists() && !info.isDir())) {
            emit notification(tr("Cache folder is not writable"));
            return;
        }
    }
    if (!QDir().mkpath(newRoot)) {
        emit notification(tr("Cache folder is not writable"));
        return;
    }
    // Imported/manual lyrics are user data, and follow the cache selection by copy.
    for (const auto &file :
         QDir(oldRoot).entryInfoList({"*.manual.lrc", "*.manual.json"}, QDir::Files | QDir::NoSymLinks)) {
        const auto destination = newRoot + "/" + file.fileName();
        if (!QFileInfo::exists(destination) && !QFile::copy(file.absoluteFilePath(), destination)) {
            emit notification(tr("Cache folder is not writable"));
            return;
        }
    }
    cancelLyricRequest();
    m_coverRetry.stop();
    m_coverService->cancel();
    m_coverTestService->cancel();
    m_settings.setValue("preferences/cache/directory", base);
    cancelCoverSearch();
    m_coverSearchService->setDirectory(cachePath() + "/covers");
    m_coverService->setDirectory(cachePath() + "/covers");
    m_coverRequestKey.clear();
    m_pendingCover = {};
    m_cacheScan.start();
    emit settingsChanged();
    emit notification(tr("Cache folder changed; existing files are kept"));
}
