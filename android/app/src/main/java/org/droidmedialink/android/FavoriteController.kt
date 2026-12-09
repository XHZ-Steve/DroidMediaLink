package org.droidmedialink.android

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.media.MediaMetadata
import android.media.Rating
import android.media.session.MediaController
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.service.notification.StatusBarNotification
import android.util.Log
import java.util.concurrent.ConcurrentHashMap

/**
 * Pure matching and state-inference engine for Android music players'
 * heart / favorite actions across CustomAction and Notification.Action.
 */
object FavoriteMatcher {
    data class MatchResult(
        val matched: Boolean,
        val favorited: Boolean? = null, // null = toggle-only (state unknown)
        val score: Int = 0
    )

    private val excludedTokens = setOf(
        "dislike", "disliked", "thumbsdown", "thumbdown", "hate", "trash", "delete",
        "close", "dismiss", "cancel", "lyric", "lyrics", "lrc", "desktop",
        "repeat", "shuffle", "loop", "mode", "speed", "equalizer", "eq",
        "share", "download", "comment", "comments", "radio", "playlist", "queue",
        "album", "artist", "timer", "sleep", "cast", "more", "menu", "settings", "next", "prev", "previous", "play", "pause"
    )

    private val excludedPhrases = listOf(
        "不感兴趣", "不喜欢", "拉黑", "踩", "歌词", "桌面", "关闭", "循环", "随机",
        "模式", "倍速", "音效", "分享", "下载", "评论", "歌单", "播放列表", "电台", "定时", "上一", "下一"
    )

    private val positiveTokens = setOf(
        "favorite", "favourite", "favorited", "favourited", "unfavorite", "unfavourite",
        "fav", "unfav", "heart", "hearted", "unheart",
        "like", "liked", "unlike", "love", "loved", "unlove",
        "star", "starred", "unstar", "collect", "collected", "uncollect",
        "thumbup", "thumbsup"
    )

    private val positivePhrases = listOf(
        "红心", "我喜欢", "取消喜欢", "已喜欢", "喜欢",
        "取消收藏", "已收藏", "收藏", "移出喜欢", "移除收藏", "添加到喜欢", "点赞",
        "add_to_collection", "remove_from_collection", "liked_songs", "thumbs_up", "thumb_up"
    )

    private val strongTrueTokens = setOf(
        "remove", "unlike", "unlove", "unfav", "unfavorite", "unfavourite", "unstar", "uncollect", "unheart",
        "filled", "fill", "solid", "selected", "checked", "active", "red", "pink"
    )

    private val strongTruePhrases = listOf(
        "取消喜欢", "取消收藏", "移出喜欢", "移除收藏", "已喜欢", "已收藏", "已点赞",
        "remove_from_collection", "remove from"
    )

    private val strongFalseTokens = setOf(
        "add", "save", "outline", "outlined", "border", "empty", "hollow",
        "unselected", "unchecked", "normal", "default", "idle", "white", "gray", "grey", "unliked", "unloved"
    )

    private val strongFalsePhrases = listOf(
        "未喜欢", "未收藏", "添加到喜欢", "加入收藏", "加入我喜欢",
        "add_to_collection", "add to", "save to", "not_liked", "not_loved"
    )

    private val weakTrueTokens = setOf(
        "liked", "loved", "favorited", "favourited", "starred", "collected", "hearted"
    )

    internal fun tokenize(raw: String): Set<String> {
        if (raw.isBlank()) return emptySet()
        // Split camelCase and non-alphanumeric boundaries so "start" never matches "star".
        val spaced = raw.replace(Regex("([a-z0-9])([A-Z])"), "$1 $2")
        return spaced.lowercase()
            .split(Regex("[^a-z0-9]+"))
            .filter { it.isNotEmpty() }
            .toSet()
    }

