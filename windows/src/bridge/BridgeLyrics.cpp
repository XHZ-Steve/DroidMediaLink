#include "Bridge.h"
#include "LyricTimeline.h"

#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSaveFile>
#include <QUrlQuery>
#include <algorithm>

int Bridge::currentLine() const {
    return m_currentLyricLine;
}

void Bridge::setLyrics(QVariantList rows, QString source) {
    m_lyrics = LyricTimeline::validated(rows);
    if (LyricTimeline::isInstrumental(m_lyrics)) {
        auto label = LyricTimeline::instrumentalRows().first().toMap();
        label["text"] = tr("Instrumental — enjoy the music");
        m_lyrics = {label};
    }
    m_lyricSource = std::move(source);
    m_lyricsLoading = false;
    m_lyricTimes.clear();
    m_lyricTimes.reserve(m_lyrics.size());
    if (m_lyrics.isEmpty() || !m_lyrics.first().toMap().value("untimed").toBool()) {
        for (const auto &row : m_lyrics)
            m_lyricTimes << row.toMap().value("time").toLongLong();
    }
    emit lyricsChanged();
    updateLyricClock();
    m_cacheScan.start();
}

void Bridge::updateLyricClock() {
    if (m_dragging)
        return;
    const auto line = LyricTimeline::lineAt(m_lyricTimes, lyricPosition());
    if (line != m_currentLyricLine) {
        m_currentLyricLine = line;
        emit lyricLineChanged();
    }
    emit lyricProgressChanged();
    const bool run = m_uiVisible && !m_lyricSurfaces.isEmpty() && playing() && !m_lyrics.isEmpty();
    if (run && !m_lyricClock.isActive())
        m_lyricClock.start();
    else if (!run)
        m_lyricClock.stop();
}

void Bridge::setLyricsVisible(QString surface, bool visible) {
    if (surface.size() > 100)
        return;
    if (visible)
        m_lyricSurfaces.insert(surface);
    else
        m_lyricSurfaces.remove(surface);
    updateLyricClock();
}

void Bridge::cancelLyricRequest() {
    ++m_lyricGeneration;
    m_untimedFallback = {};
    m_untimedFallbackGeneration = 0;
    if (m_lyricProviders)
        m_lyricProviders->cancel();
    if (m_lyricReply) {
        auto reply = m_lyricReply;
        m_lyricReply = nullptr;
        reply->abort();
    }
    m_lyricsLoading = false;
}

QVariantList Bridge::parseLyrics(const QString &text) {
    return LyricTimeline::parse(text);
}

void Bridge::importLyrics(QUrl url) {
    QFile file(url.toLocalFile());
    if (!file.open(QIODevice::ReadOnly) || file.size() > 2 * 1024 * 1024) {
        emit notification(tr("Unable to open lyrics"));
        return;
    }
    const auto text = LyricProviders::decodeLocal(file.readAll());
    auto rows = parseLyrics(text);
    if (rows.isEmpty()) {
        emit notification(tr("Unable to open lyrics"));
        return;
    }
    cancelLyricRequest();
    m_lyricKey = lyricKey();
    m_lyricProvider = "local";
    m_lyricMatchScore = 100;
    if (!title().isEmpty()) {
        const auto identity = lyricIdentity();
        QSaveFile output(cachePath() + "/" + identity + ".manual.lrc");
        if (output.open(QIODevice::WriteOnly) && output.write(text.toUtf8()) >= 0 && output.commit())
            m_settings.setValue("lyrics/bindings/" + identity, QString("local"));
    }
    setLyrics(rows, "local");
}

LyricTrack Bridge::lyricTrack() const {
    return {title(), artist(), album(), m_media.value("packageName").toString(), duration()};
}

bool Bridge::phoneLyricsEnabled() const {
    return setting("lyrics/providers/phone/enabled", true).toBool();
}

QVariantList Bridge::phoneLyricRows() const {
    if (m_embeddedKey != lyricKey())
        return {};
    return LyricTimeline::mergeAuxiliary(parseLyrics(m_embeddedLyrics), m_embeddedTranslation, "translation",
                                         250);
}

