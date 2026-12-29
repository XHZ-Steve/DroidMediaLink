# Changelog

## 1.3.2 — 2026-12-29

- Add ambient fluid background transition curve control (`backgroundTransitionCurve`), 3D cover perspective/hover tilt, base tilt angle/direction, physical frosted cover sheen shader with simulated light direction/elevation, layered cover shadows, and single-element analytical SDF anti-aliasing for tilted cover edges.
- Optimize dark-mode Liquid Glass rendering (removing milky haze and harsh edges), add recessed smoked-glass top groove and liquid highlight on the capsule progress bar, refine the Play/Pause button with elastic press feedback, and add an independent Control Tone (`theme/controlTone`: auto / dark / light) option under Appearance → Theme and colors with bright accent extraction and synced control styling.
- Add native Windows taskbar thumbnail preview media control buttons (`ITaskbarList3`: Previous / Play-Pause / Next / Favorite) with high-DPI icons following the Windows taskbar theme and track tooltip.
- Fix progress bar seek twitch on click/drag with optimistic seek hold/rollback, fix scrolled long-lyric L-shaped layout return mask clipping, and refine fullscreen expanded-lyrics cover/lyrics balance (38.2% / 61.8% golden ratio with centered cover).
- Windows and Android report 1.3.2, and Android uses build 8.

## 1.3.1 — 2026-12-09

- Switch taskbar capsule lyrics to the same timeline-synchronized S-curve scrolling as the home view and continuous 3-slot line rolling in Original mode; keep the title stationary in Single-line mode and elide the next line in Original mode.
- Add taskbar capsule frame-rate limit (60 fps default), performance mode (no animations, timeline-synced character stepping), low-res phone cover binding to eliminate HD swap flicker, and GPU/polling optimizations.
- Add fullscreen and borderless windowed fullscreen auto-hide detection for the taskbar capsule.
- Fix update checks behind rate-limited proxies/VPNs via official GitHub web redirect + `SHA256SUMS.txt` fallback on both Windows and Android, and replace the Windows checking popup with an inline button spinner that switches to an Update button when a newer release is found.
- Fix Android Lint API 28 guard on `Icon.getResId()`. Windows and Android report 1.3.1, and Android uses build 7.

## 1.3.0 — 2026-12-09

- Add Windows 11 native-style Taskbar Capsule overlay anchored to `Shell_TrayWnd` with hover controls, GPU fade mask, hover title marquee, Lyric Mode (Original / Translation / Single-line), long-line handling, customizable size/offsets, and dedicated Media → Taskbar capsule settings.
- Add cross-brand Android remote favorite support (3-tier Rating / PlaybackState CustomAction / Notification.Action with icon fill state detection) and synced heart buttons across the main dock, tray popup, floating player, taskbar capsule, and `Ctrl+Shift+F` shortcut with optimistic state protection and pending confirmation lock.
- Improve home layout switching transitions with unified single-LyricView masking, per-layout element/overall scale controls, smooth title size tweening, and expanded lyric typography ranges including negative line-height.
- Sanitize NetEase structured JSON credit lines in both parsed and cached lyrics, prefer synced lyrics over untimed fallback across providers, and render untimed lyrics in a dedicated static line-by-line view without focus or seek-on-click.
- Add cover artwork right-click menu (View cover / Save cover), full-bar floating lyrics drag handle, and updated bilingual README showcases.
- Windows and Android report 1.3.0, and Android uses build 6.

## 1.2.0 — 2026-11-19

- Add manual cover search with previews and improved title, artist and edition matching.
- Keep lyric text aligned while preserving glow and prevent seeking through the lyric mask. Show a dedicated message for instrumentals.
- Add collapsible settings search groups, frosted sticky headers, a redesigned color picker and a restart prompt for pending settings.
- Add overall and per-category animation speeds, refined settings transitions and graphics controls.
- Improve cover palette extraction for dark artwork, DPI scaling, Android media state and Windows SMTC timeline synchronization.
- Use the renamed GitHub repository for update checks. Windows and Android report 1.2.0, and Android uses build 5.

