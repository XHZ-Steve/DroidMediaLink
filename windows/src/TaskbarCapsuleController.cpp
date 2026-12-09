#include "TaskbarCapsuleController.h"

#include <QCoreApplication>
#include <QCursor>
#include <QGuiApplication>
#include <QMetaObject>
#include <QScreen>
#include <cmath>

#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>

namespace {
QPointer<TaskbarCapsuleController> g_capsuleObserver;

void CALLBACK capsuleWinEventProc(HWINEVENTHOOK, DWORD event, HWND hwnd, LONG object, LONG, DWORD, DWORD) {
    if (!g_capsuleObserver)
        return;
    if (event == EVENT_OBJECT_LOCATIONCHANGE && object != OBJID_WINDOW)
        return;
    if (event == EVENT_OBJECT_LOCATIONCHANGE) {
        const HWND fg = GetForegroundWindow();
        const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
        if (hwnd != fg && hwnd != tray)
            return;
    }
    if (event == EVENT_OBJECT_REORDER && object != OBJID_WINDOW)
        return;
    const bool zOrderEvent = (event == EVENT_SYSTEM_FOREGROUND || event == EVENT_OBJECT_REORDER ||
                              event == EVENT_SYSTEM_CAPTUREEND);
    QMetaObject::invokeMethod(
        g_capsuleObserver,
        [zOrderEvent]() {
            if (!g_capsuleObserver)
                return;
            g_capsuleObserver->refreshVisibilityState();
            if (zOrderEvent) {
                g_capsuleObserver->applyWindowStyles();
                for (int delayMs : {40, 140, 320}) {
                    QTimer::singleShot(delayMs, g_capsuleObserver, []() {
                        if (g_capsuleObserver) {
                            g_capsuleObserver->refreshVisibilityState();
                            g_capsuleObserver->applyWindowStyles();
                        }
                    });
                }
            }
            g_capsuleObserver->reposition();
        },
        Qt::QueuedConnection);
}

bool isDesktopShellClass(HWND hwnd) {
    wchar_t cls[128]{};
    if (!GetClassNameW(hwnd, cls, 128))
        return false;
    return wcscmp(cls, L"Shell_TrayWnd") == 0 ||
           wcscmp(cls, L"Shell_SecondaryTrayWnd") == 0 ||
           wcscmp(cls, L"Progman") == 0 ||
           wcscmp(cls, L"WorkerW") == 0 ||
           wcscmp(cls, L"NotifyIconOverflowWindow") == 0 ||
           wcscmp(cls, L"TopLevelWindowForOverflowXamlIsland") == 0 ||
           wcscmp(cls, L"Windows.UI.Core.CoreWindow") == 0 ||
           wcscmp(cls, L"Xaml_WindowedPopupClass") == 0 ||
           wcscmp(cls, L"ControlCenterWindow") == 0 ||
           wcscmp(cls, L"XamlExplorerHostIslandWindow") == 0 ||
           wcscmp(cls, L"Shell_InputSwitchTopLevelWindow") == 0;
}

bool isDesktopShellProcess(DWORD pid) {
    if (!pid)
        return false;
    HANDLE proc = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
    if (!proc)
        return false;
    wchar_t path[MAX_PATH * 2]{};
    DWORD len = MAX_PATH * 2;
    const BOOL ok = QueryFullProcessImageNameW(proc, 0, path, &len);
    CloseHandle(proc);
    if (!ok || len == 0)
        return false;
    const wchar_t *name = wcsrchr(path, L'\\');
    name = name ? (name + 1) : path;
    return _wcsicmp(name, L"explorer.exe") == 0 ||
           _wcsicmp(name, L"StartMenuExperienceHost.exe") == 0 ||
           _wcsicmp(name, L"ShellExperienceHost.exe") == 0 ||
           _wcsicmp(name, L"SearchHost.exe") == 0 ||
           _wcsicmp(name, L"ShellHost.exe") == 0;
}

QScreen *screenForMonitor(HMONITOR monitor) {
    MONITORINFOEXW mi{};
    mi.cbSize = sizeof(mi);
    if (monitor && GetMonitorInfoW(monitor, &mi)) {
        const QString deviceName = QString::fromWCharArray(mi.szDevice);
        for (QScreen *screen : QGuiApplication::screens()) {
            if (screen && screen->name() == deviceName)
                return screen;
        }
    }
    return QGuiApplication::primaryScreen();
}
} // namespace