QVariantList Bridge::lyricProviders() const {
    auto rows = m_lyricProviders ? m_lyricProviders->descriptors() : QVariantList();
    for (auto &value : rows) {
        auto row = value.toMap();
        row["enabled"] = setting(row.value("enabledKey").toString(), true).toBool();
        value = row;
    }
    const auto phone = phoneLyricRows();
    rows.prepend(QVariantMap{{"id", "phone"},
                             {"name", QCoreApplication::translate("Settings", "Phone lyrics")},
                             {"capabilities", QStringList{"line", "word", "translation"}},
                             {"status", phone.isEmpty() ? "empty" : "available"},
                             {"enabled", phoneLyricsEnabled()},
                             {"enabledKey", "lyrics/providers/phone/enabled"},
                             {"lastError", QString()}});
    return rows;
}

void Bridge::supplementCurrentLyrics() {
    if (!setting("lyrics/crossSourceTranslation", false).toBool() || m_lyrics.isEmpty() ||
        LyricTimeline::isInstrumental(m_lyrics)) {
        return;
    }
    auto providers = lyricProviderOrder();
    providers.removeAll(m_lyricProvider);
    supplementLyricTranslation(providers, 0, lyricKey(), m_lyricGeneration);
}

QStringList Bridge::lyricProviderOrder() const {
    QStringList order;
    for (auto id :
         setting("lyrics/providerPriority", "phone,netease,qq,kugou,lrclib").toString().split(',')) {
        id = id.trimmed();
        if ((id == "phone" || LyricProviders::ids().contains(id)) && !order.contains(id))
            order << id;
    }
    if (!order.contains("phone"))
        order.prepend("phone");
    for (const auto &id : LyricProviders::ids()) {
        if (!order.contains(id))
            order << id;
    }
    order.erase(std::remove_if(order.begin(), order.end(),
                               [this](const auto &id) {
                                   return !setting("lyrics/providers/" + id + "/enabled", true).toBool();
                               }),
                order.end());
    return order;
}

void Bridge::fetchLyrics() {
    cancelLyricRequest();
    const auto key = lyricKey();
    m_lyricKey = key;
    m_lyricProvider.clear();
    m_lyricMatchScore = 0;
    setLyrics({}, {});
    if (key.isEmpty())
        return;
    const auto identity = lyricIdentity();
    const auto binding = m_settings.value("lyrics/bindings/" + identity).toString();
    const auto isUntimedDoc = [](const QVariantList &rows) {
        return !rows.isEmpty() && !LyricTimeline::isInstrumental(rows) &&
               rows.first().toMap().value("untimed").toBool();
    };
    if (binding.isEmpty() && phoneLyricsEnabled() && lyricProviderOrder().value(0) == "phone") {
        const auto rows = phoneLyricRows();
        if (!rows.isEmpty() && !isUntimedDoc(rows)) {
            acceptLyricDocument(LyricDocument{rows, "phone", lyricIdentity(), "embedded", 100}, false);
            return;
        }
    }
    const auto jsonName = !binding.isEmpty() ? identity + ".manual.json" : key + ".lyrics.json";
    QFile jsonCache(cachePath() + "/" + jsonName);
    if (jsonCache.open(QIODevice::ReadOnly) && jsonCache.size() <= 2 * 1024 * 1024) {
        const auto doc = QJsonDocument::fromJson(jsonCache.readAll()).object();
        const auto rows = LyricTimeline::validated(doc.value("rows").toArray().toVariantList());
        const bool identityMatches =
            !doc.contains("trackIdentity") || doc.value("trackIdentity").toString() == identity;
        const bool durationMatches = !binding.isEmpty() || !doc.contains("durationMs") ||
                                     qAbs(doc.value("durationMs").toInteger() - duration()) <= 1500;
        const bool untimedNeedsReprobe = binding.isEmpty() && isUntimedDoc(rows) &&
                                         doc.value("schemaVersion").toInt() < 3;
        if (!rows.isEmpty() && !untimedNeedsReprobe && identityMatches && durationMatches &&
            (!binding.isEmpty() || (doc.value("providerOrder").toString() == lyricProviderOrder().join(',') &&
                                    lyricProviderOrder().contains(doc.value("provider").toString())))) {
            m_lyricProvider = doc.value("provider").toString();
            m_lyricMatchScore = doc.value("score").toDouble();
            setLyrics(rows, binding.isEmpty() ? "cache" : "manual");
            supplementCurrentLyrics();
            return;
        }
    }
    const auto cacheName = !binding.isEmpty() ? identity + ".manual.lrc" : key + ".lrc";
    QFile cached(cachePath() + "/" + cacheName);
    if ((!binding.isEmpty() || lyricProviderOrder().value(0) == "lrclib") &&
        cached.open(QIODevice::ReadOnly) && cached.size() <= 2 * 1024 * 1024) {
        auto rows = parseLyrics(QString::fromUtf8(cached.readAll()));
        if (!rows.isEmpty()) {
            m_lyricProvider = binding == "local" ? "local" : "lrclib";
            m_lyricMatchScore = 100;
            setLyrics(rows, binding.isEmpty() ? "cache" : "manual");
            supplementCurrentLyrics();
            return;
        }
    }
    if ((!setting("lyrics/online", true).toBool() || !setting("lyrics/autoMatch", true).toBool()) &&
        !phoneLyricsEnabled()) {
        return;
    }
    if (!binding.isEmpty() && binding != "local") {
        const auto json = QJsonDocument::fromJson(binding.toUtf8()).object();
        const auto provider = json.isEmpty() ? QString("lrclib") : json.value("provider").toString();
        const auto id = json.isEmpty() ? binding : json.value("sourceId").toString();
        if (provider == "phone" || LyricProviders::ids().contains(provider)) {
            bindLyricCandidate(provider, id);
            return;
        }
    }
    m_lyricsLoading = true;
    emit lyricsChanged();
    tryLyricProviders(lyricProviderOrder(), 0, key, m_lyricGeneration);
}

