#include "Bridge.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QHostInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QNetworkInterface>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QUuid>
#include <QtEndian>
#include <algorithm>
#include <windows.h>
#include <wincrypt.h>

namespace {
QByteArray protect(QByteArray bytes, bool decrypt) {
    DATA_BLOB input{DWORD(bytes.size()), reinterpret_cast<BYTE *>(bytes.data())}, output{};
    BOOL ok = decrypt ? CryptUnprotectData(&input, nullptr, nullptr, nullptr, nullptr,
                                           CRYPTPROTECT_UI_FORBIDDEN, &output)
                      : CryptProtectData(&input, L"DroidMediaLink", nullptr, nullptr, nullptr,
                                         CRYPTPROTECT_UI_FORBIDDEN, &output);
    if (!ok)
        return {};
    QByteArray result(reinterpret_cast<char *>(output.pbData), output.cbData);
    SecureZeroMemory(output.pbData, output.cbData);
    LocalFree(output.pbData);
    return result;
}
} // namespace

QString Bridge::deviceKey(QString url) const {
    for (const auto &key : m_settings.allKeys()) {
        if (key.startsWith("devices/") && key.endsWith("/url") && m_settings.value(key).toString() == url)
            return key.chopped(4);
    }
    return "devices/" +
           QString::fromLatin1(QCryptographicHash::hash(url.toUtf8(), QCryptographicHash::Sha256).toHex());
}

QByteArray Bridge::token() const {
    return protect(QByteArray::fromBase64(m_settings.value(deviceKey(m_url) + "/credential").toByteArray()),
                   true);
}

bool Bridge::storeToken(QByteArray bytes) {
    if (!m_compareReady || m_deviceId.isEmpty() || m_observedPin.isEmpty())
        return false;
    const auto encrypted = protect(bytes, false);
    if (encrypted.isEmpty())
        return false;
    const auto key = "devices/" + m_deviceId;
    const auto previous = deviceKey(m_url);
    if (previous != key)
        m_settings.remove(previous);
    m_settings.setValue(key + "/credential", encrypted.toBase64());
    m_settings.setValue(key + "/fingerprint", m_observedPin);
    m_settings.setValue(key + "/url", m_url);
    m_settings.setValue(key + "/name", m_deviceName);
    m_settings.setValue(key + "/deviceId", m_deviceId);
    m_settings.setValue("connection/url", m_url);
    m_pin = m_observedPin;
    refreshDevices();
    return true;
}

void Bridge::setStatus(QString text) {
    m_status = text;
    emit changed();
}

QString Bridge::sasCode(QByteArray fingerprint, QByteArray clientNonce, QByteArray serverNonce,
                        QString clientId) {
    if (fingerprint.size() != 32 || clientNonce.size() != 32 || serverNonce.size() != 32 ||
        clientId.isEmpty())
        return {};
    const auto hash = QCryptographicHash::hash(QByteArray("DroidMediaLink-SAS-v2") + fingerprint +
                                                   clientNonce + serverNonce + clientId.toUtf8(),
                                               QCryptographicHash::Sha256);
    return QString::number(qFromBigEndian<quint32>(hash.constData()) % 1000000).rightJustified(6, '0');
}

void Bridge::clearPairing() {
    m_pairTimeout.stop();
    m_pairing = false;
    m_compareReady = false;
    m_code.clear();
    m_clientNonce.clear();
    m_serverCommit.clear();
}

void Bridge::beginPairing() {
    clearPairing();
    m_pairing = true;
    m_clientNonce.resize(32);
    for (int i = 0; i < 32; i += 4) {
        auto random = QRandomGenerator::system()->generate();
        memcpy(m_clientNonce.data() + i, &random, 4);
    }
    m_pairTimeout.start(90000);
    setStatus(tr("Compare the code on your phone"));
    send(
        "pair_begin",
        {{"clientId", m_settings.value("identity/clientId").toString()},
         {"clientName", QHostInfo::localHostName().left(80)},
         {"clientCommit",
          QString::fromLatin1(QCryptographicHash::hash(m_clientNonce, QCryptographicHash::Sha256).toHex())}});
}