TaskbarCapsuleController::TaskbarCapsuleController(QObject *parent) : QObject(parent) {
    m_taskbarCreatedMsg = RegisterWindowMessageW(L"TaskbarCreated");
    m_pollTimer.setInterval(500);
    connect(&m_pollTimer, &QTimer::timeout, this, [this]() {
        if (!m_active)
            return;
        refreshVisibilityState();
        if (HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr)) {
            if (tray != static_cast<HWND>(m_ownerTrayHwnd))
                attachTaskbarOwner();
            RECT r{};
            if (GetWindowRect(tray, &r)) {
                const QRect physical(r.left, r.top, r.right - r.left, r.bottom - r.top);
                if (physical != m_lastTaskbarPhysical) {
                    m_lastTaskbarPhysical = physical;
                    reposition();
                }
            }
        }
        if (m_window && m_window->isVisible() && !m_shouldAutoHide && isBelowTaskbar())
            ensureTopmost();
    });
}

TaskbarCapsuleController::~TaskbarCapsuleController() {
    detachTaskbarOwner();
    removeHooks();
    if (QCoreApplication::instance())
        QCoreApplication::instance()->removeNativeEventFilter(this);
}

void TaskbarCapsuleController::setWindow(QQuickWindow *window) {
    if (m_window == window)
        return;
    m_window = window;
    if (m_window) {
        connect(m_window, &QWindow::visibleChanged, this, [this](bool visible) {
            if (visible) {
                applyWindowStyles();
                reposition();
                ensureTopmost();
            }
        });
        connect(m_window, &QWindow::screenChanged, this, [this](QScreen *) {
            if (m_active)
                reposition();
        });
        connect(m_window, &QWindow::widthChanged, this, [this](int) {
            if (m_active && !m_dragging)
                reposition();
        });
        connect(m_window, &QWindow::heightChanged, this, [this](int) {
            if (m_active && !m_dragging)
                reposition();
        });
    }
    emit windowChanged();
    if (m_complete && m_window) {
        applyWindowStyles();
        if (m_active)
            reposition();
    }
}

void TaskbarCapsuleController::setActive(bool active) {
    if (m_active == active)
        return;
    m_active = active;
    emit activeChanged();
    if (m_active) {
        installHooks();
        refreshSystemTheme();
        refreshVisibilityState();
        applyWindowStyles();
        reposition();
        m_pollTimer.start();
    } else {
        m_pollTimer.stop();
        removeHooks();
        detachTaskbarOwner();
        if (m_dragging) {
            m_dragging = false;
            emit draggingChanged();
        }
    }
}

void TaskbarCapsuleController::setAnchor(const QString &anchor) {
    const QString normalized =
        (anchor == QStringLiteral("center") || anchor == QStringLiteral("right")) ? anchor : QStringLiteral("left");
    if (m_anchor == normalized)
        return;
    m_anchor = normalized;
    emit layoutChanged();
    if (m_complete && m_active && !m_dragging)
        reposition();
}

void TaskbarCapsuleController::setOffsetX(int offsetX) {
    if (m_offsetX == offsetX)
        return;
    m_offsetX = offsetX;
    emit layoutChanged();
    if (m_complete && m_active && !m_dragging)
        reposition();
}

void TaskbarCapsuleController::setOffsetY(int offsetY) {
    if (m_offsetY == offsetY)
        return;
    m_offsetY = offsetY;
    emit layoutChanged();
    if (m_complete && m_active && !m_dragging)
        reposition();
}

void TaskbarCapsuleController::setHideOnFullscreen(bool hideOnFullscreen) {
    if (m_hideOnFullscreen == hideOnFullscreen)
        return;
    m_hideOnFullscreen = hideOnFullscreen;
    emit hideOnFullscreenChanged();
    if (m_complete && m_active)
        refreshVisibilityState();
}

