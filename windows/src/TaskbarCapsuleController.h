#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QPoint>
#include <QPointer>
#include <QQmlParserStatus>
#include <QQuickWindow>
#include <QRect>
#include <QScreen>
#include <QTimer>
#include <QtQml/qqmlregistration.h>

class TaskbarCapsuleController : public QObject,
                                 public QQmlParserStatus,
                                 public QAbstractNativeEventFilter {
    Q_OBJECT
    QML_ELEMENT
    Q_INTERFACES(QQmlParserStatus)

    Q_PROPERTY(QQuickWindow *window READ window WRITE setWindow NOTIFY windowChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY activeChanged)
    Q_PROPERTY(QString anchor READ anchor WRITE setAnchor NOTIFY layoutChanged)
    Q_PROPERTY(int offsetX READ offsetX WRITE setOffsetX NOTIFY layoutChanged)
    Q_PROPERTY(int offsetY READ offsetY WRITE setOffsetY NOTIFY layoutChanged)
    Q_PROPERTY(bool hideOnFullscreen READ hideOnFullscreen WRITE setHideOnFullscreen NOTIFY hideOnFullscreenChanged)
    Q_PROPERTY(bool systemUsesLightTheme READ systemUsesLightTheme NOTIFY themeChanged)
    Q_PROPERTY(bool shouldAutoHide READ shouldAutoHide NOTIFY autoHideChanged)
    Q_PROPERTY(bool dragging READ dragging NOTIFY draggingChanged)

public:
    explicit TaskbarCapsuleController(QObject *parent = nullptr);
    ~TaskbarCapsuleController() override;

    QQuickWindow *window() const { return m_window; }
    void setWindow(QQuickWindow *window);

    bool active() const { return m_active; }
    void setActive(bool active);

    QString anchor() const { return m_anchor; }
    void setAnchor(const QString &anchor);

    int offsetX() const { return m_offsetX; }
    void setOffsetX(int offsetX);

    int offsetY() const { return m_offsetY; }
    void setOffsetY(int offsetY);

    bool hideOnFullscreen() const { return m_hideOnFullscreen; }
    void setHideOnFullscreen(bool hideOnFullscreen);

    bool systemUsesLightTheme() const { return m_systemUsesLightTheme; }
    bool shouldAutoHide() const { return m_shouldAutoHide; }
    bool dragging() const { return m_dragging; }

    void classBegin() override {}
    void componentComplete() override;
    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

    Q_INVOKABLE void applyWindowStyles();
    Q_INVOKABLE void showNoActivate();
    Q_INVOKABLE void reposition();
    Q_INVOKABLE void refreshSystemTheme();
    Q_INVOKABLE void refreshVisibilityState();
    Q_INVOKABLE void beginDrag();
    Q_INVOKABLE void updateDrag();
    Q_INVOKABLE void endDrag();

signals:
    void windowChanged();
    void activeChanged();
    void layoutChanged();
    void hideOnFullscreenChanged();
    void themeChanged();
    void autoHideChanged();
    void draggingChanged();
    void dragFinished(int offsetX, int offsetY);

private:
    struct TaskbarMetrics {
        bool valid = false;
        QRect taskbarLogical;
        QRect screenLogical;
        double dpr = 1.0;
    };

    TaskbarMetrics queryTaskbarMetrics() const;
    QPoint computeClampedPosition(const TaskbarMetrics &metrics, int offX, int offY) const;
    void connectScreens();
    void installHooks();
    void removeHooks();
    void attachTaskbarOwner();
    void detachTaskbarOwner();
    void ensureTopmost();
    bool isBelowTaskbar() const;
    bool isForegroundFullscreen() const;
    bool isTaskbarAutoHidden() const;

    QPointer<QQuickWindow> m_window;
    bool m_complete = false;
    bool m_active = false;
    QString m_anchor = QStringLiteral("left");
    int m_offsetX = 0;
    int m_offsetY = 0;
    bool m_hideOnFullscreen = true;
    bool m_systemUsesLightTheme = false;
    bool m_shouldAutoHide = false;
    bool m_dragging = false;

    QPoint m_dragStartCursor;
    int m_dragStartOffsetX = 0;
    int m_dragStartOffsetY = 0;
    double m_dragDpr = 1.0;
    QRect m_lastTaskbarPhysical;

    QTimer m_pollTimer;
    void *m_ownerTrayHwnd = nullptr;
    unsigned int m_taskbarCreatedMsg = 0;
    void *m_foregroundHook = nullptr;
    void *m_locationHook = nullptr;
    void *m_reorderHook = nullptr;
    void *m_captureHook = nullptr;
};