void Bridge::cancelPairing() {
    if (m_pairing)
        send("pair_cancel");
    disconnectDevice();
}

void Bridge::connectDevice(QString url, QString, QString) {
    if (!url.contains("://"))
        url = "wss://" + url;
    QUrl target(url);
    if (target.port() < 0)
        target.setPort(18123);
    if (target.scheme() != "wss" || target.host().isEmpty() || !target.userInfo().isEmpty() ||
        target.hasFragment()) {
        setStatus(tr("Invalid device address"));
        return;
    }
    if (m_url == target.toString() && (m_socket.state() == QAbstractSocket::ConnectingState ||
                                       m_socket.state() == QAbstractSocket::ConnectedState)) {
        return;
    }
    m_manual = true;
    m_retry.stop();
    m_socket.abort();
    clearPairing();
    m_online = false;
    m_url = target.toString();
    m_seen.clear();
    m_observedPin.clear();
    m_pin = m_settings.value(deviceKey(m_url) + "/fingerprint").toString();
    m_deviceId.clear();
    m_deviceName = target.host();
    m_manual = false;
    setStatus(tr("Connecting"));
    m_socket.open(target);
}

void Bridge::disconnectDevice() {
    m_artworkRetry.stop();
    m_manual = true;
    m_retry.stop();
    m_heartbeat.stop();
    clearPairing();
    m_socket.close();
    m_online = false;
    m_favoriteRequest.clear();
    m_favoriteHold.invalidate();
    m_favoriteHoldTimer.stop();
    setStatus(tr("Disconnected"));
    updateNative();
}

void Bridge::retry() {
    if (m_retry.isActive() || !setting("connection/autoReconnect", true).toBool())
        return;
    m_retry.start(qMin(60000, 1000 * (1 << qMin(m_backoff++, 6))) +
                  int(QRandomGenerator::global()->bounded(800)));
}

void Bridge::send(QString type, QJsonObject payload) {
    if (m_socket.state() != QAbstractSocket::ConnectedState)
        return;
    QJsonObject e{{"protocolVersion", 1},
                  {"messageId", QUuid::createUuid().toString(QUuid::WithoutBraces)},
                  {"timestamp", QDateTime::currentMSecsSinceEpoch()},
                  {"type", type},
                  {"payload", payload}};
    m_socket.sendTextMessage(QString::fromUtf8(QJsonDocument(e).toJson(QJsonDocument::Compact)));
}