void TaskbarCapsuleController::componentComplete() {
    m_complete = true;
    if (QCoreApplication::instance())
        QCoreApplication::instance()->installNativeEventFilter(this);
    connectScreens();
    refreshSystemTheme();
    refreshVisibilityState();
    if (m_window)
        applyWindowStyles();
    if (m_active) {
        installHooks();
        reposition();
        m_pollTimer.start();
    }
}

void TaskbarCapsuleController::connectScreens() {
    auto *guiApp = qobject_cast<QGuiApplication *>(QCoreApplication::instance());
    if (!guiApp)
        return;
    auto bindScreen = [this](QScreen *screen) {
        if (!screen)
            return;
        connect(screen, &QScreen::geometryChanged, this, [this](const QRect &) {
            if (m_active && !m_dragging)
                reposition();
        }, Qt::UniqueConnection);
        connect(screen, &QScreen::logicalDotsPerInchChanged, this, [this](qreal) {
            if (m_active && !m_dragging)
                reposition();
        }, Qt::UniqueConnection);
    };
    for (QScreen *screen : guiApp->screens())
        bindScreen(screen);
    connect(guiApp, &QGuiApplication::screenAdded, this, [this, bindScreen](QScreen *screen) {
        bindScreen(screen);
        if (m_active && !m_dragging)
            reposition();
    }, Qt::UniqueConnection);
    connect(guiApp, &QGuiApplication::screenRemoved, this, [this](QScreen *) {
        if (m_active && !m_dragging)
            reposition();
    }, Qt::UniqueConnection);
}

void TaskbarCapsuleController::installHooks() {
    g_capsuleObserver = this;
    if (!m_foregroundHook) {
        m_foregroundHook = SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
                                           capsuleWinEventProc, 0, 0,
                                           WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    }
    if (!m_locationHook) {
        m_locationHook = SetWinEventHook(EVENT_OBJECT_LOCATIONCHANGE, EVENT_OBJECT_LOCATIONCHANGE, nullptr,
                                         capsuleWinEventProc, 0, 0,
                                         WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    }
    if (!m_reorderHook) {
        m_reorderHook = SetWinEventHook(EVENT_OBJECT_REORDER, EVENT_OBJECT_REORDER, nullptr,
                                        capsuleWinEventProc, 0, 0,
                                        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    }
    if (!m_captureHook) {
        m_captureHook = SetWinEventHook(EVENT_SYSTEM_CAPTUREEND, EVENT_SYSTEM_CAPTUREEND, nullptr,
                                        capsuleWinEventProc, 0, 0,
                                        WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS);
    }
}

void TaskbarCapsuleController::removeHooks() {
    if (m_foregroundHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_foregroundHook));
        m_foregroundHook = nullptr;
    }
    if (m_locationHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_locationHook));
        m_locationHook = nullptr;
    }
    if (m_reorderHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_reorderHook));
        m_reorderHook = nullptr;
    }
    if (m_captureHook) {
        UnhookWinEvent(static_cast<HWINEVENTHOOK>(m_captureHook));
        m_captureHook = nullptr;
    }
    if (g_capsuleObserver == this)
        g_capsuleObserver = nullptr;
}

void TaskbarCapsuleController::attachTaskbarOwner() {
    if (!m_window || !m_window->handle())
        return;
    const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    if (!hwnd || !tray)
        return;
    if (reinterpret_cast<HWND>(GetWindowLongPtrW(hwnd, GWLP_HWNDPARENT)) != tray) {
        // Owner relationship (NOT SetParent): keeps top-level DirectComposition RHI
        // intact while binding Z-order directly above Shell_TrayWnd across Win11 bands.
        SetWindowLongPtrW(hwnd, GWLP_HWNDPARENT, reinterpret_cast<LONG_PTR>(tray));
    }
    m_ownerTrayHwnd = tray;
}

void TaskbarCapsuleController::detachTaskbarOwner() {
    if (m_window && m_window->handle()) {
        const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
        if (hwnd)
            SetWindowLongPtrW(hwnd, GWLP_HWNDPARENT, 0);
    }
    m_ownerTrayHwnd = nullptr;
}