    fun matchAction(
        packageName: String,
        actionId: String,
        label: String,
        iconResName: String
    ): MatchResult {
        val combined = "$actionId $label $iconResName"
        val lower = combined.lowercase()
        val tokens = tokenize(combined)

        // Special-case phrases like "取消喜欢" contain "取消" (not excluded) vs "不喜欢" (excluded).
        if (excludedPhrases.any { lower.contains(it) }) return MatchResult(false)
        // Only reject "cancel" if it's NOT paired with a favorite token.
        val hardExcluded = tokens.intersect(excludedTokens - "cancel")
        if (hardExcluded.isNotEmpty()) {
            // Allow Spotify/Media3 "ADD_TO_COLLECTION" or similar, never allow "dislike"/"lyric"/etc.
            if (hardExcluded.any { it != "more" }) return MatchResult(false)
        }

        val hasPositiveToken = tokens.any { it in positiveTokens }
        val hasPositivePhrase = positivePhrases.any { lower.contains(it) }
        if (!hasPositiveToken && !hasPositivePhrase) return MatchResult(false)

        val strongTrue = strongTruePhrases.any { lower.contains(it) } || tokens.any { it in strongTrueTokens }
        val strongFalse = strongFalsePhrases.any { lower.contains(it) } || tokens.any { it in strongFalseTokens }
        val weakTrue = tokens.any { it in weakTrueTokens }

        val inferredState: Boolean? = when {
            strongTrue && !strongFalse -> true
            strongFalse && !strongTrue -> false
            !strongTrue && !strongFalse && weakTrue -> true
            else -> null
        }

        var score = 10
        if (inferredState != null) score += 5
        if (iconResName.isNotBlank()) score += 2
        if (packageName.isNotBlank()) score += 1
        return MatchResult(matched = true, favorited = inferredState, score = score)
    }
}

data class NotificationActionSnapshot(
    val title: String,
    val iconResName: String,
    val pendingIntent: PendingIntent,
    val isActivity: Boolean
)

/**
 * Caches active media notification actions from NotificationListenerService
 * so L3 fallback can inspect/trigger non-Activity favorite actions without extra permissions.
 */
object NotificationActionStore {
    private val byToken = ConcurrentHashMap<MediaSession.Token, List<NotificationActionSnapshot>>()
    private val byPackage = ConcurrentHashMap<String, List<NotificationActionSnapshot>>()
    private val iconNameCache = ConcurrentHashMap<String, String>()
    private val iconFillCache = ConcurrentHashMap<String, Int>() // 1 = filled/red, 0 = outline, -1 = unknown

    fun resolveIconName(context: Context, packageName: String, resId: Int): String {
        if (resId == 0 || packageName.isBlank()) return ""
        val cacheKey = "$packageName:$resId"
        iconNameCache[cacheKey]?.let { return it }
        val name = runCatching {
            context.packageManager.getResourcesForApplication(packageName).getResourceEntryName(resId)
        }.getOrDefault("")
        iconNameCache[cacheKey] = name
        return name
    }