void Bridge::receive(QString message) {
    if (message.toUtf8().size() > 4 * 1024 * 1024) {
        m_socket.close();
        return;
    }
    QJsonParseError error;
    const auto doc = QJsonDocument::fromJson(message.toUtf8(), &error);
    if (error.error != QJsonParseError::NoError || !doc.isObject())
        return;
    const auto e = doc.object();
    if (e.value("protocolVersion").toInt() != 1) {
        setStatus(tr("Incompatible protocol"));
        m_manual = true;
        m_socket.close();
        return;
    }
    if (!e.value("messageId").isString() || e.value("messageId").toString().isEmpty() ||
        !e.value("timestamp").isDouble() || !e.value("payload").isObject() || !e.value("type").isString()) {
        return;
    }
    if (qAbs(double(QDateTime::currentMSecsSinceEpoch()) - e.value("timestamp").toDouble()) > 120000)
        return;
    const auto messageId = e.value("messageId").toString();
    if (m_seen.contains(messageId))
        return;
    m_seen << messageId;
    if (m_seen.size() > 256)
        m_seen.removeFirst();

    const auto p = e.value("payload").toObject();
    const auto type = e.value("type").toString();
    if (type == "ping") {
        send("pong");
        return;
    }
    if (type == "pong") {
        m_lastPong.restart();
        return;
    }
    if (type == "pair_challenge") {
        if (!m_pairing || !m_serverCommit.isEmpty() ||
            !QRegularExpression("^[0-9a-f]{64}$").match(p.value("serverCommit").toString()).hasMatch()) {
            cancelPairing();
            return;
        }
        m_serverCommit = QByteArray::fromHex(p.value("serverCommit").toString().toLatin1());
        send("pair_reveal", {{"clientNonce", QString::fromLatin1(m_clientNonce.toHex())}});
        return;
    }
    if (type == "pair_compare") {
        const auto hex = p.value("serverNonce").toString();
        const auto nonce = QByteArray::fromHex(hex.toLatin1());
        if (!m_pairing || m_compareReady || m_serverCommit.size() != 32 ||
            !QRegularExpression("^[0-9a-f]{64}$").match(hex).hasMatch() ||
            QCryptographicHash::hash(nonce, QCryptographicHash::Sha256) != m_serverCommit) {
            cancelPairing();
            setStatus(tr("Pairing verification failed"));
            return;
        }
        m_deviceId = p.value("deviceId").toString().toLower();
        m_deviceName = p.value("name").toString(m_deviceName).left(100);
        if (m_deviceId != m_observedPin) {
            cancelPairing();
            setStatus(tr("Pairing verification failed"));
            return;
        }
        m_code = sasCode(QByteArray::fromHex(m_observedPin.toLatin1()), m_clientNonce, nonce,
                         m_settings.value("identity/clientId").toString());
        m_compareReady = true;
        emit changed();
        return;
    }
    if (type == "pair_approve") {
        if (!m_pairing || !m_compareReady || p.value("deviceId").toString().toLower() != m_deviceId ||
            p.value("clientId").toString() != m_settings.value("identity/clientId").toString()) {
            return;
        }
        if (p.value("token").toString().isEmpty() || p.value("token").toString().size() > 4096 ||
            !storeToken(p.value("token").toString().toUtf8())) {
            disconnectDevice();
            setStatus(tr("Unable to save credentials"));
            return;
        }
        clearPairing();
        m_authSent = true;
        setStatus(tr("Authenticating"));
        send("auth",
             {{"clientId", m_settings.value("identity/clientId").toString()}, {"token", p.value("token")}});
        return;
    }
    if (type == "auth_result") {
        if (!m_authSent)
            return;
        m_online = p.value("authenticated").toBool();
        if (m_online) {
            setStatus(tr("Connected"));
            m_lastPong.restart();
        } else {
            m_settings.remove(deviceKey(m_url) + "/credential");
            m_manual = true;
            setStatus(tr("Authorization rejected; pair again"));
            m_socket.close();
        }
        updateNative();
        return;
    }
    if (type == "error") {
        const auto code = p.value("code").toString();
        if (code == "unauthorized")
            m_settings.remove(deviceKey(m_url) + "/credential");
        if (code == "unauthorized" || code.startsWith("pairing_") || code.startsWith("pair_")) {
            clearPairing();
            m_manual = true;
            m_online = false;
            m_socket.close();
            setStatus(tr("Authorization rejected; pair again"));
        }
        emit notification(p.value("message").toString(tr("Device rejected request")));
        return;
    }
    if (!m_online)
        return;
    if (type == "capabilities") {
        m_peerFeatures.clear();
        const auto features = p.value("features").toArray();
        for (int i = 0; i < 16 && i < features.size(); ++i) {
            const auto feature = features[i].toString();
            if (feature == "volume_state" || feature == "get_snapshot" || feature == "fresh_snapshot")
                m_peerFeatures.insert(feature);
        }
        send("capabilities", {{"features", QJsonArray{"volume_state", "get_snapshot"}}});
        if (m_peerFeatures.contains("get_snapshot") && !m_peerFeatures.contains("fresh_snapshot"))
            send("get_snapshot");
        return;
    }
    if (type == "session_snapshot" || type == "session_changed" || type == "metadata_changed" ||
        type == "playback_state" || type == "position_anchor" || type == "available_commands" ||
        type == "volume_state") {
        applyMedia(p);
    }
    if (type == "command_result") {
        const auto request = p.value("requestId").toString();
        if (!m_pending.contains(request))
            return;
        m_pending.remove(request);
        const bool volumeReply = request == m_volumeRequest;
        const bool nextVolume = volumeReply && m_volumeQueued && p.value("success").toBool();
        const auto target = m_volumeTarget;
        if (volumeReply) {
            m_volumeRequest.clear();
            m_volumeQueued = false;
        }
        if (request == m_favoriteRequest) {
            m_favoriteRequest.clear();
            if (!p.value("success").toBool()) {
                m_favoriteHold.invalidate();
                m_favoriteHoldTimer.stop();
                m_media["favorite"] = m_favoritePrevious;
                m_media["favoriteKnown"] = m_favoritePreviousKnown;
                emit changed();
            } else if (!m_favoriteHold.isValid()) {
                emit changed();
            }
        }
        if (request == m_seekRequest) {
            m_seekRequest.clear();
            if (!p.value("success").toBool()) {
                m_seekHold.invalidate();
                m_position = m_seekPrevious;
                m_anchor.restart();
                emit progressChanged();
                updateLyricClock();
                updateNative();
            }
        }
        if (p.contains("volume") && p.contains("maxVolume"))
            applyMedia({{"volume", p.value("volume")}, {"maxVolume", p.value("maxVolume")}});
        if (nextVolume)
            command("volume", target);
        else if (volumeReply)
            emit changed();
        emit commandFinished(request, p.value("success").toBool(), p.value("error").toString());
        if (p.contains("success") && !p.value("success").toBool()) {
            emit notification(p.value("error").toString() == "track_changed" ? tr("Track changed; try again")
                              : p.value("error").toString() == "volume_not_applied"
                                  ? tr("Phone did not apply the volume change")
                                  : p.value("error").toString(tr("Command unavailable")));
        }
    }
    if (type == "lyrics_payload") {
        const auto text = p.value("lrc").toString();
        if (text.toUtf8().size() > 65536)
            return;
        if (p.contains("title") && p.value("title").toString() != title())
            return;
        if (p.contains("artist") && p.value("artist").toString() != artist())
            return;
        const auto rows = parseLyrics(text);
        if (rows.isEmpty())
            return;
        m_embeddedLyrics = text;
        m_embeddedTranslation.clear();
        m_embeddedKey = lyricKey();
        if (phoneLyricsEnabled() && !m_settings.contains("lyrics/bindings/" + lyricIdentity()))
            fetchLyrics();
    }
}