void TaskbarCapsuleController::applyWindowStyles() {
    if (!m_window)
        return;
    const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    if (!hwnd)
        return;
    LONG_PTR style = GetWindowLongPtrW(hwnd, GWL_STYLE);
    style &= ~(WS_CAPTION | WS_THICKFRAME | WS_BORDER | WS_DLGFRAME | WS_SYSMENU | WS_MINIMIZEBOX | WS_MAXIMIZEBOX);
    style |= WS_POPUP;
    SetWindowLongPtrW(hwnd, GWL_STYLE, style);

    LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
    exStyle |= (WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
    exStyle &= ~WS_EX_APPWINDOW;
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, exStyle);
    if (m_active)
        attachTaskbarOwner();
    ensureTopmost();
}

void TaskbarCapsuleController::showNoActivate() {
    if (!m_window)
        return;
    if (!m_window->isVisible())
        m_window->setVisible(true);
    applyWindowStyles();
    reposition();
    ensureTopmost();
}

void TaskbarCapsuleController::ensureTopmost() {
    if (!m_window || !m_window->handle())
        return;
    const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    if (!hwnd)
        return;
    const UINT flags = SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_NOOWNERZORDER;
    if (isBelowTaskbar()) {
        // Force DWM to re-promote above Shell_TrayWnd when already marked WS_EX_TOPMOST.
        SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0, flags | SWP_NOREDRAW);
    }
    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, flags);
}

bool TaskbarCapsuleController::isBelowTaskbar() const {
    if (!m_window || !m_window->handle())
        return false;
    const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    if (!hwnd || !tray)
        return false;
    // Walk windows above ours (GW_HWNDPREV); if Shell_TrayWnd appears above us,
    // our capsule has been pushed underneath the taskbar.
    for (HWND cur = GetWindow(hwnd, GW_HWNDPREV); cur != nullptr; cur = GetWindow(cur, GW_HWNDPREV)) {
        if (cur == tray)
            return true;
    }
    return false;
}