void Bridge::tryLyricProviders(QStringList providers, int index, QString key, quint64 generation) {
    if (generation != m_lyricGeneration || key != lyricKey())
        return;
    if (index >= providers.size()) {
        if (m_untimedFallbackGeneration == generation && !m_untimedFallback.rows.isEmpty()) {
            auto fallback = std::move(m_untimedFallback);
            m_untimedFallback = {};
            m_untimedFallbackGeneration = 0;
            acceptLyricDocument(std::move(fallback), false);
            return;
        }
        m_lyricsLoading = false;
        emit lyricsChanged();
        return;
    }
    const auto provider = providers[index];
    if (provider == "phone") {
        const auto rows = phoneLyricRows();
        if (!rows.isEmpty()) {
            const bool untimed = !LyricTimeline::isInstrumental(rows) &&
                                 rows.first().toMap().value("untimed").toBool();
            if (untimed) {
                if (m_untimedFallbackGeneration != generation || m_untimedFallback.rows.isEmpty()) {
                    m_untimedFallback = LyricDocument{rows, "phone", lyricIdentity(), "embedded", 100};
                    m_untimedFallbackGeneration = generation;
                }
                tryLyricProviders(providers, index + 1, key, generation);
                return;
            }
            acceptLyricDocument(LyricDocument{rows, "phone", lyricIdentity(), "embedded", 100}, false);
            return;
        }
        tryLyricProviders(providers, index + 1, key, generation);
        return;
    }
    if (!setting("lyrics/online", true).toBool() || !setting("lyrics/autoMatch", true).toBool()) {
        tryLyricProviders(providers, index + 1, key, generation);
        return;
    }
    const auto track = lyricTrack();
    const auto strategy = setting("lyrics/matchStrategy", "default").toString();
    const auto query = LyricProviders::baseTitle(track.title) + " " + track.artist;
    m_lyricProviders->search(
        provider, query,
        [this, providers, index, key, generation, track, strategy](QList<LyricCandidate> candidates,
                                                                   QString) {
            if (generation != m_lyricGeneration || key != lyricKey())
                return;
            const bool strict = strategy == "strict";
            for (auto &candidate : candidates) {
                candidate.score = strategy == "default"
                                      ? LyricProviders::defaultMatchScore(track, candidate)
                                      : LyricProviders::matchScore(track, candidate, strict);
            }
            std::stable_sort(candidates.begin(), candidates.end(),
                             [](const auto &a, const auto &b) { return a.score > b.score; });
            for (const auto &candidate : candidates) {
                bool exists = false;
                for (const auto &value : m_lyricResults) {
                    const auto row = value.toMap();
                    if (row.value("provider") == candidate.provider &&
                        row.value("sourceId") == candidate.id) {
                        exists = true;
                        break;
                    }
                }
                if (!exists && m_lyricResults.size() < 48)
                    m_lyricResults << candidate.toVariant();
            }
            emit lyricResultsChanged();
            candidates.erase(std::remove_if(candidates.begin(), candidates.end(),
                                            [strict](const auto &candidate) {
                                                return candidate.score < (strict ? 90. : 80.);
                                            }),
                             candidates.end());
            if (candidates.size() > 3)
                candidates = candidates.mid(0, 3);
            tryLyricCandidates(candidates, 0, providers, index + 1, key, generation);
        });
}

