#include "Bridge.h"

#include <QCoreApplication>
#include <QFile>
#include <QFileInfo>
#include <QImage>
#include <QImageReader>
#include <QScopedValueRollback>

void Bridge::previewCoverForTest(QString path) {
    QImageReader reader(path);
    const auto size = reader.size();
    if (!size.isValid() || size.width() > 8192 || size.height() > 8192 ||
        qint64(size.width()) * size.height() > 33554432) {
        return;
    }
    const auto image = reader.read();
    if (image.isNull())
        return;
    m_coverPalette = CoverPalette::fromImage(image);
    m_artworkAccent = m_coverPalette.primary.name();
    m_artworkDigest.clear();
    m_artwork = QUrl::fromLocalFile(QFileInfo(path).absoluteFilePath()).toString();
    applyTheme();
    emit changed();
}

QString Bridge::artworkSuggestedName() const {
    const auto a = artist().trimmed();
    const auto t = title().trimmed();
    QString raw = !a.isEmpty() && !t.isEmpty() ? a + " - " + t : (!t.isEmpty() ? t : a);
    QString clean;
    clean.reserve(raw.size());
    const QString forbidden = QStringLiteral("\\/:*?\"<>|");
    for (const QChar ch : raw) {
        if (ch.unicode() >= 32 && !forbidden.contains(ch))
            clean.append(ch);
    }
    clean = clean.trimmed();
    while (clean.endsWith('.'))
        clean.chop(1);
    clean = clean.trimmed().left(120).trimmed();
    return clean.isEmpty() ? QStringLiteral("Cover") : clean;
}

QString Bridge::artworkSuffix() const {
    const auto localPath = QUrl(m_artwork).toLocalFile();
    if (!localPath.isEmpty()) {
        const auto fmt = QString::fromLatin1(QImageReader::imageFormat(localPath)).toLower();
        if (fmt == QStringLiteral("jpeg"))
            return QStringLiteral("jpg");
        if (!fmt.isEmpty())
            return fmt;
    }
    return QStringLiteral("png");
}

bool Bridge::saveArtwork(QUrl destination) {
    const auto src = QUrl(m_artwork).toLocalFile();
    const auto dst = destination.isLocalFile() ? destination.toLocalFile() : QString();
    if (src.isEmpty() || !QFileInfo::exists(src) || dst.isEmpty()) {
        emit notification(tr("Could not save cover"));
        return false;
    }
    auto srcFmt = QString::fromLatin1(QImageReader::imageFormat(src)).toLower();
    if (srcFmt == QStringLiteral("jpeg"))
        srcFmt = QStringLiteral("jpg");
    auto dstFmt = QFileInfo(dst).suffix().toLower();
    if (dstFmt == QStringLiteral("jpeg"))
        dstFmt = QStringLiteral("jpg");
    bool ok = false;
    if (!srcFmt.isEmpty() && srcFmt == dstFmt) {
        if (QFileInfo(src).canonicalFilePath() == QFileInfo(dst).canonicalFilePath() &&
            !QFileInfo(src).canonicalFilePath().isEmpty()) {
            ok = true;
        } else {
            if (QFileInfo::exists(dst))
                QFile::remove(dst);
            ok = QFile::copy(src, dst);
        }
    } else {
        const QImage image(src);
        if (!image.isNull())
            ok = image.save(dst);
    }
    emit notification(ok ? tr("Cover saved") : tr("Could not save cover"));
    return ok;
}

void Bridge::refreshCoverArt() {
    m_manualCoverIdentity.clear();
    m_coverTestService->cancel();
    m_coverTestStates.clear();
    m_coverRetry.stop();
    m_coverAttempts = 0;
    m_publishedCoverKey.clear();
    schedulePublishedCover();
    enhanceCover(true);
}