TaskbarCapsuleController::TaskbarMetrics TaskbarCapsuleController::queryTaskbarMetrics() const {
    TaskbarMetrics result;
    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    if (!tray) {
        if (QScreen *primary = QGuiApplication::primaryScreen()) {
            const QRect geom = primary->geometry();
            result.valid = true;
            result.screenLogical = geom;
            result.taskbarLogical = QRect(geom.left(), geom.bottom() - 47, geom.width(), 48);
            result.dpr = primary->devicePixelRatio();
        }
        return result;
    }

    RECT trayRect{};
    if (!GetWindowRect(tray, &trayRect))
        return result;

    const HMONITOR monitor = MonitorFromWindow(tray, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (!GetMonitorInfoW(monitor, &mi))
        return result;

    QScreen *screen = screenForMonitor(monitor);
    if (!screen)
        return result;

    double dpr = screen->devicePixelRatio();
    if (dpr <= 0.0)
        dpr = 1.0;

    const QRect screenGeom = screen->geometry();
    const int logicalX = screenGeom.left() + qRound((trayRect.left - mi.rcMonitor.left) / dpr);
    const int logicalY = screenGeom.top() + qRound((trayRect.top - mi.rcMonitor.top) / dpr);
    const int logicalW = qMax(1, qRound((trayRect.right - trayRect.left) / dpr));
    const int logicalH = qMax(1, qRound((trayRect.bottom - trayRect.top) / dpr));

    result.valid = true;
    result.taskbarLogical = QRect(logicalX, logicalY, logicalW, logicalH);
    result.screenLogical = screenGeom;
    result.dpr = dpr;
    return result;
}

QPoint TaskbarCapsuleController::computeClampedPosition(const TaskbarMetrics &metrics, int offX, int offY) const {
    const int capW = m_window ? qMax(1, m_window->width()) : 230;
    const int capH = m_window ? qMax(1, m_window->height()) : 40;
    const QRect &tb = metrics.taskbarLogical;
    const QRect &scr = metrics.screenLogical;

    double baseX = tb.left() + 8.0;
    if (m_anchor == QStringLiteral("center"))
        baseX = tb.left() + (tb.width() - capW) * 0.5;
    else if (m_anchor == QStringLiteral("right"))
        baseX = tb.left() + tb.width() - capW - 8.0;

    const double baseY = tb.top() + (tb.height() - capH) * 0.5;

    const int minX = scr.left();
    const int maxX = qMax(minX, scr.left() + scr.width() - capW);
    const int minY = scr.top();
    const int maxY = qMax(minY, scr.top() + scr.height() - capH);

    const int finalX = qBound(minX, qRound(baseX + offX), maxX);
    const int finalY = qBound(minY, qRound(baseY + offY), maxY);
    return QPoint(finalX, finalY);
}

void TaskbarCapsuleController::reposition() {
    if (!m_window)
        return;
    const int logicalW = qMax(1, m_window->property("capsuleWidth").toInt() > 0
                                     ? m_window->property("capsuleWidth").toInt()
                                     : 230);
    const int logicalH = qMax(1, m_window->property("capsuleHeight").toInt() > 0
                                     ? m_window->property("capsuleHeight").toInt()
                                     : 40);

    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    const HWND hwnd = m_window->handle() ? reinterpret_cast<HWND>(m_window->winId()) : nullptr;
    if (tray && hwnd) {
        RECT trayRect{};
        const HMONITOR monitor = MonitorFromWindow(tray, MONITOR_DEFAULTTOPRIMARY);
        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (GetWindowRect(tray, &trayRect) && GetMonitorInfoW(monitor, &mi)) {
            QScreen *screen = screenForMonitor(monitor);
            double dpr = screen ? screen->devicePixelRatio() : 1.0;
            if (dpr <= 0.0)
                dpr = 1.0;

            const int physW = qMax(1, qRound(logicalW * dpr));
            const int physH = qMax(1, qRound(logicalH * dpr));
            const int trayW = trayRect.right - trayRect.left;
            const int trayH = trayRect.bottom - trayRect.top;

            double baseX = trayRect.left + 8.0 * dpr;
            if (m_anchor == QStringLiteral("center"))
                baseX = trayRect.left + (trayW - physW) * 0.5;
            else if (m_anchor == QStringLiteral("right"))
                baseX = trayRect.left + trayW - physW - 8.0 * dpr;

            const double baseY = trayRect.top + (trayH - physH) * 0.5;

            const int minX = mi.rcMonitor.left;
            const int maxX = qMax(minX, static_cast<int>(mi.rcMonitor.right) - physW);
            const int minY = mi.rcMonitor.top;
            const int maxY = qMax(minY, static_cast<int>(mi.rcMonitor.bottom) - physH);

            const int physX = qBound(minX, qRound(baseX + m_offsetX * dpr), maxX);
            const int physY = qBound(minY, qRound(baseY + m_offsetY * dpr), maxY);

            SetWindowPos(hwnd, HWND_TOPMOST, physX, physY, physW, physH,
                         SWP_NOACTIVATE | SWP_NOOWNERZORDER);
            return;
        }
    }

    const TaskbarMetrics metrics = queryTaskbarMetrics();
    if (!metrics.valid)
        return;
    const QPoint pos = computeClampedPosition(metrics, m_offsetX, m_offsetY);
    if (m_window->size() != QSize(logicalW, logicalH))
        m_window->resize(logicalW, logicalH);
    if (m_window->position() != pos)
        m_window->setPosition(pos);
}

void TaskbarCapsuleController::refreshSystemTheme() {
    DWORD value = 0;
    DWORD size = sizeof(value);
    bool light = false;
    const LONG status = RegGetValueW(
        HKEY_CURRENT_USER,
        L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
        L"SystemUsesLightTheme",
        RRF_RT_REG_DWORD,
        nullptr,
        &value,
        &size);
    if (status == ERROR_SUCCESS)
        light = (value != 0);
    if (light != m_systemUsesLightTheme) {
        m_systemUsesLightTheme = light;
        emit themeChanged();
    }
}

bool TaskbarCapsuleController::isForegroundFullscreen() const {
    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    const HMONITOR trayMonitor = tray ? MonitorFromWindow(tray, MONITOR_DEFAULTTOPRIMARY) : nullptr;

    auto isWindowCoveringMonitor = [&](HWND hwnd) -> bool {
        if (!hwnd || hwnd == GetDesktopWindow() || hwnd == GetShellWindow() || !IsWindowVisible(hwnd) ||
            IsIconic(hwnd) || isDesktopShellClass(hwnd))
            return false;
        DWORD cloaked = 0;
        if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked, sizeof(cloaked))) && cloaked != 0)
            return false;
        const LONG_PTR exStyle = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
        if ((exStyle & (WS_EX_TOOLWINDOW | WS_EX_TRANSPARENT)) != 0)
            return false;
        DWORD pid = 0;
        GetWindowThreadProcessId(hwnd, &pid);
        if (pid == GetCurrentProcessId() || isDesktopShellProcess(pid))
            return false;

        const HMONITOR winMonitor = MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        if (trayMonitor && winMonitor != trayMonitor)
            return false;

        MONITORINFO mi{};
        mi.cbSize = sizeof(mi);
        if (!GetMonitorInfoW(winMonitor, &mi))
            return false;

        RECT rect{};
        if (FAILED(DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, &rect, sizeof(rect))))
            GetWindowRect(hwnd, &rect);

        constexpr LONG tol = 2;
        const bool coversMonitor = rect.left <= mi.rcMonitor.left + tol && rect.top <= mi.rcMonitor.top + tol &&
                                   rect.right >= mi.rcMonitor.right - tol && rect.bottom >= mi.rcMonitor.bottom - tol;
        if (!coversMonitor)
            return false;

        // Distinguish true fullscreen / borderless windowed fullscreen from a normal maximized window
        // (maximized windows stop at mi.rcWork, leaving the taskbar uncovered).
        const bool taskbarAtBottomOrSide =
            (mi.rcWork.bottom < mi.rcMonitor.bottom - 8) || (mi.rcWork.top > mi.rcMonitor.top + 8) ||
            (mi.rcWork.left > mi.rcMonitor.left + 8) || (mi.rcWork.right < mi.rcMonitor.right - 8);
        if (taskbarAtBottomOrSide) {
            const bool coversTaskbar =
                (mi.rcWork.bottom < mi.rcMonitor.bottom - 8 && rect.bottom > mi.rcWork.bottom + 8) ||
                (mi.rcWork.top > mi.rcMonitor.top + 8 && rect.top < mi.rcWork.top - 8) ||
                (mi.rcWork.left > mi.rcMonitor.left + 8 && rect.left < mi.rcWork.left - 8) ||
                (mi.rcWork.right < mi.rcMonitor.right - 8 && rect.right > mi.rcWork.right + 8);
            if (!coversTaskbar)
                return false;
        }
        return true;
    };

    const HWND fg = GetForegroundWindow();
    if (fg && !isDesktopShellClass(fg)) {
        DWORD fgPid = 0;
        GetWindowThreadProcessId(fg, &fgPid);
        if (fgPid != GetCurrentProcessId() && !isDesktopShellProcess(fgPid)) {
            QUERY_USER_NOTIFICATION_STATE state = QUNS_ACCEPTS_NOTIFICATIONS;
            if (SUCCEEDED(SHQueryUserNotificationState(&state))) {
                if (state == QUNS_RUNNING_D3D_FULL_SCREEN || state == QUNS_PRESENTATION_MODE)
                    return true;
            }
            if (isWindowCoveringMonitor(fg))
                return true;
        }
    }

    // Also detect borderless windowed fullscreen windows covering the taskbar monitor even when
    // another monitor or overlay briefly holds foreground focus.
    int inspected = 0;
    for (HWND hwnd = GetTopWindow(nullptr); hwnd && inspected < 48; hwnd = GetWindow(hwnd, GW_HWNDNEXT), ++inspected) {
        if (hwnd == tray)
            break;
        if (isWindowCoveringMonitor(hwnd))
            return true;
    }
    return false;
}