    /**
     * Infers whether a heart icon drawable is filled/red (favorited=true) or hollow outline (favorited=false)
     * by rasterizing it once into a tiny 16x16 bitmap and checking center opacity + warm red chroma.
     */
    fun inferIconFilled(context: Context, packageName: String, resId: Int): Boolean? {
        if (resId == 0 || packageName.isBlank()) return null
        val cacheKey = "$packageName:$resId"
        iconFillCache[cacheKey]?.let { cached ->
            return when (cached) {
                1 -> true
                0 -> false
                else -> null
            }
        }
        val inferred: Boolean? = runCatching {
            val res = context.packageManager.getResourcesForApplication(packageName)
            val drawable = res.getDrawable(resId, null) ?: return@runCatching null
            val size = 16
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            try {
                val canvas = Canvas(bmp)
                drawable.setBounds(0, 0, size, size)
                drawable.draw(canvas)
                var totalOpaque = 0
                var redOpaque = 0
                var centerAlphaSum = 0
                var centerCount = 0
                for (y in 0 until size) {
                    for (x in 0 until size) {
                        val px = bmp.getPixel(x, y)
                        val a = Color.alpha(px)
                        if (a >= 64) {
                            totalOpaque++
                            val r = Color.red(px)
                            val g = Color.green(px)
                            val b = Color.blue(px)
                            if (r >= 150 && (r - g) >= 45 && (r - b) >= 30) redOpaque++
                        }
                        if (x in 6..9 && y in 6..9) {
                            centerAlphaSum += a
                            centerCount++
                        }
                    }
                }
                if (totalOpaque < 6) return@runCatching null
                val centerMeanAlpha = centerAlphaSum / maxOf(1, centerCount)
                val redRatio = redOpaque.toFloat() / totalOpaque.toFloat()
                when {
                    redRatio >= 0.25f -> true
                    centerMeanAlpha >= 150 -> true
                    centerMeanAlpha <= 45 -> false
                    else -> null
                }
            } finally {
                bmp.recycle()
            }
        }.getOrNull()
        iconFillCache[cacheKey] = when (inferred) {
            true -> 1
            false -> 0
            null -> -1
        }
        return inferred
    }

    fun update(context: Context, sbn: StatusBarNotification): Boolean {
        val notification = sbn.notification ?: return false
        val actions = notification.actions
        val token = readMediaToken(notification)
        val isMedia = token != null || notification.category == Notification.CATEGORY_TRANSPORT
        if (!isMedia) return false
        if (actions.isNullOrEmpty()) {
            if (token != null) byToken.remove(token)
            return true
        }
        val snapshots = actions.mapNotNull { action ->
            val intent = action.actionIntent ?: return@mapNotNull null
            val iconResId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                runCatching { action.getIcon()?.resId ?: 0 }.getOrDefault(0)
            } else {
                0
            }
            val iconName = resolveIconName(context, sbn.packageName, iconResId)
            val isActivity = if (Build.VERSION.SDK_INT >= 31) {
                runCatching { intent.isActivity }.getOrDefault(false)
            } else {
                false
            }
            NotificationActionSnapshot(
                title = action.title?.toString().orEmpty(),
                iconResName = iconName,
                pendingIntent = intent,
                isActivity = isActivity
            )
        }
        if (token != null) {
            byToken[token] = snapshots
            byPackage[sbn.packageName] = snapshots
        } else {
            byPackage[sbn.packageName] = snapshots
        }
        return true
    }

    fun remove(sbn: StatusBarNotification): Boolean {
        val notification = sbn.notification
        val token = notification?.let { readMediaToken(it) }
        val isMedia = token != null || notification?.category == Notification.CATEGORY_TRANSPORT
        if (!isMedia) return false
        if (token != null) byToken.remove(token)
        byPackage.remove(sbn.packageName)
        return true
    }

    fun syncAll(context: Context, notifications: Array<StatusBarNotification>?) {
        byToken.clear()
        byPackage.clear()
        notifications?.forEach { update(context, it) }
    }

    fun actionsFor(controller: MediaController): List<NotificationActionSnapshot> {
        return byToken[controller.sessionToken] ?: byPackage[controller.packageName].orEmpty()
    }

    @Suppress("DEPRECATION")
    private fun readMediaToken(notification: Notification): MediaSession.Token? {
        return runCatching {
            if (Build.VERSION.SDK_INT >= 33) {
                notification.extras?.getParcelable(Notification.EXTRA_MEDIA_SESSION, MediaSession.Token::class.java)
            } else {
                notification.extras?.getParcelable(Notification.EXTRA_MEDIA_SESSION) as? MediaSession.Token
            }
        }.getOrNull()
    }
}

/**
 * Three-tier favorite capability detector and executor:
 *   L1: Standard MediaSession Rating (RATING_HEART / RATING_THUMB_UP_DOWN)
 *   L2: PlaybackState.CustomAction (Android 13+ primary channel)
 *   L3: Notification.Action PendingIntent fallback (non-Activity only)
 */
