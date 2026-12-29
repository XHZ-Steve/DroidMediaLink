pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"
import "../components/Icons.js" as Icons
import "../components/Motion.js" as Motion

// Controller contract: settingsCatalog supplies flat, localized descriptors;
// values stay in the controller, and every editor commits through its public API.
Item {
    id: page
    property var controller
    property int settingsRevision: 0
    property int initialGroup: 0
    property int initialSection: 0
    property bool highContrast: false
    property bool light: false
    property bool motion: true
    property color accent: "#bac9ed"
    property color textColor: light ? "#202431" : "#f5f5fa"
    property url iconFontSource: "qrc:/icons/lucide.ttf"
    property Item materialSource: null
    property bool componentReady: false
    property real rasterScale: 1
    property real entranceOffset: 0

    readonly property bool paletteOpen: colorPicker.visible
    readonly property real motionRate: Motion.rate(controller, settingsRevision, "settings")
    readonly property real contentInset: Math.max(16, (width - 700) / 2)
    readonly property bool groupGlass: !highContrast && value("appearance/style", "liquid") === "liquid"
    readonly property string glassTone: {
        settingsRevision
        return controller ? String(controller.appearanceConfig("popup").glassTone || "auto") : "auto"
    }
    readonly property bool glassLight: glassTone === "light" ? true : glassTone === "dark" ? false : light
    readonly property color groupFill: {
        const stored = value("settings/groupFill", "auto")
        if (stored !== "auto") return stored
        if (glassLight !== light) return glassLight ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0.11, 0.13, 0.20, 0.10)
        return Qt.rgba(accent.r, accent.g, accent.b, light ? 0.12 : 0.105)
    }
    readonly property color groupBorder: {
        const stored = value("settings/groupBorder", "#00000000")
        return stored === "auto" ? "transparent" : stored
    }
    readonly property bool restartPending: controller?.restartPending === true
    readonly property real scrollContentY: contentScroll.contentItem ? contentScroll.contentItem.contentY : 0
    readonly property real categoryOffsetY: categoryOffset.y
    readonly property real activeGroupReveal: groupCaches.itemAt(activeGroup)?.reveal ?? 1

    property var collapsedSections: ({})
    property var appearanceScopes: ({})
    property var collapsedSubgroups: ({})
    property var collapsedSearchGroups: ({})
    property bool appearancePresetDialog: false
    property string selectedAppearancePresetName: ""
    property string selectedPresetName: ""
    property string presetNameAction: "save"
    property string presetRenameFrom: ""
    property int pendingGroup: initialGroup
    property int activeGroup: initialGroup
    property int activeSection: initialSection
    property string appearanceScope: "global"
    property string highlightedKey: ""
    property var expandedGroups: ({})
    property var pendingReset: ({})
    property var scrollPositions: ({})
    property string scrollKey: "0"
    property var navigationHistory: []
    property bool restoringHistory: false
    property bool sectionJumpPending: false

    signal closeRequested()
    signal desktopLyricsRequested()
    signal floatingRequested()
    signal importLyricsRequested()
    signal matchLyricsRequested()
    signal matchCoverRequested()
    signal searchDevicesRequested()
    signal forgetDeviceRequested(string url)
    signal actionRequested(string key)

    readonly property bool advancedExpanded: !!expandedGroups[activeGroup + "/" + activeSection]
    readonly property var groupNames: [
        qsTr("General"), qsTr("Devices and connection"), qsTr("Media"),
        qsTr("Lyrics"), qsTr("Appearance"), qsTr("Advanced")
    ]
    readonly property var sectionNames: [
        [qsTr("Language and localization"), qsTr("Startup and exit"), qsTr("Window behavior"), qsTr("Tray and shortcuts")],
        [qsTr("Paired devices"), qsTr("Discovery and pairing"), qsTr("Connection and reconnection"), qsTr("Network and security")],
        [qsTr("Enhanced cover sources"), qsTr("Playback controls"), qsTr("Windows SMTC"), qsTr("Volume control"), qsTr("Taskbar capsule")],
        [qsTr("Enhanced lyric sources"), qsTr("Automatic matching"), qsTr("Main lyrics"), qsTr("Desktop lyrics"), qsTr("Animation and sync"), qsTr("Translation and romanization"), qsTr("Style presets")],
        [qsTr("Theme and colors"), qsTr("Ambient background"), qsTr("Glass material"), qsTr("Fonts and motion"), qsTr("Animation speed"), qsTr("Settings groups")],
        [qsTr("Performance and rendering"), qsTr("Cache and data"), qsTr("Updates"), qsTr("Logs and diagnostics")]
    ]
    readonly property var groupKeywords: [
        "general changgui tongyong language startup window tray 通用 常规 语言 启动 窗口 托盘 快捷键",
        "device connection shebei lianjie peidui wangluo 设备 手机 连接 配对 网络 安全 重连",
        "media player volume taskbar capsule meiti bofang yinliang renwulan jiaonang 媒体 播放器 控制 音量 系统 SMTC 任务栏 胶囊",
        "lyrics geci 字幕 歌词",
        "appearance theme glass waiguan zhuti boli 外观 主题 配色 背景 玻璃 字体 动画",
        "advanced performance cache update diagnostics gaoji xingneng huancun 高级 性能 缓存 更新 日志 诊断"
    ]
    readonly property var catalog: controller ? controller.settingsCatalog : []
    readonly property bool appearanceSection: activeGroup === 4 && (activeSection === 1 || activeSection === 2)
    readonly property var appearanceSnapshot: { settingsRevision; return controller ? controller.appearanceConfig(appearanceScope) : ({}) }
    readonly property bool inherited: { settingsRevision; return controller && appearanceScope !== "global" ? controller.appearanceInherited(appearanceScope) : false }
    readonly property var providerRows: {
        settingsRevision
        const sources = controller && controller.lyricProviders ? controller.lyricProviders.slice() : []
        const order = String(value("lyrics/providerPriority", "phone,netease,qq,kugou,lrclib")).split(",")
        if (order.indexOf("phone") < 0) order.unshift("phone")
        return sources.sort(function(a, b) {
            const ai = order.indexOf(a.id), bi = order.indexOf(b.id)
            return (ai < 0 ? 100 : ai) - (bi < 0 ? 100 : bi)
        })
    }
    readonly property var coverProviderRows: {
        settingsRevision
        const sources = controller && controller.coverProviders ? controller.coverProviders.slice() : []
        const order = String(value("cover/source", "netease,qq,musicbrainz")).split(",")
        return sources.sort(function(a, b) { return order.indexOf(a.id) - order.indexOf(b.id) })
    }
    readonly property var lyricPresetRows: {
        settingsRevision
        return controller && controller.lyricPresets
             ? controller.lyricPresets.map(function(row) { return { label: row.label || row.name, value: row.name, builtIn: row.builtIn } })
             : []
    }
    readonly property var appearancePresetRows: {
        settingsRevision
        return controller && controller.appearancePresets
             ? controller.appearancePresets.map(function(row) { return { label: row.label || row.name, value: row.name, builtIn: row.builtIn } })
             : []
    }
    readonly property string effectiveAppearancePresetName: appearancePresetRows.some(function(row) { return row.value === selectedAppearancePresetName }) ? selectedAppearancePresetName : (appearancePresetRows.length ? appearancePresetRows[0].value : "")
    readonly property string effectivePresetName: lyricPresetRows.some(function(row) { return row.value === selectedPresetName }) ? selectedPresetName : (lyricPresetRows.length ? lyricPresetRows[0].value : "")
    readonly property var managedPresetRows: appearancePresetDialog ? appearancePresetRows : lyricPresetRows
    readonly property string managedPresetName: appearancePresetDialog ? effectiveAppearancePresetName : effectivePresetName
    readonly property bool selectedPresetBuiltIn: {
        for (let i = 0; i < lyricPresetRows.length; i++)
            if (lyricPresetRows[i].value === effectivePresetName) return lyricPresetRows[i].builtIn
        return true
    }
    readonly property var searchResults: {
        const query = searchField.text.trim().toLocaleLowerCase()
        if (!query) return []
        let rows = catalog.filter(function(row) { return !row.hidden })
        if (controller) controller.appearanceDescriptors.forEach(function(row) {
            rows.push({ key: "appearance/" + row.key, label: row.label, group: 4, section: row.group === "background" ? 1 : 2, advanced: row.advanced, tags: row.tags || "" })
        })
        providerRows.forEach(function(row) {
            rows.push({ key: row.enabledKey || "lyrics/providers/" + row.id + "/enabled", label: row.name, group: 3, section: 0, tags: providerCapabilities(row.capabilities) + " provider source priority 歌词源 来源 优先级" })
        })
        for (let group = 0; group < groupNames.length; group++) {
            rows.push({ key: "@group/" + group, label: groupNames[group], group: group, section: 0, navigation: true })
            sectionsForGroup(group).forEach(function(section) {
                rows.push({ key: "@section/" + group + "/" + section.index, label: section.label, group: group, section: section.index, navigation: true })
            })
        }
        const terms = query.split(/\s+/).map(normalizedSearch)
        const seen = {}
        return rows.filter(function(row) {
            if (seen[row.key]) return false
            seen[row.key] = true
            const index = normalizedSearch((row.label || "") + " " + row.key + " " + (row.tags || "") + " " + (row.help || "") + " " + groupNames[row.group] + " " + sectionTitle(row.group, row.section) + " " + groupKeywords[row.group])
            return terms.every(function(term) { return index.indexOf(term) >= 0 })
        }).slice(0, 100)
    }
    readonly property var groupedSearchResults: {
        const groups = {}
        searchResults.forEach(function(row) {
            const key = row.group + "/" + row.section
            if (!groups[key]) groups[key] = { key: key, label: groupNames[row.group] + " / " + sectionTitle(row.group, row.section), rows: [] }
            groups[key].rows.push(row)
        })
        return Object.values(groups)
    }

    function duration(ms) { return motion ? Motion.duration(ms, motionRate) : 0 }
    function offerHint(button) {
        if (!settingsHint) return
        if (button.hint.length && button.visible && (button.hovered || button.hintOnFocus && button.visualFocus)) {
            if (settingsHint.parent !== button) settingsHint.visible = false
            settingsHint.parent = button
            settingsHint.text = button.hint
            settingsHint.visible = true
        } else if (settingsHint.parent === button) {
            settingsHint.visible = false
        }
    }
    function clearHintFor(button) { if (settingsHint && settingsHint.parent === button) settingsHint.visible = false }
    function prepare(group) { const cached = groupCaches.itemAt(Math.max(0, Math.min(5, group))); if (cached) cached.visited = true }
    function requestCategory(group) { pendingGroup = group; Qt.callLater(applyCategory) }
    function applyCategory() { if (activeGroup === pendingGroup) return; activeGroup = pendingGroup; activeSection = 0; searchField.clear() }
    function animateCategory() { const interrupted = categoryMotion.running; categoryMotion.stop(); if (!interrupted) { contentScroll.opacity = 0.84; categoryOffset.y = 6 } categoryMotion.start() }
    function normalizedSearch(text) { return String(text).toLocaleLowerCase().replace(/[\s_-]+/g, "") }
    function value(key, fallback) { settingsRevision; return controller ? controller.setting(key, fallback) : fallback }
    function save(key, input) { if (controller) controller.setSetting(key, input) }
    function scheduleJump() { jumpTimer.restart() }
    function openColorPicker(row) { colorPicker.choose(row) }
    function openCacheFolderDialog() { settingsDialogs.openCacheFolder() }
    function openExportDialog() { settingsDialogs.openExport() }
    function openImportDialog() { settingsDialogs.openImport() }
    function requestDeletePreset(appearance) { appearancePresetDialog = appearance === true; settingsDialogs.openPresetDelete() }
    function requestResetLyrics(scope) { pendingReset = { kind: "lyrics", scope: scope }; settingsDialogs.openReset() }

    function optionArrival(item, phase, spacing) {
        if (phase >= 1) return 1
        const top = Math.max(0, contentTop(item) - contentScroll.contentItem.contentY)
        const delay = Math.min(0.58, top / Math.max(1, contentScroll.height) * spacing)
        return Math.max(0, Math.min(1, (phase - delay) / 0.42))
    }
    function arrivalOffset(progress, offset) {
        const remaining = 1 - progress
        return offset * remaining * remaining * (remaining - 1.6 * progress)
    }
    function sectionTitle(group, section) {
        for (let i = 0; i < catalog.length; i++)
            if (catalog[i].group === group && catalog[i].section === section && catalog[i].sectionLabel) return catalog[i].sectionLabel
        return sectionNames[group] && sectionNames[group][section] ? sectionNames[group][section] : qsTr("Other options")
    }
    function sectionsForGroup(group) {
        const indexes = (sectionNames[group] || []).map(function(_, i) { return i })
        catalog.forEach(function(row) { if (row.group === group && indexes.indexOf(row.section) < 0) indexes.push(row.section) })
        indexes.sort(function(a, b) { return a - b })
        return indexes.map(function(index) { return { index: index, label: sectionTitle(group, index) } })
    }
    function isCollapsed(group, section) { return !!collapsedSections[group + "/" + section] }
    function setSectionExpanded(group, section, expanded) { const state = Object.assign({}, collapsedSections); state[group + "/" + section] = !expanded; collapsedSections = state }
    function advancedFor(group, section) { return !!expandedGroups[group + "/" + section] }
    function setAdvanced(group, section, expanded) { const state = Object.assign({}, expandedGroups); state[group + "/" + section] = expanded; expandedGroups = state }
    function expandAdvanced() { setAdvanced(activeGroup, activeSection, true) }
    function toggleAdvanced() { setAdvanced(activeGroup, activeSection, !advancedExpanded) }
    function rowsFor(group, section) {
        return catalog.filter(function(row) {
            return !row.hidden && row.group === group && row.section === section
                && (!row.advanced || advancedFor(group, section))
                && row.key !== "lyrics/providerPriority" && row.key !== "cover/source"
                && !(String(row.key).indexOf("cover/providers/") === 0 && String(row.key).endsWith("/enabled"))
                && !(String(row.key).indexOf("lyrics/providers/") === 0 && String(row.key).endsWith("/enabled"))
        })
    }
    function subgroupsFor(group, section) {
        const keys = []
        rowsFor(group, section).forEach(function(row) { if (row.subgroup && keys.indexOf(row.subgroup) < 0) keys.push(row.subgroup) })
        const names = {
            layout: qsTr("Typography"), current: qsTr("Current line"), inactive: qsTr("Other lines"),
            word: qsTr("Word highlighting"), scroll: qsTr("Scrolling"),
            translation: qsTr("Translation"), romanization: qsTr("Romanization")
        }
        return keys.map(function(key) {
            let label = names[key] || key
            for (let i = 0; i < catalog.length; i++)
                if (catalog[i].group === group && catalog[i].section === section && catalog[i].subgroup === key && catalog[i].subgroupLabel) { label = catalog[i].subgroupLabel; break }
            return { key: key, label: label }
        })
    }
    function subgroupCollapsed(group, section, key) { const val = collapsedSubgroups[group + "/" + section + "/" + key]; return val === undefined ? key !== "layout" : val }
    function setSubgroupExpanded(group, section, key, expanded) { const state = Object.assign({}, collapsedSubgroups); state[group + "/" + section + "/" + key] = !expanded; collapsedSubgroups = state }
    function parameterDescriptors(section, includeAdvanced) {
        if (!controller) return []
        return controller.appearanceDescriptors.filter(function(row) {
            return (row.group === (section === 1 ? "background" : "glass") || row.group === "rendering") && (includeAdvanced || !row.advanced)
        })
    }
    function scopeChoices(section) {
        return section === 1
             ? [{ label: qsTr("Global"), value: "global" }, { label: qsTr("Main background"), value: "background" }]
             : [{ label: qsTr("Global"), value: "global" }, { label: qsTr("Playback dock"), value: "dock" }, { label: qsTr("Popups"), value: "popup" }, { label: qsTr("Floating player"), value: "floating" }, { label: qsTr("Desktop lyrics"), value: "desktop" }]
    }
    function scopeFor(section) { return appearanceScopes[String(section)] || "global" }
    function setScope(section, scope) { const state = Object.assign({}, appearanceScopes); state[String(section)] = scope; appearanceScopes = state; activeSection = section; appearanceScope = scope }
    function rememberPosition() { if (visible && !restoreScroll.running && contentScroll.contentItem) scrollPositions[scrollKey] = contentScroll.contentItem.contentY }
    function rememberCategory() { rememberPosition(); highlightedKey = ""; restoreScroll.restart() }
    function navigate(group, section) {
        pendingGroup = Math.max(0, Math.min(5, group)); activeGroup = pendingGroup; activeSection = Math.max(0, section)
        setSectionExpanded(activeGroup, activeSection, true); searchField.clear()
        if (visible) sectionJump.restart(); else sectionJumpPending = true
    }
    function goBack() {
        if (!navigationHistory.length) return
        const history = navigationHistory.slice(); const key = Number(history.pop())
        navigationHistory = history; restoringHistory = true; activeGroup = key; activeSection = 0; searchField.clear()
    }
    function jumpTo(row) {
        navigate(row.group, row.section)
        if (row.advanced) expandAdvanced()
        if (row.subgroup) setSubgroupExpanded(row.group, row.section, row.subgroup, true)
        highlightedKey = row.key; jumpTimer.restart(); highlightTimer.restart()
    }
    function findNamed(item, name) {
        if (item.objectName === name) return item
        const children = item.children || []
        for (let i = 0; i < children.length; i++) { const match = findNamed(children[i], name); if (match) return match }
        return null
    }
    function contentTop(item) { let top = 0; for (let node = item; node && node !== contentColumn; node = node.parent) top += node.y; return top }
    function headerSpace(item) { let height = 0; for (let node = item.parent; node && node !== contentColumn; node = node.parent) height += node.stickyHeaderHeight || 0; return height }
    function pinOffset(group, header, inset) {
        const scroll = contentScroll.contentItem.contentY
        return Math.max(0, Math.min(scroll + inset - contentTop(group) - header.y, group.height - header.y - header.height))
    }
    function revealItem(target) {
        if (!target || !contentScroll.contentItem) return
        const point = target.mapToItem(contentColumn, 0, 0)
        const flick = contentScroll.contentItem
        flick.contentY = Math.max(0, Math.min(point.y - 12 - headerSpace(target), Math.max(0, flick.contentHeight - flick.height)))
    }
    function scrollForCollapse(group, header, inset, bodyHeight, pinned) {
        const flick = contentScroll.contentItem
        const anchor = pinned ? contentTop(group) + header.y - inset : flick.contentY
        const target = Math.max(0, Math.min(anchor, flick.contentHeight - flick.height - bodyHeight))
        if (Math.abs(target - flick.contentY) < 0.5) return
        flick.cancelFlick(); headerReturn.stop()
        if (motion) { headerReturn.to = target; headerReturn.start() } else flick.contentY = target
    }
    function scrollToKey(key) {
        const container = findNamed(contentColumn, "section-" + activeGroup + "/" + activeSection) || contentColumn
        let target = String(key).indexOf("@") === 0 ? container : findNamed(container, "setting-" + key)
        if (key === "cover/source" || String(key).indexOf("cover/providers/") === 0) target = findNamed(container, "coverProviderList")
        if (key === "lyrics/providerPriority") target = findNamed(container, "lyricProviderList")
        if (!target && String(key).indexOf("lyrics/providers/") === 0) target = findNamed(container, "provider-enabled-" + String(key).split("/")[2])
        revealItem(target); if (target) target.forceActiveFocus()
    }
    function resetSection(group, section, scope) { pendingReset = group === 4 && (section === 1 || section === 2) ? { kind: "appearance", scope: scope } : { kind: "section", group: group, section: section }; settingsDialogs.openReset() }
    function resetCurrent() { resetSection(activeGroup, activeSection, appearanceScope) }
    function moveProvider(from, to, covers) {
        const rows = (covers ? coverProviderRows : providerRows).slice(); to = Math.max(0, Math.min(rows.length - 1, to))
        if (from < 0 || from >= rows.length || from === to) return
        const moved = rows.splice(from, 1)[0]; rows.splice(to, 0, moved)
        save(covers ? "cover/source" : "lyrics/providerPriority", rows.map(function(row) { return row.id }).join(","))
    }
    function providerCapabilities(capabilities) {
        const labels = { search: qsTr("Search"), line: qsTr("Line timing"), word: qsTr("Word timing"), translation: qsTr("Translation"), romanization: qsTr("Romanization") }
        return (capabilities || []).map(function(key) { return labels[key] || key }).join(" · ")
    }
    function providerStatus(status) {
        const labels = {
            unknown: "", testing: qsTr("Testing"), available: qsTr("Available"), empty: qsTr("No lyrics"),
            error: qsTr("Unavailable"), "rate-limited": qsTr("Rate limited"), searching: qsTr("Searching"),
            downloading: qsTr("Downloading"), decoding: qsTr("Decoding"), timeout: qsTr("Timed out"),
            small: qsTr("Not larger than phone artwork"), incomplete: qsTr("Waiting for song metadata")
        }
        return labels[status] === undefined ? status : labels[status]
    }
    function providerName(id) {
        for (let i = 0; i < providerRows.length; i++) if (providerRows[i].id === id) return providerRows[i].name
        return id === "local" ? qsTr("Local lyrics") : id === "phone" ? qsTr("Phone lyrics") : id || qsTr("None")
    }
    function validPresetName(input, oldName) {
        const name = String(input).trim()
        return name.length > 0 && name.length <= 64 && !/[\x00-\x1f\\/]/.test(name)
            && !managedPresetRows.some(function(row) { return row.value === name && row.value !== oldName })
    }
    function editPresetName(action, appearance) {
        appearancePresetDialog = appearance === true; presetNameAction = action
        presetRenameFrom = action === "rename" ? managedPresetName : ""
        settingsDialogs.openPresetName()
    }
    function runAction(row) {
        const action = row.action || row.key
        switch (action) {
        case "desktopLyrics": desktopLyricsRequested(); break
        case "floating": floatingRequested(); break
        case "importLyrics": importLyricsRequested(); break
        case "matchLyrics": matchLyricsRequested(); break
        case "searchDevices": searchDevicesRequested(); break
        case "disconnect": controller.disconnectDevice(); break
        case "retryLyrics": controller.fetchLyrics(); break
        case "checkUpdates":
            if (controller.availableUpdateVersion && controller.availableUpdateVersion.length > 0)
                controller.installUpdate()
            else
                controller.checkUpdates()
            break
        case "exportSettings": settingsDialogs.openExport(); break
        case "importSettings": settingsDialogs.openImport(); break
        case "exportDiagnostics": settingsDialogs.openDiagnostics(); break
        case "refreshCoverArt": controller.refreshCoverArt(); break
        case "clearCoverArtCache": controller.clearCoverArtCache(); break
        case "clearLyricsCache": settingsDialogs.openClearCache(); break
        case "resetSettings": pendingReset = { kind: "all" }; settingsDialogs.openReset(); break
        case "quit": Qt.quit(); break
        default: actionRequested(action); break
        }
    }

    onInitialGroupChanged: if (componentReady) navigate(initialGroup, 0)
    onInitialSectionChanged: if (componentReady) navigate(activeGroup, initialSection)
    onActiveGroupChanged: if (componentReady) { rememberCategory(); if (motion && visible) animateCategory() }
    onVisibleChanged: {
        if (!componentReady) return
        if (visible) {
            if (sectionJumpPending) { sectionJumpPending = false; sectionJump.restart() }
            else if (!sectionJump.running) restoreScroll.restart()
        } else {
            settingsHint.visible = false; categoryMotion.stop(); contentScroll.opacity = 1; categoryOffset.y = 0
        }
    }
    onActiveSectionChanged: if (activeGroup === 4) appearanceScope = scopeFor(activeSection)
    onAppearanceScopeChanged: {
        if (activeGroup !== 4) return
        const state = Object.assign({}, appearanceScopes); state[String(activeSection)] = appearanceScope; appearanceScopes = state
    }
    Component.onCompleted: { componentReady = true; if (initialGroup || initialSection) navigate(initialGroup, initialSection) }

    DesignTokens { id: tokens; light: page.light; glassTone: page.glassTone; motion: page.motion; motionRate: page.motionRate; accent: page.accent }
    FontLoader { id: lucide; source: page.iconFontSource }
    GlassHint {
        id: settingsHint; objectName: "settingsGlassHint"; parent: page
        materialSource: page.materialSource; liquid: page.groupGlass
        light: page.light; motion: page.motion; foreground: page.textColor; surface: tokens.elevated
        glassTone: page.glassTone
    }

    Timer { interval: 350; running: page.componentReady; repeat: false; onTriggered: page.prepare(0) }
    Timer { id: jumpTimer; interval: 0; onTriggered: Qt.callLater(function() { page.scrollToKey(page.highlightedKey) }) }
    Timer { id: highlightTimer; interval: 2200; onTriggered: page.highlightedKey = "" }
    Timer {
        id: restoreScroll; interval: 0
        onTriggered: {
            const key = String(page.activeGroup)
            if (key !== page.scrollKey) {
                if (!page.restoringHistory) page.navigationHistory = page.navigationHistory.concat([page.scrollKey]).slice(-40)
                page.scrollKey = key
            }
            page.restoringHistory = false
            if (page.highlightedKey) { jumpTimer.restart(); return }
            if (page.sectionJumpPending || sectionJump.running) return
            if (contentScroll.contentItem) contentScroll.contentItem.contentY = Math.max(0, Math.min(page.scrollPositions[key] || 0, Math.max(0, contentScroll.contentItem.contentHeight - contentScroll.contentItem.height)))
        }
    }
    Timer {
        id: sectionJump; interval: 60
        onTriggered: Qt.callLater(function() {
            if (page.highlightedKey) { jumpTimer.restart(); return }
            const target = page.findNamed(contentColumn, "section-" + page.activeGroup + "/" + page.activeSection)
            if (target) page.revealItem(target)
        })
    }
    NumberAnimation { id: headerReturn; target: contentScroll.contentItem; property: "contentY"; duration: tokens.fast; easing.type: Easing.OutCubic }
    Shortcut { sequence: "Alt+Left"; enabled: page.visible && page.navigationHistory.length > 0; onActivated: page.goBack() }

    Loader {
        anchors.fill: parent; anchors.leftMargin: Math.max(0, page.contentInset - 20); anchors.rightMargin: anchors.leftMargin
        active: page.materialSource !== null && page.value("appearance/style", "standard") === "liquid"
        sourceComponent: GlassMaterial {
            rasterScale: page.rasterScale
            anchors.fill: parent; sourceItem: page.materialSource; glassEnabled: true; active: page.visible; motion: false
            dark: !page.light; backdropColor: tokens.base; cornerRadius: 24
            configuration: ({ glassTone: page.glassTone, glassOpacity: 0.025, glassBlur: 1.6, glassRefraction: 0.18, glassDistortion: 0.4, glassDispersion: 0, glassEdgeGlow: 0.05, glassShadow: 0, glassRadius: 24, glassMotion: false, quality: 0 })
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: page.contentInset; anchors.rightMargin: anchors.leftMargin
        anchors.topMargin: 16; anchors.bottomMargin: 12; spacing: 14
        transform: Translate { y: page.entranceOffset }

        RowLayout {
            Layout.fillWidth: true; spacing: 12
            SettingsButton {
                page: page; tokens: tokens; objectName: "settingsBack"
                text: Icons.glyph("arrow-left"); font.family: lucide.name
                implicitWidth: 38; implicitHeight: 38; capsule: true; frosted: true
                Accessible.name: qsTr("Back"); onClicked: page.closeRequested()
            }
            Label { text: qsTr("Settings"); font.family: tokens.family; font.pixelSize: tokens.heading; color: page.textColor; Layout.fillWidth: true }
            SettingsButton {
                page: page; tokens: tokens; objectName: "restartSettingsInfo"; visible: page.restartPending
                text: Icons.glyph("info"); font.family: lucide.name; font.pixelSize: 16
                hint: qsTr("Some settings need a restart to take effect."); hintOnFocus: true; Accessible.name: hint
            }
            SettingsButton {
                page: page; tokens: tokens; objectName: "restartSettingsNow"; visible: page.restartPending
                text: qsTr("Restart now"); capsule: true; frosted: true; checked: true
                onClicked: page.controller.restartApplication()
            }
        }

        GlassField {
            id: searchField; objectName: "settingsSearch"
            tokens: tokens; foreground: page.textColor; accent: page.accent; light: page.light; translucent: true
            Layout.fillWidth: true; placeholderText: qsTr("Search settings"); Accessible.name: placeholderText
        }

        Flow {
            Layout.fillWidth: true; spacing: 6
            Repeater {
                model: page.groupNames
                SettingsButton {
                    required property int index; required property string modelData
                    page: page; tokens: tokens; objectName: "settings-category-" + index
                    text: modelData; capsule: true; frosted: true; checked: page.activeGroup === index
                    onClicked: page.requestCategory(index)
                }
            }
        }

        SettingsSearchResults {
            id: resultsScroll
            page: page; tokens: tokens; iconFontFamily: lucide.name
            visible: searchField.text.trim().length > 0
            Layout.fillWidth: true; Layout.fillHeight: true
        }

        SettingsScroller {
            id: contentScroll; objectName: "settingsScroll"; tokens: tokens
            transform: Translate { id: categoryOffset }
            visible: !resultsScroll.visible; Layout.fillWidth: true; Layout.fillHeight: true
            contentHeight: contentColumn.height
            ColumnLayout {
                id: contentColumn; width: contentScroll.availableWidth - 12; spacing: 10
                Repeater {
                    id: groupCaches; model: 6
                    Loader {
                        id: groupCache; required property int index
                        property bool visited: false
                        objectName: "settings-group-cache-" + index
                        Layout.fillWidth: true; visible: page.activeGroup === index
                        active: visited; asynchronous: true
                        property real reveal: 0
                        function startArrival() {
                            if (!visible || status !== Loader.Ready || reveal !== 0 || arrivalMotion.running) return
                            if (page.motion) arrivalMotion.start(); else reveal = 1
                        }
                        NumberAnimation { id: arrivalMotion; target: groupCache; property: "reveal"; from: 0; to: 1; duration: page.duration(440) }
                        onVisibleChanged: if (visible) { visited = true; startArrival() }
                        Component.onCompleted: if (visible) visited = true
                        onLoaded: if (page.activeGroup === index) { restoreScroll.restart(); sectionJump.restart(); if (page.highlightedKey) jumpTimer.restart(); startArrival() }
                        sourceComponent: ColumnLayout {
                            width: groupCache.width; spacing: 10
                            Repeater {
                                model: page.sectionsForGroup(groupCache.index)
                                SectionBlock {
                                    required property var modelData
                                    page: page; tokens: tokens; iconFontFamily: lucide.name
                                    groupIndex: groupCache.index; sectionIndex: modelData.index
                                    groupReveal: groupCache.reveal
                                }
                            }
                        }
                    }
                }
                Item { Layout.fillWidth: true; implicitHeight: 20 }
            }
        }
    }

    ParallelAnimation {
        id: categoryMotion
        NumberAnimation { target: contentScroll; property: "opacity"; to: 1; duration: page.duration(150); easing.type: Easing.OutCubic }
        NumberAnimation { target: categoryOffset; property: "y"; to: 0; duration: page.duration(190); easing.type: Easing.OutCubic }
    }

    SettingsColorPicker { id: colorPicker; page: page; tokens: tokens }
    SettingsDialogs { id: settingsDialogs; page: page; tokens: tokens }
}