bool TaskbarCapsuleController::isTaskbarAutoHidden() const {
    APPBARDATA abd{};
    abd.cbSize = sizeof(abd);
    const UINT_PTR barState = SHAppBarMessage(ABM_GETSTATE, &abd);
    if ((barState & ABS_AUTOHIDE) == 0)
        return false;

    const HWND tray = FindWindowW(L"Shell_TrayWnd", nullptr);
    if (!tray || !IsWindowVisible(tray))
        return true;

    RECT trayRect{};
    if (!GetWindowRect(tray, &trayRect))
        return false;

    const HMONITOR monitor = MonitorFromWindow(tray, MONITOR_DEFAULTTOPRIMARY);
    MONITORINFO mi{};
    mi.cbSize = sizeof(mi);
    if (!GetMonitorInfoW(monitor, &mi))
        return false;

    const int visibleWidth =
        qMax(0L, qMin(trayRect.right, mi.rcMonitor.right) - qMax(trayRect.left, mi.rcMonitor.left));
    const int visibleHeight =
        qMax(0L, qMin(trayRect.bottom, mi.rcMonitor.bottom) - qMax(trayRect.top, mi.rcMonitor.top));
    return visibleWidth <= 6 || visibleHeight <= 6;
}

void TaskbarCapsuleController::refreshVisibilityState() {
    const bool hide = (m_hideOnFullscreen && isForegroundFullscreen()) || isTaskbarAutoHidden();
    if (hide != m_shouldAutoHide) {
        m_shouldAutoHide = hide;
        emit autoHideChanged();
    }
}

