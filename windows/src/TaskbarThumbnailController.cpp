#include "TaskbarThumbnailController.h"
#include "Bridge.h"
#include <QColor>
#include <QCoreApplication>
#include <QImage>
#include <QPainter>
#include <QPainterPath>
#include <QQuickWindow>
#include <QTimer>
#include <cstring>
#include <cwchar>

namespace {

bool isDarkColorNeeded() {
    DWORD value = 0;
    DWORD size = sizeof(value);
    const LONG rc = RegGetValueW(
        HKEY_CURRENT_USER,
        L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
        L"SystemUsesLightTheme",
        RRF_RT_REG_DWORD,
        nullptr,
        &value,
        &size);
    return rc == ERROR_SUCCESS && value != 0;
}

QImage renderVectorIcon(int size, const QColor &color, int kind) {
    QImage image(size, size, QImage::Format_ARGB32);
    image.fill(Qt::transparent);

    QPainter p(&image);
    p.setRenderHint(QPainter::Antialiasing, true);
    p.scale(size / 24.0, size / 24.0);

    switch (kind) {
    case 0: { // Previous (bar + left triangle)
        p.setPen(Qt::NoPen);
        p.setBrush(color);
        p.drawRoundedRect(QRectF(4.8, 5.2, 2.2, 13.6), 1.0, 1.0);
        QPainterPath tri;
        tri.moveTo(18.6, 5.8);
        tri.lineTo(8.2, 12.0);
        tri.lineTo(18.6, 18.2);
        tri.closeSubpath();
        p.drawPath(tri);
        break;
    }
    case 1: { // Play (optically centered right triangle)
        p.setPen(Qt::NoPen);
        p.setBrush(color);
        QPainterPath tri;
        tri.moveTo(7.4, 4.8);
        tri.lineTo(19.0, 12.0);
        tri.lineTo(7.4, 19.2);
        tri.closeSubpath();
        p.drawPath(tri);
        break;
    }
    case 2: { // Pause (two rounded vertical bars)
        p.setPen(Qt::NoPen);
        p.setBrush(color);
        p.drawRoundedRect(QRectF(6.2, 5.0, 3.8, 14.0), 1.3, 1.3);
        p.drawRoundedRect(QRectF(14.0, 5.0, 3.8, 14.0), 1.3, 1.3);
        break;
    }
    case 3: { // Next (right triangle + bar)
        p.setPen(Qt::NoPen);
        p.setBrush(color);
        QPainterPath tri;
        tri.moveTo(5.4, 5.8);
        tri.lineTo(15.8, 12.0);
        tri.lineTo(5.4, 18.2);
        tri.closeSubpath();
        p.drawPath(tri);
        p.drawRoundedRect(QRectF(17.0, 5.2, 2.2, 13.6), 1.0, 1.0);
        break;
    }
    case 4:   // Heart outline
    case 5: { // Heart filled
        QPainterPath heart;
        heart.moveTo(12.0, 19.6);
        heart.cubicTo(6.2, 15.6, 3.8, 12.2, 3.8, 8.9);
        heart.cubicTo(3.8, 6.2, 5.8, 4.3, 8.4, 4.3);
        heart.cubicTo(10.0, 4.3, 11.3, 5.1, 12.0, 6.4);
        heart.cubicTo(12.7, 5.1, 14.0, 4.3, 15.6, 4.3);
        heart.cubicTo(18.2, 4.3, 20.2, 6.2, 20.2, 8.9);
        heart.cubicTo(20.2, 12.2, 17.8, 15.6, 12.0, 19.6);
        heart.closeSubpath();
        if (kind == 5) {
            p.setPen(Qt::NoPen);
            p.setBrush(color);
            p.drawPath(heart);
        } else {
            QPen pen(color, 1.9, Qt::SolidLine, Qt::RoundCap, Qt::RoundJoin);
            p.setPen(pen);
            p.setBrush(Qt::NoBrush);
            p.drawPath(heart);
        }
        break;
    }
    default:
        break;
    }

    p.end();
    return image;
}

} // namespace