void Bridge::forgetDevice(QString url) {
    if (!url.contains("://"))
        url = "wss://" + url;
    QUrl address(url);
    if (address.port() < 0)
        address.setPort(18123);
    url = address.toString();
    if (url == m_url)
        disconnectDevice();
    m_settings.remove(deviceKey(url));
    for (int i = m_devices.size() - 1; i >= 0; --i) {
        if (m_devices[i].toMap().value("url") == url)
            m_devices.removeAt(i);
    }
    if (m_settings.value("connection/url") == url)
        m_settings.remove("connection/url");
    emit changed();
}

void Bridge::refreshDevices() {
    QString redirectUrl;
    m_devices.clear();
    QHash<QString, int> byUrl;
    for (const auto &key : m_settings.allKeys()) {
        if (key.startsWith("devices/") && key.endsWith("/url")) {
            auto prefix = key.chopped(4);
            const auto url = m_settings.value(key).toString();
            byUrl[url] = m_devices.size();
            m_devices << QVariantMap{{"name", m_settings.value(prefix + "/name", QUrl(url).host())},
                                     {"url", url},
                                     {"paired", m_settings.contains(prefix + "/credential")},
                                     {"deviceId", m_settings.value(prefix + "/deviceId")}};
        }
    }
    for (auto it = m_services.begin(); it != m_services.end(); ++it) {
        if (!m_hosts.contains(it.value().first))
            continue;
        const auto url = "wss://" + m_hosts[it.value().first] + ":" + QString::number(it.value().second);
        auto info = m_discoveryInfo.value(it.key());
        auto id = info.value("deviceId").toString().toLower();
        auto name = info.value("name", it.key().section("._droidmedialink", 0, 0)).toString().left(100);
        if (!id.isEmpty()) {
            auto key = "devices/" + id;
            if (m_settings.contains(key + "/credential")) {
                const auto oldUrl = m_settings.value(key + "/url").toString();
                m_settings.setValue(key + "/url", url);
                if (m_url == oldUrl && !m_online && oldUrl != url)
                    redirectUrl = url;
                if (m_settings.value("connection/url").toString() == oldUrl)
                    m_settings.setValue("connection/url", url);
                for (int i = 0; i < m_devices.size(); ++i) {
                    if (m_devices[i].toMap().value("deviceId").toString() == id) {
                        byUrl.remove(oldUrl);
                        byUrl[url] = i;
                        break;
                    }
                }
            }
        }
        QVariantMap row{{"name", name},
                        {"url", url},
                        {"deviceId", id},
                        {"paired", m_settings.contains("devices/" + id + "/credential")}};
        if (byUrl.contains(url)) {
            row["paired"] =
                row.value("paired").toBool() || m_devices[byUrl[url]].toMap().value("paired").toBool();
            m_devices[byUrl[url]] = row;
        } else {
            byUrl[url] = m_devices.size();
            m_devices << row;
        }
    }
    emit changed();
    if (!redirectUrl.isEmpty()) {
        QTimer::singleShot(0, this, [this, redirectUrl] {
            if (!m_online && !m_manual)
                connectDevice(redirectUrl);
        });
    }
}