void TaskbarCapsuleController::beginDrag() {
    if (!m_window)
        return;
    POINT pt{};
    if (GetCursorPos(&pt))
        m_dragStartCursor = QPoint(pt.x, pt.y);
    else
        m_dragStartCursor = QCursor::pos();
    const TaskbarMetrics metrics = queryTaskbarMetrics();
    m_dragDpr = metrics.valid && metrics.dpr > 0.0 ? metrics.dpr : 1.0;
    m_dragStartOffsetX = m_offsetX;
    m_dragStartOffsetY = m_offsetY;
    if (!m_dragging) {
        m_dragging = true;
        emit draggingChanged();
    }
}

void TaskbarCapsuleController::updateDrag() {
    if (!m_dragging || !m_window)
        return;
    POINT pt{};
    if (!GetCursorPos(&pt))
        return;
    const int dx = qRound((pt.x - m_dragStartCursor.x()) / m_dragDpr);
    const int dy = qRound((pt.y - m_dragStartCursor.y()) / m_dragDpr);

    const int nextX = qBound(-2000, m_dragStartOffsetX + dx, 2000);
    int nextY = qBound(-200, m_dragStartOffsetY + dy, 200);
    if (nextY >= -3 && nextY <= 3)
        nextY = 0;

    if (nextX != m_offsetX || nextY != m_offsetY) {
        m_offsetX = nextX;
        m_offsetY = nextY;
        emit layoutChanged();
    }
    reposition();
}

void TaskbarCapsuleController::endDrag() {
    if (!m_dragging)
        return;
    m_dragging = false;
    emit draggingChanged();
    emit dragFinished(m_offsetX, m_offsetY);
}

bool TaskbarCapsuleController::nativeEventFilter(const QByteArray &, void *message, qintptr *result) {
    if (!m_window || !m_window->handle())
        return false;
    const auto *msg = static_cast<MSG *>(message);
    if (msg->message == WM_SETTINGCHANGE || msg->message == WM_DISPLAYCHANGE ||
        (m_taskbarCreatedMsg != 0 && msg->message == m_taskbarCreatedMsg)) {
        QMetaObject::invokeMethod(
            this,
            [this]() {
                refreshSystemTheme();
                if (m_active) {
                    attachTaskbarOwner();
                    refreshVisibilityState();
                    if (!m_dragging)
                        reposition();
                    ensureTopmost();
                }
            },
            Qt::QueuedConnection);
        return false;
    }

    const HWND hwnd = reinterpret_cast<HWND>(m_window->winId());
    if (msg->hwnd != hwnd)
        return false;

    if (msg->message == WM_MOUSEACTIVATE) {
        if (result)
            *result = MA_NOACTIVATE;
        return true;
    }
    if (msg->message == WM_GETMINMAXINFO) {
        auto *mmi = reinterpret_cast<MINMAXINFO *>(msg->lParam);
        if (mmi) {
            mmi->ptMinTrackSize.x = 1;
            mmi->ptMinTrackSize.y = 1;
        }
        return true;
    }
    if (msg->message == WM_DPICHANGED && m_active && !m_dragging) {
        QMetaObject::invokeMethod(this, &TaskbarCapsuleController::reposition, Qt::QueuedConnection);
    }
    return false;
}