void Bridge::tryLyricCandidates(QList<LyricCandidate> candidates, int index, QStringList providers,
                                int nextProvider, QString key, quint64 generation) {
    if (generation != m_lyricGeneration || key != lyricKey())
        return;
    if (index >= candidates.size()) {
        tryLyricProviders(providers, nextProvider, key, generation);
        return;
    }
    m_lyricProviders->fetch(candidates[index], [this, candidates, index, providers, nextProvider, key,
                                                generation](LyricDocument document, QString) {
        if (generation != m_lyricGeneration || key != lyricKey())
            return;
        if (document.rows.isEmpty()) {
            tryLyricCandidates(candidates, index + 1, providers, nextProvider, key, generation);
            return;
        }
        const bool untimed = !LyricTimeline::isInstrumental(document.rows) &&
                             document.rows.first().toMap().value("untimed").toBool();
        if (untimed) {
            if (m_untimedFallbackGeneration != generation || m_untimedFallback.rows.isEmpty()) {
                m_untimedFallback = std::move(document);
                m_untimedFallbackGeneration = generation;
            }
            tryLyricCandidates(candidates, index + 1, providers, nextProvider, key, generation);
            return;
        }
        m_untimedFallback = {};
        m_untimedFallbackGeneration = 0;
        acceptLyricDocument(document, false);
    });
}

void Bridge::acceptLyricDocument(LyricDocument document, bool manual) {
    if (document.rows.isEmpty())
        return;
    m_lyricProvider = document.provider;
    m_lyricMatchScore = document.score;
    const auto identity = lyricIdentity();
    const auto name = manual ? identity + ".manual.json" : lyricKey() + ".lyrics.json";
    QSaveFile output(cachePath() + "/" + name);
    if (output.open(QIODevice::WriteOnly)) {
        output.write(QJsonDocument(QJsonObject{{"schemaVersion", 3},
                                               {"trackIdentity", identity},
                                               {"durationMs", duration()},
                                               {"provider", document.provider},
                                               {"providerOrder", lyricProviderOrder().join(',')},
                                               {"sourceId", document.sourceId},
                                               {"score", document.score},
                                               {"rows", QJsonArray::fromVariantList(document.rows)}})
                         .toJson(QJsonDocument::Compact));
        output.commit();
    }
    if (manual) {
        m_settings.setValue("lyrics/bindings/" + identity,
                            QString::fromUtf8(QJsonDocument(QJsonObject{{"provider", document.provider},
                                                                        {"sourceId", document.sourceId}})
                                                  .toJson(QJsonDocument::Compact)));
    }
    setLyrics(document.rows, manual ? "manual" : document.provider);
    supplementCurrentLyrics();
}