void Bridge::discover() {
    m_hosts.clear();
    m_services.clear();
    m_discoveryInfo.clear();
    refreshDevices();
    // The default multicast route can point at a VPN instead of the phone's LAN.
    // Rebind to discard memberships from disconnected or replaced interfaces.
    m_mdns.close();
    if (!m_mdns.bind(QHostAddress::AnyIPv4, 5353, QUdpSocket::ShareAddress | QUdpSocket::ReuseAddressHint))
        return;
    m_mdns.setSocketOption(QAbstractSocket::MulticastTtlOption, 255);
    const QHostAddress group("224.0.0.251");
    QByteArray query = QByteArray::fromHex("000000000001000000000000");
    for (const auto &part : QByteArray("_droidmedialink._tcp.local").split('.')) {
        query.append(char(part.size()));
        query.append(part);
    }
    query.append(QByteArray::fromHex("00000c0001"));
    for (const auto &iface : QNetworkInterface::allInterfaces()) {
        const auto flags = iface.flags();
        if (!flags.testFlag(QNetworkInterface::IsUp) || !flags.testFlag(QNetworkInterface::IsRunning) ||
            !flags.testFlag(QNetworkInterface::CanMulticast) ||
            flags.testFlag(QNetworkInterface::IsLoopBack)) {
            continue;
        }
        const auto addresses = iface.addressEntries();
        if (std::none_of(addresses.cbegin(), addresses.cend(), [](const auto &entry) {
                return entry.ip().protocol() == QAbstractSocket::IPv4Protocol;
            })) {
            continue;
        }
        if (!m_mdns.joinMulticastGroup(group, iface))
            continue;
        m_mdns.setMulticastInterface(iface);
        m_mdns.writeDatagram(query, group, 5353);
    }
}