TaskbarThumbnailController::TaskbarThumbnailController(QQuickWindow *window, Bridge &bridge, QObject *parent)
    : QObject(parent),
      m_window(window),
      m_bridge(bridge) {
    if (!m_window)
        return;

    m_hwnd = reinterpret_cast<HWND>(m_window->winId());
    m_taskbarCreatedMsg = RegisterWindowMessageW(L"TaskbarButtonCreated");
    if (m_hwnd && m_taskbarCreatedMsg)
        ChangeWindowMessageFilterEx(m_hwnd, m_taskbarCreatedMsg, MSGFLT_ALLOW, nullptr);

    if (auto *app = QCoreApplication::instance())
        app->installNativeEventFilter(this);

    connect(&m_bridge, &Bridge::changed, this, [this] { syncButtons(false); });
    connect(m_window, &QWindow::visibleChanged, this, [this](bool visible) {
        if (visible)
            QTimer::singleShot(0, this, [this] { ensureTaskbar(); });
    });

    QTimer::singleShot(0, this, [this] { ensureTaskbar(); });
}

TaskbarThumbnailController::~TaskbarThumbnailController() {
    if (auto *app = QCoreApplication::instance())
        app->removeNativeEventFilter(this);
    releaseTaskbar();
    destroyIcons();
}

bool TaskbarThumbnailController::systemUsesLightTheme() {
    return isDarkColorNeeded();
}

void TaskbarThumbnailController::setTip(THUMBBUTTON &button, const QString &text) {
    std::memset(button.szTip, 0, sizeof(button.szTip));
    const QString clipped = text.left(259);
    clipped.toWCharArray(button.szTip);
    button.szTip[clipped.size()] = L'\0';
}

HICON TaskbarThumbnailController::createIconFromImage(const QImage &source) {
    if (source.isNull())
        return nullptr;

    const QImage img = source.convertToFormat(QImage::Format_ARGB32);
    const int w = img.width();
    const int h = img.height();

    BITMAPV5HEADER bi{};
    bi.bV5Size = sizeof(BITMAPV5HEADER);
    bi.bV5Width = w;
    bi.bV5Height = -h; // top-down DIB
    bi.bV5Planes = 1;
    bi.bV5BitCount = 32;
    bi.bV5Compression = BI_BITFIELDS;
    bi.bV5RedMask = 0x00FF0000;
    bi.bV5GreenMask = 0x0000FF00;
    bi.bV5BlueMask = 0x000000FF;
    bi.bV5AlphaMask = 0xFF000000;

    void *bits = nullptr;
    HDC hdc = GetDC(nullptr);
    HBITMAP colorBmp = CreateDIBSection(hdc, reinterpret_cast<BITMAPINFO *>(&bi), DIB_RGB_COLORS, &bits, nullptr, 0);
    ReleaseDC(nullptr, hdc);
    if (!colorBmp || !bits) {
        if (colorBmp)
            DeleteObject(colorBmp);
        return nullptr;
    }

    auto *dst = static_cast<unsigned char *>(bits);
    for (int y = 0; y < h; ++y)
        std::memcpy(dst + y * w * 4, img.constScanLine(y), size_t(w) * 4);

    HBITMAP maskBmp = CreateBitmap(w, h, 1, 1, nullptr);
    ICONINFO info{};
    info.fIcon = TRUE;
    info.hbmMask = maskBmp;
    info.hbmColor = colorBmp;
    HICON icon = CreateIconIndirect(&info);

    if (maskBmp)
        DeleteObject(maskBmp);
    DeleteObject(colorBmp);
    return icon;
}

void TaskbarThumbnailController::destroyIcons() {
    auto destroy = [](HICON &icon) {
        if (icon) {
            DestroyIcon(icon);
            icon = nullptr;
        }
    };
    destroy(m_iconPrev);
    destroy(m_iconPlay);
    destroy(m_iconPause);
    destroy(m_iconNext);
    destroy(m_iconHeartOutline);
    destroy(m_iconHeartFilled);
    m_iconDpi = 0;
}