void Bridge::clearCoverArtCache() {
    cancelCoverSearch();
    m_manualCoverIdentity.clear();
    m_coverRetry.stop();
    m_coverTestService->clear();
    m_coverStates.clear();
    m_coverTestStates.clear();
    m_coverSource.clear();
    emit coverProvidersChanged();
    m_pendingCover = {};
    m_enhancedPixels = {};
    m_coverService->clear();
    m_coverRequestKey.clear();
    m_nativeArtwork = m_phoneNativeArtwork;
    m_artwork = m_phoneArtwork;
    m_artworkDigest = m_phoneArtworkDigest;
    emit changed();
    updateNative();
    m_cacheScan.start();
    emit notification(tr("Cover cache cleared"));
}

void Bridge::cancelCoverSearch() {
    m_coverSearchService->cancel();
    const bool changed = coverSearchBusy() || !m_coverSearchMatches.isEmpty();
    m_coverSearchSources.clear();
    m_coverSearchMatches.clear();
    m_coverSearchIdentity.clear();
    if (changed)
        emit coverSearchChanged();
}

void Bridge::searchCovers(QString title, QString artist, QString album) {
    cancelCoverSearch();
    title = title.trimmed().left(240);
    artist = artist.trimmed().left(160);
    album = album.trimmed().left(240);
    m_coverSearchIdentity = lyricIdentity();
    if (m_coverSearchIdentity.isEmpty() || title.isEmpty() || artist.isEmpty())
        return;
    m_coverSearchTrack = {title, artist, album, duration()};
    for (const auto &id : setting("cover/source", "netease,qq,musicbrainz").toString().split(',')) {
        if (setting("cover/providers/" + id + "/enabled", true).toBool())
            m_coverSearchSources << id;
    }
    m_coverSearchService->setBudget(setting("cover/cacheMB", 256).toInt());
    emit coverSearchChanged();
    searchNextCoverSource();
}

void Bridge::searchNextCoverSource() {
    if (m_coverSearchSources.isEmpty())
        return;
    m_coverSearchService->setPriority({m_coverSearchSources.first()});
    m_coverSearchService->request(m_coverSearchTrack, setting("cover/resolution", 1200).toInt(), false,
                                  [this](CoverArtResult result) {
                                      if (m_coverSearchIdentity != lyricIdentity()) {
                                          cancelCoverSearch();
                                          return;
                                      }
                                      if (!result.path.isEmpty())
                                          m_coverSearchMatches << result;
                                      m_coverSearchSources.removeFirst();
                                      emit coverSearchChanged();
                                      searchNextCoverSource();
                                  });
}

QVariantList Bridge::coverSearchResults() const {
    QVariantList results;
    for (const auto &match : m_coverSearchMatches) {
        results << QVariantMap{{"image", QUrl::fromLocalFile(match.path)},
                               {"source", match.source},
                               {"width", match.pixels.width()},
                               {"height", match.pixels.height()}};
    }
    return results;
}

bool Bridge::selectCoverResult(int index) {
    if (index < 0 || index >= m_coverSearchMatches.size() || m_coverSearchIdentity != lyricIdentity())
        return false;
    const auto match = m_coverSearchMatches[index];
    if (!QFileInfo::exists(match.path))
        return false;
    m_coverRetry.stop();
    m_coverService->cancel();
    m_pendingCover = {};
    m_manualCoverIdentity = m_coverSearchIdentity;
    applyEnhancedCover(match, true);
    return true;
}

