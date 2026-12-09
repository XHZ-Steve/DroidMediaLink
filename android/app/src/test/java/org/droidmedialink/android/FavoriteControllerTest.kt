package org.droidmedialink.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FavoriteControllerTest {
    @Test
    fun matchesSpotifyCollectionActions() {
        val add = FavoriteMatcher.matchAction("com.spotify.music", "ADD_TO_COLLECTION", "Save to Liked Songs", "ic_heart_outline")
        assertTrue(add.matched)
        assertEquals(false, add.favorited)

        val remove = FavoriteMatcher.matchAction("com.spotify.music", "REMOVE_FROM_COLLECTION", "Remove from Liked Songs", "ic_heart_filled")
        assertTrue(remove.matched)
        assertEquals(true, remove.favorited)
    }

    @Test
    fun matchesChinesePlayersByIconResourceName() {
        val unliked = FavoriteMatcher.matchAction("com.netease.cloudmusic", "ACTION_LOVE", "喜欢", "ic_notify_love_normal")
        assertTrue(unliked.matched)
        assertEquals(false, unliked.favorited)

        val liked = FavoriteMatcher.matchAction("com.netease.cloudmusic", "ACTION_LOVE", "喜欢", "ic_notify_love_selected")
        assertTrue(liked.matched)
        assertEquals(true, liked.favorited)

        val qqCancel = FavoriteMatcher.matchAction("com.tencent.qqmusic", "custom_fav", "取消收藏", "")
        assertTrue(qqCancel.matched)
        assertEquals(true, qqCancel.favorited)
    }

    @Test
    fun fallsBackToToggleWhenPolarityIsAmbiguous() {
        val toggle = FavoriteMatcher.matchAction("com.kugou.android", "ACTION_FAV", "红心", "ic_heart")
        assertTrue(toggle.matched)
        assertNull(toggle.favorited)
    }

    @Test
    fun rejectsNonFavoriteAndDislikeActions() {
        assertFalse(FavoriteMatcher.matchAction("com.google.android.apps.youtube.music", "THUMB_DOWN", "Dislike", "ic_thumb_down").matched)
        assertFalse(FavoriteMatcher.matchAction("com.netease.cloudmusic", "ACTION_LYRIC", "桌面歌词", "ic_lrc").matched)
        assertFalse(FavoriteMatcher.matchAction("com.tencent.qqmusic", "ACTION_REPEAT", "单曲循环", "ic_repeat").matched)
        assertFalse(FavoriteMatcher.matchAction("com.spotify.music", "ACTION_START", "Start Radio", "ic_radio").matched)
        assertFalse(FavoriteMatcher.matchAction("com.luna.music", "ACTION_HATE", "不喜欢", "ic_dislike").matched)
    }
}
