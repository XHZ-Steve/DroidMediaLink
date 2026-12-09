# DroidMediaLink Repository Map

> Quick-reference module index for cross-agent navigation. Each file owns a narrow responsibility so parallel edits rarely collide.

## Top-Level Layout
- `windows/` — Windows desktop client (C++20, Qt 6 Quick/QML, Win32/C++/WinRT SMTC)
- `android/` — Android passive LAN server (Kotlin, Jetpack Compose, Material 3)
- `protocol/` — Wire protocol JSON schema (`v1.schema.json`) and test vectors
- `scripts/` — Build, packaging, resource validation (`check-resources.py`), and live test scripts
- `assets/` — Icons and vendored Lucide font/SVGs
- `docs/` — Living architecture, protocol, design system, and testing docs (`docs/archive/` holds historical milestone logs)
- `.clang-format` — C++ formatting rules (110-column limit, 4-space indent)

---

## Windows C++ (`windows/src/` & `windows/native/`)

### Bridge (`windows/src/bridge/`)
`Bridge` (`windows/src/Bridge.h`) is the QML-facing backend object, split by domain into separate translation units:
- `src/bridge/Bridge.cpp` — Lifecycle, media state (`applyMedia`), playback commands, SMTC bridge, theme accent, cache usage & directory
- `src/bridge/BridgeConnection.cpp` — WebSocket client, TLS pin & DPAPI credentials, SAS pairing, heartbeat/reconnect, mDNS discovery
- `src/bridge/BridgeLyrics.cpp` — Lyric timeline clock, phone/local/online lyric resolution, manual search/binding, cache
- `src/bridge/BridgeCover.cpp` — Cover art enhancement, published cover fetch, manual cover search, cover export (`saveArtwork`)
- `src/bridge/BridgeSettings.cpp` — Settings read/write/reset, appearance scopes, lyric & appearance presets, import/export, diagnostics
- `src/bridge/BridgeUpdates.cpp` — GitHub release version check, verified SHA-256 download, installer handoff

### Supporting Services & Schemas (`windows/src/`)
- `main.cpp` — Application startup, single-instance guard, system tray, translation loader, CLI test/audit modes
- `CoverArtProvider.h/.cpp` — Async high-resolution cover fetcher & cache
- `CoverPalette.h` — Cover color extraction for ambient background and accent
- `LyricProviders.h/.cpp` — Online lyric provider adapters (NetEase, QQ, KuGou, LRCLIB) & matching scores
- `LyricTimeline.h` — LRC/YRC/QRC/KRC/TTML parser, validation, and auxiliary line merging
- `SettingsSchema.h` / `SettingsStrings.h` / `LyricStyleSettings.h` / `FactoryDefaults.h` — Settings catalog, validation, and defaults
- `AppearanceConfig.h` / `AppearancePresets.h` — Liquid glass & ambient material parameters and built-in presets
- `NativeWindowController.h/.cpp` — Frameless Win32/QWindowKit chrome, hit-testing, fullscreen detection
- `TaskbarCapsuleController.h/.cpp` — Non-activating topmost Win32 taskbar capsule positioning, DPI anchoring, theme & fullscreen/auto-hide observer
- `TrayPerformance.h/.cpp` — Tray popup positioning & lifecycle helpers
- `ReleaseUpdate.h` — Release version comparison and asset selection helpers

### Native WinRT Bridge (`windows/native/`)
- `WindowsNative.cpp` — `WindowsNative.dll` (Windows SMTC integration)

---

## Windows QML (`windows/qml/`)

- `Main.qml` — Application shell: window chrome, page drawer transition, shortcuts, and wiring between views

### Shared Components (`windows/qml/components/`)
- `DesignTokens.qml` / `TypographyTokens.qml` — Theme colors, spacing, radii, typography
- `Motion.js` / `Icons.js` — Motion timing curves/helpers and Lucide glyph map
- `GlassMaterial.qml` / `GlassDialog.qml` / `GlassHint.qml` — Optical glass surfaces, dialogs, and tooltips
- `ActionButton.qml` / `WindowCaptionButton.qml` — Primary/icon buttons and titlebar caption controls
- `GlassField.qml` / `GlassToggle.qml` / `TrackSlider.qml` / `CapsuleProgress.qml` — Shared input & progress controls
- `TransportControls.qml` — Prev / Play-Pause / Next row shared across dock, floating player, and tray

### Home & Overlays (`windows/qml/home/`)
- `NowPlayingCanvas.qml` — 3-mode cover/metadata/lyrics layout engine and transitions
- `CoverArtwork.qml` — Crossfading artwork with shader rounded mask and click/context handlers
- `CoverContextMenu.qml` / `CoverViewerOverlay.qml` — Right-click cover menu and animated zoom viewer
- `PlaybackDock.qml` / `VolumePopup.qml` — Bottom playback dock and vertical volume popover
- `LyricView.qml` / `LyricInk.qml` — Multi-line/compact lyric renderer and word-level highlight shader
- `AmbientField.qml` — Animated cover-derived ambient background shader
- `MainDialogs.qml` — Device discovery, pairing SAS, manual lyric/cover search, update & feedback dialogs

### Settings (`windows/qml/settings/`)
- `SettingsPage.qml` — Settings coordinator, category tabs, search state, and scroll/jump logic
- `SettingsScroller.qml` / `SettingsButton.qml` / `SettingsChoice.qml` / `PinnedHeaderGlass.qml` — Settings primitives
- `SectionBlock.qml` / `LyricSubgroup.qml` / `SettingsRow.qml` — Collapsible sections, subgroups, and typed option editors
- `DevicePanel.qml` / `ProviderPanel.qml` / `AppearancePanel.qml` / `LyricPresetsPanel.qml` — Specialized domain panels
- `SettingsSearchResults.qml` — Grouped live search results view
- `SettingsColorPicker.qml` / `SettingsDialogs.qml` — HSVA color picker and confirmation/file dialogs

### Standalone Windows (`windows/qml/windows/`)
- `DesktopLyricsWindow.qml` — Floating click-through desktop lyrics overlay
- `FloatingPlayerWindow.qml` — Compact draggable/resizable mini-player
- `TaskbarCapsuleWindow.qml` — Win11 native-style 230×40 taskbar capsule overlay with hover controls, fade mask, and context menu
- `TrayPopupWindow.qml` — System tray quick-control popover

---

## Android (`android/app/src/main/java/org/droidmedialink/android/`)
- `MainActivity.kt` — Compose UI host and pairing/status screens
- `PassiveLinkService.kt` — Foreground WSS passive server, mDNS advertisement, SAS pairing
- `MediaMonitor.kt` — `NotificationListenerService` media session observer & command executor
- `MediaCommands.kt` / `PhoneLyrics.kt` / `ProtocolGuard.kt` — Media command routing, phone lyric extraction, protocol validation
- `PairingSas.kt` / `PairingStore.kt` — SAS code derivation and paired client storage
- `PermissionOnboarding.kt` / `GlassNavigation.kt` / `LucideIcon.kt` / `SettingsTransfer.kt` / `ReleaseUpdates.kt` — Onboarding, UI helpers, and updates

---

## Verification Commands
- **Resource & translation parity**: `python scripts/check-resources.py`
- **Windows tests**: `ctest --test-dir build/windows -C Release --output-on-failure`
- **Windows build**: `./scripts/build-windows.ps1 -QtPath "D:/programs/Qt/6.11.1/mingw_64"`
- **Windows package**: `./scripts/package-windows.ps1 -QtPath "D:/programs/Qt/6.11.1/mingw_64"`