void Bridge::supplementLyricTranslation(QStringList providers, int index, QString key, quint64 generation) {
    if (generation != m_lyricGeneration || key != lyricKey() || index >= providers.size())
        return;
    if (std::all_of(m_lyrics.cbegin(), m_lyrics.cend(), [](const auto &row) {
            return row.toMap().value("text").toString().isEmpty() ||
                   !row.toMap().value("translation").toString().isEmpty();
        })) {
        return;
    }
    if (providers[index] == "phone") {
        if (phoneLyricsEnabled()) {
            const auto merged = LyricTimeline::mergeDocumentAuxiliary(m_lyrics, phoneLyricRows(), 250, true);
            if (merged != m_lyrics) {
                const auto source = m_lyricSource;
                setLyrics(merged, source);
            }
        }
        supplementLyricTranslation(providers, index + 1, key, generation);
        return;
    }
    if (!setting("lyrics/online", true).toBool()) {
        supplementLyricTranslation(providers, index + 1, key, generation);
        return;
    }
    const auto track = lyricTrack();
    m_lyricProviders->search(
        providers[index], LyricProviders::baseTitle(title()) + " " + artist(),
        [this, providers, index, key, generation, track](QList<LyricCandidate> candidates, QString) {
            if (generation != m_lyricGeneration || key != lyricKey())
                return;
            auto found = std::find_if(candidates.begin(), candidates.end(), [&track](const auto &candidate) {
                return LyricProviders::matchScore(track, candidate, true) >= 98.;
            });
            if (found == candidates.end()) {
                supplementLyricTranslation(providers, index + 1, key, generation);
                return;
            }
            m_lyricProviders->fetch(
                *found, [this, providers, index, key, generation](LyricDocument document, QString) {
                    if (generation != m_lyricGeneration || key != lyricKey())
                        return;
                    auto rows = LyricTimeline::mergeDocumentAuxiliary(m_lyrics, document.rows, 250, true);
                    if (rows == m_lyrics) {
                        supplementLyricTranslation(providers, index + 1, key, generation);
                        return;
                    }
                    const auto source = m_lyricSource;
                    setLyrics(rows, source);
                    supplementLyricTranslation(providers, index + 1, key, generation);
                    const auto name = lyricKey() + ".lyrics.json";
                    QFile original(cachePath() + "/" + name);
                    if (original.open(QIODevice::ReadOnly)) {
                        auto cached = QJsonDocument::fromJson(original.readAll()).object();
                        original.close();
                        cached["rows"] = QJsonArray::fromVariantList(rows);
                        QSaveFile output(cachePath() + "/" + name);
                        if (output.open(QIODevice::WriteOnly)) {
                            output.write(QJsonDocument(cached).toJson(QJsonDocument::Compact));
                            output.commit();
                        }
                    }
                });
        });
}

