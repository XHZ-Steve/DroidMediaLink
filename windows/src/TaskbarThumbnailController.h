#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QPointer>
#include <QString>
#include <windows.h>
#include <shobjidl.h>

class Bridge;
class QQuickWindow;

class TaskbarThumbnailController final : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT

public:
    explicit TaskbarThumbnailController(QQuickWindow *window, Bridge &bridge, QObject *parent = nullptr);
    ~TaskbarThumbnailController() override;

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

private:
    enum ButtonId : UINT {
        IdPrevious = 1001,
        IdPlayPause = 1002,
        IdNext = 1003,
        IdFavorite = 1004,
    };

    struct StateSnapshot {
        bool valid = false;
        bool online = false;
        bool playing = false;
        bool prevEnabled = false;
        bool playEnabled = false;
        bool nextEnabled = false;
        bool favVisible = false;
        bool favChecked = false;
        bool favPending = false;
        bool lightTheme = false;
        UINT dpi = 96;
        QString tooltip;

        bool operator==(const StateSnapshot &other) const = default;
    };

    void ensureTaskbar();
    void releaseTaskbar();
    void destroyIcons();
    void rebuildIcons(bool lightTheme, UINT dpi);
    void syncButtons(bool forceAdd = false);
    static bool systemUsesLightTheme();
    static void setTip(THUMBBUTTON &button, const QString &text);
    static HICON createIconFromImage(const class QImage &image);

    QPointer<QQuickWindow> m_window;
    Bridge &m_bridge;
    HWND m_hwnd = nullptr;
    UINT m_taskbarCreatedMsg = 0;
    ITaskbarList3 *m_taskbar = nullptr;
    bool m_buttonsAdded = false;
    bool m_iconLightTheme = false;
    UINT m_iconDpi = 0;
    StateSnapshot m_lastState;

    HICON m_iconPrev = nullptr;
    HICON m_iconPlay = nullptr;
    HICON m_iconPause = nullptr;
    HICON m_iconNext = nullptr;
    HICON m_iconHeartOutline = nullptr;
    HICON m_iconHeartFilled = nullptr;
};