void TaskbarThumbnailController::rebuildIcons(bool lightTheme, UINT dpi) {
    if (m_iconDpi == dpi && m_iconLightTheme == lightTheme && m_iconPrev && m_iconPlay && m_iconPause && m_iconNext)
        return;

    destroyIcons();
    const int size = qBound(16, MulDiv(16, static_cast<int>(dpi), 96), 48);
    const QColor fg = lightTheme ? QColor("#1f232e") : QColor("#f5f6fa");

    m_iconPrev = createIconFromImage(renderVectorIcon(size, fg, 0));
    m_iconPlay = createIconFromImage(renderVectorIcon(size, fg, 1));
    m_iconPause = createIconFromImage(renderVectorIcon(size, fg, 2));
    m_iconNext = createIconFromImage(renderVectorIcon(size, fg, 3));
    m_iconHeartOutline = createIconFromImage(renderVectorIcon(size, fg, 4));
    m_iconHeartFilled = createIconFromImage(renderVectorIcon(size, fg, 5));

    m_iconLightTheme = lightTheme;
    m_iconDpi = dpi;
}

void TaskbarThumbnailController::releaseTaskbar() {
    if (m_taskbar) {
        m_taskbar->Release();
        m_taskbar = nullptr;
    }
    m_buttonsAdded = false;
    m_lastState = {};
}

void TaskbarThumbnailController::ensureTaskbar() {
    if (!m_window || !m_hwnd)
        return;
    if (!m_taskbar) {
        ITaskbarList3 *taskbar = nullptr;
        HRESULT hr = CoCreateInstance(
            CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_ITaskbarList3, reinterpret_cast<void **>(&taskbar));
        if (hr == CO_E_NOTINITIALIZED) {
            if (SUCCEEDED(CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED))) {
                hr = CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER, IID_ITaskbarList3,
                                      reinterpret_cast<void **>(&taskbar));
            }
        }
        if (FAILED(hr) || !taskbar)
            return;
        if (FAILED(taskbar->HrInit())) {
            taskbar->Release();
            return;
        }
        m_taskbar = taskbar;
    }
    syncButtons(!m_buttonsAdded);
}