void Bridge::requestLyrics(QUrl url, QString key, quint64 generation, bool manual, bool searchFallback) {
    if (QDateTime::currentMSecsSinceEpoch() < m_lyricRetryAfter) {
        m_lyricsLoading = false;
        emit lyricsChanged();
        return;
    }
    QNetworkRequest request(url);
    request.setRawHeader("User-Agent", "DroidMediaLink/0.1.0 (https://github.com/XHZ-Steve/DroidMusicLink)");
    request.setTransferTimeout(10000);
    auto reply = m_network.get(request);
    m_lyricReply = reply;
    connect(reply, &QNetworkReply::downloadProgress, reply, [reply](qint64 received, qint64) {
        if (received > 2 * 1024 * 1024)
            reply->abort();
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply, key, generation, manual, searchFallback] {
        const bool current = key == lyricKey() && key == m_lyricKey && generation == m_lyricGeneration;
        if (m_lyricReply == reply)
            m_lyricReply = nullptr;
        if (!current) {
            reply->deleteLater();
            return;
        }
        const auto bytes = reply->isOpen() ? reply->read(2 * 1024 * 1024) : QByteArray();
        const auto http = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (http == 429 || http == 503) {
            bool ok = false;
            auto seconds = reply->rawHeader("Retry-After").toLongLong(&ok);
            if (!ok) {
                const auto date = QDateTime::fromString(QString::fromLatin1(reply->rawHeader("Retry-After")),
                                                        Qt::RFC2822Date);
                seconds = date.isValid() ? QDateTime::currentDateTimeUtc().secsTo(date) : 30;
            }
            m_lyricRetryAfter = QDateTime::currentMSecsSinceEpoch() +
                                qBound(qint64(1), qint64(seconds), qint64(86400)) * 1000 +
                                int(QRandomGenerator::global()->bounded(1000));
            m_lyricsLoading = false;
            emit lyricsChanged();
            reply->deleteLater();
            return;
        }
        QJsonObject record;
        const auto document = QJsonDocument::fromJson(bytes);
        if (reply->error() == QNetworkReply::NoError) {
            if (searchFallback) {
                double best = -1e9;
                for (const auto &item : document.array()) {
                    const auto candidate = item.toObject();
                    const auto normalize = [](QString s) {
                        return s.normalized(QString::NormalizationForm_KC).simplified().toCaseFolded();
                    };
                    if (normalize(candidate.value("trackName").toString()) != normalize(title()) ||
                        normalize(candidate.value("artistName").toString()) != normalize(artist())) {
                        continue;
                    }
                    const auto difference = qAbs(candidate.value("duration").toDouble() * 1000 - duration());
                    if (duration() > 0 && difference > 3000)
                        continue;
                    const double score =
                        (candidate.value("syncedLyrics").toString().isEmpty() ? 0 : 100) +
                        (normalize(candidate.value("albumName").toString()) == normalize(album()) ? 10 : 0) -
                        difference / 1000;
                    if (score > best) {
                        best = score;
                        record = candidate;
                    }
                }
            } else {
                record = document.object();
            }
        }
        auto text = record.value("syncedLyrics").toString();
        if (text.isEmpty())
            text = record.value("plainLyrics").toString();
        auto rows = parseLyrics(text);
        if (rows.isEmpty() && !text.trimmed().isEmpty() && !text.trimmed().startsWith('<') &&
            !text.contains(QRegularExpression("\\[\\d+:"))) {
            for (const auto &line : text.split('\n')) {
                if (!line.trimmed().isEmpty())
                    rows << QVariantMap{
                        {"time", 0}, {"end", 9000000000000LL}, {"text", line.trimmed()}, {"untimed", true}};
            }
        }
        if (!rows.isEmpty()) {
            QSaveFile cache(cachePath() + "/" + (manual ? lyricIdentity() + ".manual.lrc" : key + ".lrc"));
            if (cache.open(QIODevice::WriteOnly)) {
                cache.write(text.toUtf8());
                cache.commit();
            }
            if (manual) {
                const auto id = reply->url().path().section('/', -1).toLongLong();
                if (id > 0)
                    m_settings.setValue("lyrics/bindings/" + lyricIdentity(), id);
            }
            setLyrics(rows, manual ? "manual" : "lrclib");
        } else if (!manual && !searchFallback && !record.value("instrumental").toBool() &&
                   (http == 404 || reply->error() == QNetworkReply::NoError)) {
            QUrl fallback("https://lrclib.net/api/search");
            QUrlQuery query;
            query.addQueryItem("track_name", title());
            query.addQueryItem("artist_name", artist());
            fallback.setQuery(query);
            QTimer::singleShot(250, this, [this, fallback, key, generation] {
                if (generation == m_lyricGeneration && key == lyricKey())
                    requestLyrics(fallback, key, generation, false, true);
            });
            reply->deleteLater();
            return;
        } else {
            m_lyricsLoading = false;
            emit lyricsChanged();
        }
        reply->deleteLater();
    });
}

void Bridge::clearLyricsCache() {
    cancelLyricRequest();
    QDir dir(cachePath());
    for (const auto &file : dir.entryList({"*.lrc", "*.lyrics.json"}, QDir::Files)) {
        if (!file.endsWith(".manual.lrc"))
            dir.remove(file);
    }
    m_cacheScan.start();
    emit notification(tr("Lyrics cache cleared"));
}

QString Bridge::lyricIdentity() const {
    if (title().trimmed().isEmpty())
        return {};
    auto normalized = [](QString s) {
        return s.normalized(QString::NormalizationForm_KC).simplified().toCaseFolded();
    };
    return QString::fromLatin1(
        QCryptographicHash::hash(
            QJsonDocument(QJsonArray{normalized(title()), normalized(artist()), normalized(album())})
                .toJson(QJsonDocument::Compact),
            QCryptographicHash::Sha256)
            .toHex());
}

QString Bridge::lyricKey() const {
    if (title().trimmed().isEmpty())
        return {};
    return QString::fromLatin1(
        QCryptographicHash::hash(
            (lyricIdentity() + "|" + QString::number(qRound64(duration() / 1000.))).toUtf8(),
            QCryptographicHash::Sha256)
            .toHex());
}