void Bridge::enhanceCover(bool refresh) {
    if (!m_manualCoverIdentity.isEmpty() && m_manualCoverIdentity == lyricIdentity())
        return;
    const auto mode = setting("cover/mode", "off").toString();
    if (mode == "off" || setting("cover/phoneOnly", false).toBool()) {
        m_coverRetry.stop();
        m_pendingCover = {};
        m_coverService->cancel();
        m_coverRequestKey.clear();
        m_coverSource.clear();
        emit coverProvidersChanged();
        if (m_artwork != m_phoneArtwork) {
            m_enhancedPixels = {};
            m_nativeArtwork = m_phoneNativeArtwork;
            m_artwork = m_phoneArtwork;
            m_artworkDigest = m_phoneArtworkDigest;
            emit changed();
            updateNative();
        }
        return;
    }
    CoverArtTrack track{title(), artist(), album(), duration()};
    const int target = setting("cover/resolution", 1200).toInt();
    QStringList priority;
    for (auto id : setting("cover/source", "netease,qq,musicbrainz").toString().split(',')) {
        if (setting("cover/providers/" + id + "/enabled", true).toBool())
            priority << id;
    }
    // Metadata and the phone image can arrive in separate snapshots. Never latch
    // an incomplete identity or reuse an attempt's obsolete minimum image size.
    if (track.title.isEmpty() || track.artist.isEmpty()) {
        m_coverService->cancel();
        m_coverRequestKey.clear();
        for (auto id : priority)
            m_coverStates[id] = {{"status", "incomplete"}};
        emit coverProvidersChanged();
        return;
    }
    const auto minimum = qMax(0, qMin(m_phonePixels.width(), m_phonePixels.height()));
    const auto key =
        track.key() + QString::number(target) + mode + priority.join(',') + QString::number(minimum);
    if (!refresh && m_coverRequestKey == key)
        return;
    if (key != m_coverRetryKey) {
        m_coverRetry.stop();
        m_coverRetryKey = key;
        m_coverAttempts = 0;
    }
    m_coverService->setPriority(priority);
    m_coverService->setBudget(setting("cover/cacheMB", 256).toInt());
    m_coverRequestKey = key;
    if (minimum >= target) {
        m_coverService->cancel();
        return;
    }
    m_coverRetry.stop();
    ++m_coverAttempts;
    m_coverStates.clear();
    emit coverProvidersChanged();
    m_coverService->request(
        track, target, refresh,
        [this, key](CoverArtResult result) {
            if (key != m_coverRequestKey)
                return;
            if (result.path.isEmpty()) {
                bool transient = false;
                for (const auto &state : m_coverStates) {
                    if (QStringList{"error", "timeout", "rate-limited"}.contains(
                            state.value("status").toString()))
                        transient = true;
                }
                if (transient && m_coverAttempts < 3)
                    m_coverRetry.start(8000);
                return;
            }
            if (qMin(result.pixels.width(), result.pixels.height()) <=
                qMin(m_phonePixels.width(), m_phonePixels.height()))
                return;
            if (m_dragging) {
                m_pendingCover = result;
                return;
            }
            applyEnhancedCover(result);
        },
        minimum);
}

QVariantList Bridge::coverProviders() const {
    QVariantList rows;
    for (const auto &id : QStringList{"netease", "qq", "musicbrainz"}) {
        const auto name = id == "netease"
                              ? QCoreApplication::translate("LyricProviders", "NetEase Cloud Music")
                          : id == "qq" ? QCoreApplication::translate("LyricProviders", "QQ Music")
                                       : QStringLiteral("MusicBrainz / CAA");
        auto row = m_coverTestStates.contains(id) ? m_coverTestStates.value(id) : m_coverStates.value(id);
        row["id"] = id;
        row["name"] = name;
        row["experimental"] = id != "musicbrainz";
        row["enabledKey"] = "cover/providers/" + id + "/enabled";
        row["enabled"] = setting(row["enabledKey"].toString(), true).toBool();
        rows << row;
    }
    return rows;
}

QString Bridge::coverSource() const {
    const auto size =
        m_coverSource.isEmpty() || m_enhancedPixels.isEmpty() ? m_phonePixels : m_enhancedPixels;
    QString name = tr("Phone artwork");
    for (auto value : coverProviders()) {
        auto row = value.toMap();
        if (row["id"] == m_coverSource && !m_enhancedPixels.isEmpty())
            name = row["name"].toString();
    }
    return size.isEmpty() ? name : tr("%1 · %2×%3").arg(name).arg(size.width()).arg(size.height());
}