## Android 1.1.0 build 4 — 2026-11-15

- Read the installed package version from Android; increment versionCode to 4 and show the version/build in settings.
- Keep release notes collapsed by default, present bounded readable text when expanded, and label the action Update.
- Use a native Toast for no-update results; reject APKs with non-advancing build codes or mismatched release versions.
- Verified a data-preserving upgrade from 0.1.0 (1) to 1.1.0 (4) on PLU110 and the real GitHub no-update Toast.

## 1.1.0 — 2026-11-15 · v1.1

- Promote the current 64 validated Windows appearance/lyric/media preferences to factory defaults; preserve existing profiles and exclude identities, network addresses and window positions.
- Compare normalized stable GitHub release versions on both platforms; confirm, download, verify SHA-256 and launch the platform installation flow.
- Fluid fill lighting, independent light-field softness, optical glass preset and styled confirmation dialogs.
- Rewrite bilingual READMEs around the application, available functionality, direct downloads and setup.

### Included preview improvements

- Preview4: aligned lyric ink and per-layout title/lyrics/artwork offsets; three alignment presets; timeline-synchronized long-line scrolling, delayed loading feedback and lyric fade-in; more perceptible ambient flow with hidden-window pause.

- Preview3: draggable cover-provider order and independent real-fetch diagnostics; bounded source deadlines, cooldown fallback and transient retries; invalidate incomplete/late-image requests safely.

- Preview2: experimental NetEase and QQ cover sources, configurable priority/enable switches, conservative catalogue matching, source-separated caches and automatic fallback.

- Optional MusicBrainz/CAA high-resolution covers with conservative matching, asynchronous decode, bounded song/album cache, phone-only fallback and quality settings.
- Preserve bounded Android original cover pixels, compare local metadata URIs and deduplicate artwork transmission; no Android artwork network fetching.
- Keep source service limits, rights notices and exact verification limitations in docs/high-resolution-covers.md.


## 1.0.0 — 2026-11-13

- Android-to-Windows authenticated LAN media synchronization, playback control and SMTC artwork.
- Automatic multi-source lyrics, player-published phone lyrics and translation supplementation.
- Ambient artwork colors, optional Liquid Glass, capsule Dock and transparent desktop widgets.
- Persistent settings, current factory preferences and drag-time UI refresh suspension.
- Real-device screenshots and Windows demonstration in bilingual READMEs.


## 0.1.0 — development build

- Android passive TLS/WebSocket service, NSD advertisement and media-session callbacks.
- Explicit phone pairing, certificate pinning, revocable encrypted credentials.
- Windows Qt Quick UI, control bridge, local progress interpolation and native SMTC DLL.
- Local lyrics import, optional LRCLIB queries, settings and runtime translations.
- Protocol schema/vectors, build scripts, portable/installer packaging and CI.

This entry describes implemented code, not blanket completion of the product
acceptance matrix. See `docs/testing.md` and `docs/known-limitations.md` for
executed verification and remaining gaps.

## Release note template

Version / date / exact commit:

- Changes:
- Tested Windows versions / Android devices:
- Known limitations:
- APK signing certificate fingerprint:
- Windows signing publisher (or unsigned):
- Artifact names / SHA-256:
- Dependency/license updates:

## Connection and interface refinement (local test build)

- Device-name discovery and address deduplication; select and compare the same code on both screens, then approve on Android. Removed manual address, fingerprint and code-entry forms.
- Internal SAS commitment/reveal and certificate-bound identities; expired/cancelled attempts do not establish trust, saved credentials stay pinned.
- First-run Android media/battery/startup recommendations; no Android settings search field.
- Optional actual Backdrop AGSL and Qt liquidglass shader materials while retaining native interaction controls.
- Fixed persisted boolean settings and QML value conversion; persistent category navigation and adaptive layouts.
- Independent compact rounded tray menu works while the main window is hidden; left activation only opens the main window.
- Explicit LAN proxy bypass and verified TLS1.2 phone-link compatibility for portable Schannel.