void TaskbarThumbnailController::syncButtons(bool forceAdd) {
    if (!m_window || !m_hwnd || !m_taskbar)
        return;

    const auto cmds = m_bridge.commands();
    const bool online = m_bridge.online();
    const bool playing = m_bridge.playing();
    const bool prevEnabled = online && cmds.contains("previous");
    const bool playEnabled = online && (cmds.contains("toggle") || cmds.contains(playing ? "pause" : "play"));
    const bool nextEnabled = online && cmds.contains("next");
    const bool favVisible = online && cmds.contains("favorite");
    const bool favChecked = m_bridge.favoriteKnown() && m_bridge.favorited();
    const bool favPending = m_bridge.favoritePending();
    const bool lightTheme = systemUsesLightTheme();
    UINT dpi = GetDpiForWindow(m_hwnd);
    if (dpi == 0)
        dpi = 96;

    const QString title = m_bridge.title().trimmed();
    const QString artist = m_bridge.artist().trimmed();
    const QString tooltip = title.isEmpty()
                                ? QStringLiteral("DroidMediaLink")
                                : (artist.isEmpty() ? title : title + QStringLiteral(" — ") + artist);

    StateSnapshot next{true, online, playing, prevEnabled, playEnabled, nextEnabled,
                       favVisible, favChecked, favPending, lightTheme, dpi, tooltip};
    if (!forceAdd && m_buttonsAdded && next == m_lastState)
        return;

    rebuildIcons(lightTheme, dpi);

    THUMBBUTTON buttons[4]{};
    const auto mask = THB_ICON | THB_TOOLTIP | THB_FLAGS;

    buttons[0].dwMask = mask;
    buttons[0].iId = IdPrevious;
    buttons[0].hIcon = m_iconPrev;
    buttons[0].dwFlags = prevEnabled ? THBF_ENABLED : THBF_DISABLED;
    setTip(buttons[0], QCoreApplication::translate("Main", "Previous"));

    buttons[1].dwMask = mask;
    buttons[1].iId = IdPlayPause;
    buttons[1].hIcon = playing ? m_iconPause : m_iconPlay;
    buttons[1].dwFlags = playEnabled ? THBF_ENABLED : THBF_DISABLED;
    setTip(buttons[1], playing ? QCoreApplication::translate("Main", "Pause")
                               : QCoreApplication::translate("Main", "Play"));

    buttons[2].dwMask = mask;
    buttons[2].iId = IdNext;
    buttons[2].hIcon = m_iconNext;
    buttons[2].dwFlags = nextEnabled ? THBF_ENABLED : THBF_DISABLED;
    setTip(buttons[2], QCoreApplication::translate("Main", "Next"));

    buttons[3].dwMask = mask;
    buttons[3].iId = IdFavorite;
    buttons[3].hIcon = favChecked ? m_iconHeartFilled : m_iconHeartOutline;
    buttons[3].dwFlags = favVisible ? (favPending ? THBF_DISABLED : THBF_ENABLED) : THBF_HIDDEN;
    setTip(buttons[3], favChecked ? QCoreApplication::translate("Main", "Remove from favorites")
                                  : QCoreApplication::translate("Main", "Add to favorites"));

    HRESULT hr = S_OK;
    if (!m_buttonsAdded || forceAdd) {
        hr = m_taskbar->ThumbBarAddButtons(m_hwnd, 4, buttons);
        if (SUCCEEDED(hr))
            m_buttonsAdded = true;
    } else {
        hr = m_taskbar->ThumbBarUpdateButtons(m_hwnd, 4, buttons);
    }

    if (SUCCEEDED(hr)) {
        const QString clippedTip = tooltip.left(259);
        m_taskbar->SetThumbnailTooltip(m_hwnd, reinterpret_cast<LPCWSTR>(clippedTip.utf16()));
        m_lastState = next;
    }
}

bool TaskbarThumbnailController::nativeEventFilter(const QByteArray &, void *message, qintptr *result) {
    if (!m_hwnd || !message)
        return false;

    const auto *msg = static_cast<MSG *>(message);
    if (msg->hwnd != m_hwnd)
        return false;

    if (m_taskbarCreatedMsg != 0 && msg->message == m_taskbarCreatedMsg) {
        releaseTaskbar();
        ensureTaskbar();
        return false;
    }

    if (msg->message == WM_COMMAND && HIWORD(msg->wParam) == THBN_CLICKED) {
        switch (LOWORD(msg->wParam)) {
        case IdPrevious:
            m_bridge.command("previous");
            if (result)
                *result = 0;
            return true;
        case IdPlayPause:
            m_bridge.command(m_bridge.commands().contains("toggle")
                                 ? "toggle"
                                 : (m_bridge.playing() ? "pause" : "play"));
            if (result)
                *result = 0;
            return true;
        case IdNext:
            m_bridge.command("next");
            if (result)
                *result = 0;
            return true;
        case IdFavorite:
            if (!m_bridge.favoritePending()) {
                m_bridge.command("favorite", m_bridge.favoriteKnown() && m_bridge.favorited() ? 0 : 1);
            }
            if (result)
                *result = 0;
            return true;
        default:
            break;
        }
    } else if (msg->message == WM_DPICHANGED || msg->message == WM_SETTINGCHANGE) {
        QTimer::singleShot(0, this, [this] { syncButtons(false); });
    } else if (msg->message == WM_NCDESTROY) {
        releaseTaskbar();
        m_hwnd = nullptr;
    }

    return false;
}