object FavoriteController {
    enum class Channel { NONE, RATING_HEART, RATING_THUMB, CUSTOM_ACTION, NOTIFICATION_ACTION }

    data class Capability(
        val supported: Boolean,
        val favoriteKnown: Boolean,
        val favorited: Boolean,
        val channel: Channel,
        val customAction: PlaybackState.CustomAction? = null,
        val notificationAction: NotificationActionSnapshot? = null
    ) {
        companion object {
            val Unsupported = Capability(false, false, false, Channel.NONE)
        }
    }

    private const val TAG = "DroidMediaLink.Fav"

    @Volatile
    private var lastToggleAtMs: Long = 0L

    @Volatile
    private var lastInspectLog: String = ""

    private fun logInspectOnce(summary: String) {
        if (summary != lastInspectLog) {
            lastInspectLog = summary
            Log.i(TAG, summary)
        }
    }

    fun inspect(context: Context, controller: MediaController): Capability {
        val metadata = controller.metadata
        if (metadata?.getString(MediaMetadata.METADATA_KEY_TITLE).isNullOrBlank()) {
            return Capability.Unsupported
        }
        val state = controller.playbackState
        val actions = state?.actions ?: 0L

        val customActions = state?.customActions.orEmpty()
        val notifActions = NotificationActionStore.actionsFor(controller)
        val customDesc = customActions.joinToString("; ") { a ->
            val icon = NotificationActionStore.resolveIconName(context, controller.packageName, a.icon)
            "${a.action}|${a.name}|$icon"
        }
        val notifDesc = notifActions.joinToString("; ") { a ->
            "${a.title}|${a.iconResName}|act=${a.isActivity}"
        }

        // L1: Standard Rating channel (Heart or Thumb Up/Down)
        val rating = runCatching { metadata.getRating(MediaMetadata.METADATA_KEY_USER_RATING) }.getOrNull()
        if ((actions and PlaybackState.ACTION_SET_RATING) != 0L) {
            if (controller.ratingType == Rating.RATING_HEART || rating?.ratingStyle == Rating.RATING_HEART) {
                val known = rating?.ratingStyle == Rating.RATING_HEART && rating.isRated
                val fav = known && rating.hasHeart()
                logInspectOnce("pkg=${controller.packageName} -> L1 RATING_HEART known=$known fav=$fav")
                return Capability(true, known, fav, Channel.RATING_HEART)
            }
            if (controller.ratingType == Rating.RATING_THUMB_UP_DOWN || rating?.ratingStyle == Rating.RATING_THUMB_UP_DOWN) {
                val known = rating?.ratingStyle == Rating.RATING_THUMB_UP_DOWN && rating.isRated
                val fav = known && rating.isThumbUp()
                logInspectOnce("pkg=${controller.packageName} -> L1 RATING_THUMB known=$known fav=$fav")
                return Capability(true, known, fav, Channel.RATING_THUMB)
            }
        }

        // L2: PlaybackState.CustomAction channel
        var bestCustom: Pair<PlaybackState.CustomAction, FavoriteMatcher.MatchResult>? = null
        for (action in customActions) {
            val iconName = NotificationActionStore.resolveIconName(context, controller.packageName, action.icon)
            val result = FavoriteMatcher.matchAction(
                packageName = controller.packageName,
                actionId = action.action.orEmpty(),
                label = action.name?.toString().orEmpty(),
                iconResName = iconName
            )
            if (result.matched && (bestCustom == null || result.score > bestCustom.second.score)) {
                bestCustom = action to result
            }
        }
        if (bestCustom != null) {
            val (action, match) = bestCustom
            val iconName = NotificationActionStore.resolveIconName(context, controller.packageName, action.icon)
            val inferredFav = match.favorited ?: NotificationActionStore.inferIconFilled(context, controller.packageName, action.icon)
            logInspectOnce("pkg=${controller.packageName} -> L2 CUSTOM action=${action.action} name=${action.name} icon=$iconName(${action.icon}) known=${inferredFav != null} fav=$inferredFav | allCustom=[$customDesc] | allNotif=[$notifDesc]")
            return Capability(
                supported = true,
                favoriteKnown = inferredFav != null,
                favorited = inferredFav == true,
                channel = Channel.CUSTOM_ACTION,
                customAction = action
            )
        }

        // L3: Notification.Action PendingIntent fallback (non-Activity only)
        var bestNotif: Pair<NotificationActionSnapshot, FavoriteMatcher.MatchResult>? = null
        for (action in notifActions) {
            if (action.isActivity) continue
            val result = FavoriteMatcher.matchAction(
                packageName = controller.packageName,
                actionId = "",
                label = action.title,
                iconResName = action.iconResName
            )
            if (result.matched && (bestNotif == null || result.score > bestNotif.second.score)) {
                bestNotif = action to result
            }
        }
        if (bestNotif != null) {
            val (action, match) = bestNotif
            logInspectOnce("pkg=${controller.packageName} -> L3 NOTIF title=${action.title} icon=${action.iconResName} known=${match.favorited != null} fav=${match.favorited} | allCustom=[$customDesc] | allNotif=[$notifDesc]")
            return Capability(
                supported = true,
                favoriteKnown = match.favorited != null,
                favorited = match.favorited == true,
                channel = Channel.NOTIFICATION_ACTION,
                notificationAction = action
            )
        }

        logInspectOnce("pkg=${controller.packageName} -> NONE ratingType=${controller.ratingType} actions=$actions | allCustom=[$customDesc] | allNotif=[$notifDesc]")
        return Capability.Unsupported
    }