void Bridge::testCoverProvider(QString id) {
    if (!QStringList{"netease", "qq", "musicbrainz"}.contains(id))
        return;
    m_coverTestService->cancel();
    for (auto it = m_coverTestStates.begin(); it != m_coverTestStates.end(); ++it) {
        if (QStringList{"testing", "searching", "downloading", "decoding"}.contains(
                it.value().value("status").toString()))
            it.value()["status"] = "unknown";
    }
    CoverArtTrack track{title(), artist(), album(), duration()};
    if (track.title.isEmpty() || track.artist.isEmpty()) {
        m_coverTestStates[id] = {{"status", "incomplete"}};
        emit coverProvidersChanged();
        return;
    }
    m_coverTestService->setPriority({id});
    m_coverTestStates[id] = {{"status", "testing"}};
    emit coverProvidersChanged();
    m_coverTestService->request(track, setting("cover/resolution", 1200).toInt(), true,
                                [this](CoverArtResult) { emit coverProvidersChanged(); });
}

void Bridge::applyEnhancedCover(CoverArtResult result, bool manual) {
    if (result.path.isEmpty() || (!manual && qMin(result.pixels.width(), result.pixels.height()) <=
                                                 qMin(m_phonePixels.width(), m_phonePixels.height()))) {
        return;
    }
    if (manual || m_phoneArtwork.isEmpty()) {
        m_coverPalette = result.palette;
        m_artworkAccent = m_coverPalette.primary.name();
    }
    m_coverSource = result.source;
    m_enhancedPixels = result.pixels;
    emit coverProvidersChanged();
    m_nativeArtwork =
        result.thumbnailPath.isEmpty() ? QString() : QUrl::fromLocalFile(result.thumbnailPath).toString();
    m_artwork = QUrl::fromLocalFile(result.path).toString() +
                "?v=" + QString::fromLatin1(result.digest.toHex().left(16));
    m_artworkDigest = result.digest;
    applyTheme();
    emit changed();
    updateNative();
    qInfo() << "Cover enhancement" << result.source << "phone" << m_phonePixels << "enhanced" << result.pixels
            << "cache" << result.cached;
}

void Bridge::schedulePublishedCover() {
    const auto uri = m_media.value("artworkUri").toString();
    if (!PublishedCoverArtProvider::trusted(QUrl(uri)) || title().isEmpty()) {
        if (!m_publishedCoverKey.isEmpty()) {
            m_publishedCoverKey.clear();
            ++m_publishedCoverGeneration;
            m_publishedCover->cancel();
            m_publishedCoverDelay.stop();
        }
        return;
    }
    const auto key = title() + "\n" + artist() + "\n" + album() + "\n" +
                     m_media.value("sessionId").toString() + "\n" + uri;
    if (key == m_publishedCoverKey)
        return;
    m_publishedCoverKey = key;
    ++m_publishedCoverGeneration;
    m_publishedCover->cancel();
    m_publishedCoverAttempts = 0;
    m_publishedCoverDelay.start(500);
}

void Bridge::fetchPublishedCover() {
    if (!m_phoneArtwork.isEmpty() && qMax(m_phonePixels.width(), m_phonePixels.height()) >= 2048)
        return;
    const auto token = m_publishedCoverGeneration;
    const auto key = m_publishedCoverKey;
    ++m_publishedCoverAttempts;
    CoverArtTrack track{title(), artist(), album(), duration(), m_media.value("artworkUri").toString()};
    m_publishedCover->request(track, 2048, [this, token, key](QByteArray image, QString, bool) {
        if (token != m_publishedCoverGeneration || key != m_publishedCoverKey)
            return;
        if (image.isEmpty()) {
            if (m_publishedCoverAttempts < 3)
                m_publishedCoverDelay.start(800 * m_publishedCoverAttempts);
            return;
        }
        QScopedValueRollback<bool> original(m_fromPublishedCover, true);
        applyMedia({{"artwork", QString::fromLatin1(image.toBase64())}});
        if (setting("cover/mode", "off").toString() == "auto" &&
            qMax(m_phonePixels.width(), m_phonePixels.height()) >=
                setting("cover/resolution", 1200).toInt()) {
            m_coverService->cancel();
        }
    });
}