void Bridge::searchLyrics(QString query) {
    const auto currentTitle = title();
    if (!currentTitle.isEmpty() && (query == currentTitle || query.startsWith(currentTitle + " ")))
        query.replace(0, currentTitle.size(), titleForSearch());
    else
        query = LyricProviders::baseTitle(query);
    cancelLyricRequest();
    emit lyricsChanged();
    const auto generation = ++m_searchGeneration;
    if (m_lyricSearchReply)
        m_lyricSearchReply->abort();
    m_lyricResults.clear();
    emit lyricResultsChanged();
    if (query.trimmed().size() < 2)
        return;
    searchNextLyricProvider(query.trimmed().left(240), lyricProviderOrder(), 0, lyricKey(), generation);
}

void Bridge::searchNextLyricProvider(QString query, QStringList providers, int index, QString key,
                                     quint64 generation) {
    if (generation != m_searchGeneration || key != lyricKey() || index >= providers.size())
        return;
    const auto track = lyricTrack();
    if (providers[index] == "phone") {
        if (!phoneLyricRows().isEmpty()) {
            LyricCandidate candidate{"phone", lyricIdentity(), title(), artist(),
                                     album(), duration(),      100,     {}};
            m_lyricResults << candidate.toVariant();
            emit lyricResultsChanged();
        }
        searchNextLyricProvider(query, providers, index + 1, key, generation);
        return;
    }
    m_lyricProviders->search(
        providers[index], query,
        [this, query, providers, index, key, generation, track](QList<LyricCandidate> candidates, QString) {
            if (generation != m_searchGeneration || key != lyricKey())
                return;
            for (auto &candidate : candidates) {
                const auto strategy = setting("lyrics/matchStrategy", "default").toString();
                candidate.score = strategy == "default"
                                      ? LyricProviders::defaultMatchScore(track, candidate)
                                      : LyricProviders::matchScore(track, candidate, strategy == "strict");
                if (m_lyricResults.size() < 48)
                    m_lyricResults << candidate.toVariant();
            }
            emit lyricResultsChanged();
            searchNextLyricProvider(query, providers, index + 1, key, generation);
        });
}

void Bridge::bindLyrics(qint64 id) {
    if (id > 0)
        bindLyricCandidate("lrclib", QString::number(id));
}

void Bridge::bindLyricCandidate(QString provider, QString sourceId) {
    if (provider == "phone") {
        if (!phoneLyricsEnabled() || sourceId != lyricIdentity())
            return;
        const auto rows = phoneLyricRows();
        if (rows.isEmpty())
            return;
        cancelLyricRequest();
        m_lyricKey = lyricKey();
        acceptLyricDocument(LyricDocument{rows, "phone", lyricIdentity(), "embedded", 100}, true);
        return;
    }
    if (!LyricProviders::ids().contains(provider) || sourceId.isEmpty() || sourceId.size() > 128 ||
        title().isEmpty())
        return;
    cancelLyricRequest();
    m_lyricKey = lyricKey();
    const auto key = m_lyricKey;
    const auto generation = m_lyricGeneration;
    LyricCandidate candidate{provider, sourceId, title(), artist(), album(), duration(), 100, {}};
    for (const auto &value : m_lyricResults) {
        const auto row = value.toMap();
        if (row.value("provider") == provider && row.value("sourceId") == sourceId) {
            candidate = LyricCandidate::fromVariant(row);
            candidate.score = 100;
            break;
        }
    }
    m_lyricsLoading = true;
    emit lyricsChanged();
    m_lyricProviders->fetch(candidate, [this, key, generation](LyricDocument document, QString) {
        if (generation != m_lyricGeneration || key != lyricKey())
            return;
        if (!document.rows.isEmpty()) {
            acceptLyricDocument(document, true);
        } else {
            m_lyricsLoading = false;
            emit lyricsChanged();
            emit notification(tr("Lyrics unavailable"));
        }
    });
}

void Bridge::clearLyricBinding() {
    const auto identity = lyricIdentity();
    m_settings.remove("lyrics/bindings/" + identity);
    QFile::remove(cachePath() + "/" + identity + ".manual.lrc");
    QFile::remove(cachePath() + "/" + identity + ".manual.json");
    fetchLyrics();
}

void Bridge::testLyricProvider(QString provider) {
    if (provider == "phone") {
        if (m_online && m_peerFeatures.contains("get_snapshot"))
            send("get_snapshot");
        emit lyricProvidersChanged();
        return;
    }
    if (m_lyricProviders)
        m_lyricProviders->test(provider);
}