    fun execute(context: Context, controller: MediaController, desiredFavorite: Boolean): String? {
        val cap = inspect(context, controller)
        Log.i(TAG, "execute pkg=${controller.packageName} desired=$desiredFavorite channel=${cap.channel} known=${cap.favoriteKnown} cur=${cap.favorited}")
        if (!cap.supported) return "unsupported"

        // Idempotent guard when state is known: never double-toggle into the wrong state.
        if (cap.favoriteKnown && cap.favorited == desiredFavorite) {
            Log.i(TAG, "execute skipped (idempotent match)")
            return null
        }

        // Debounce toggle-only channels to prevent rapid accidental double-toggles.
        if (!cap.favoriteKnown) {
            val now = SystemClock.elapsedRealtime()
            if (now - lastToggleAtMs < 500L) {
                Log.i(TAG, "execute debounced")
                return null
            }
            lastToggleAtMs = now
        }

        val controls = controller.transportControls
        return when (cap.channel) {
            Channel.RATING_HEART -> {
                controls.setRating(Rating.newHeartRating(desiredFavorite))
                null
            }
            Channel.RATING_THUMB -> {
                controls.setRating(Rating.newThumbRating(desiredFavorite))
                null
            }
            Channel.CUSTOM_ACTION -> {
                val action = cap.customAction ?: return "unsupported"
                Log.i(TAG, "sending CustomAction action=${action.action} name=${action.name} extras=${action.extras}")
                controls.sendCustomAction(action, action.extras ?: Bundle.EMPTY)
                null
            }
            Channel.NOTIFICATION_ACTION -> {
                val action = cap.notificationAction ?: return "unsupported"
                if (action.isActivity) return "unsupported"
                Log.i(TAG, "sending NotificationAction title=${action.title} icon=${action.iconResName}")
                try {
                    action.pendingIntent.send()
                    null
                } catch (e: PendingIntent.CanceledException) {
                    Log.w(TAG, "NotificationAction PendingIntent canceled", e)
                    "media_unavailable"
                }
            }
            Channel.NONE -> "unsupported"
        }
    }
}
