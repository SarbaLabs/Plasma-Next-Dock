// SPDX-License-Identifier: GPL-2.0-or-later
#pragma once
#include "geometry.h"
#include <QAbstractItemModel>
#include <QPointer>
#include <QQuickWindow>
#include <QQuickItem>
#include <QTimer>

class KModifierKeyInfo;

class DockController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QAbstractItemModel *model READ model WRITE setModel NOTIFY modelChanged)
    Q_PROPERTY(bool pointerHovered READ pointerHovered NOTIFY pointerHoveredChanged)
    Q_PROPERTY(QPointF pointerPosition READ pointerPosition NOTIFY pointerPositionChanged)
    Q_PROPERTY(bool overlapping READ overlapping NOTIFY stateChanged)
    Q_PROPERTY(bool hideRequested READ hideRequested NOTIFY stateChanged)
    Q_PROPERTY(bool edgeAvailable READ edgeAvailable WRITE setEdgeAvailable NOTIFY stateChanged)
public:
    explicit DockController(QQuickWindow *window = nullptr, QObject *parent = nullptr);
    ~DockController() override;
    Q_INVOKABLE int dropModifiers() const;
    Q_INVOKABLE void captureDragRegion() { m_dragRegion = m_lastInput; }
    Q_INVOKABLE bool insideDragRegion(QPointF position, bool includeCurrent = false) const;
    Q_INVOKABLE void setStackMemberGrab(bool active) { m_stackMemberGrab = active; }
    Q_INVOKABLE void showShortcutCursor(const QVariant &decoration, const QString &label);
    Q_INVOKABLE void clearShortcutCursor();
    QAbstractItemModel *model() const { return m_model; }
    void setModel(QAbstractItemModel *model);
    bool pointerHovered() const { return m_pointerHovered; }
    QPointF pointerPosition() const { return m_pointerPosition; }
    Q_INVOKABLE void beginPopupResize(QQuickItem *grip, QPointF press);
    Q_INVOKABLE void updatePopupSurface(QQuickItem *item, const QList<qreal> &corners, bool vertical, qreal border, bool blur, const QVariantList &fanEntries = {}, QRectF corridor = {});
    Q_INVOKABLE void setPointerTarget(QQuickItem *target);
    bool overlapping() const { return m_overlapping; }
    bool hideRequested() const { return m_hideRequested; }
    bool edgeAvailable() const { return m_edgeAvailable; }
    void setEdgeAvailable(bool available);
    void setVisibility(DockGeometry::Visibility mode);
    void setSurfacePlacement(QPoint origin, QRect output);
    Q_INVOKABLE void setGeometry(QRectF capsule, qreal radius, const QVariantList &icons, int edge = DockGeometry::Bottom, const QList<qreal> &corners = {}, QRectF interactionBounds = {}, QRectF dodgeBounds = {});
    Q_INVOKABLE QVariantMap capsuleDrawing(QSizeF size, const QList<qreal> &corners, bool vertical, qreal border) const;
    Q_INVOKABLE void setHovered(bool hovered);
    Q_INVOKABLE void setAttention(bool attention);
Q_SIGNALS:
    void stackMemberPointer(QPointF global, bool released);
    void popupResizeMoved(QPointF delta);
    void popupResizeFinished(bool commit);
    void pointerHoveredChanged();
    void pointerPositionChanged();
    void capsuleChanged(const QPainterPath &path);
    void modelChanged();
    void stateChanged();
private:
    bool eventFilter(QObject *watched, QEvent *event) override;
    bool filterPopupEvent(QObject *watched, QEvent *event);
    void attachPointerWindow(QQuickWindow *window);
    void updatePointerHover();
    void updateCollisionRoles();
    bool overlapsVisibleWindow() const;
    void scheduleEvaluation();
    void evaluate();
    QPointer<QQuickItem> m_pointerTarget;
    QPointer<QQuickWindow> m_pointerWindow;
    QPointer<QQuickWindow> m_modulePopup;
    QPointF m_resizePress;
    bool m_resizingPopup = false;
    bool m_stackMemberGrab = false;
    QList<QMetaObject::Connection> m_pointerConnections;
    QPointF m_pointerPosition;
    bool m_pointerPresent = false;
    bool m_pointerHovered = false;
    QPointer<QQuickWindow> m_window;
    QPointer<QAbstractItemModel> m_model;
    QList<QMetaObject::Connection> m_connections;
    int m_geometryRole = -1;
    int m_windowRole = -1;
    int m_minimizedRole = -1;
    QTimer m_leaveTimer;
    QPoint m_origin;
    QRectF m_output;
    struct InputGeometry {
        QRectF capsule;
        qreal radius = 0;
        QVariantList bands;
        int edge = -1;
        QList<qreal> corners;
        QRect bounds;
        bool operator==(const InputGeometry &) const = default;
    };
    InputGeometry m_inputGeometry;
    QPainterPath m_shape;
    QRectF m_dodgeBounds; // Empty selects the centered capsule path.
    DockGeometry::Visibility m_visibility = DockGeometry::DodgeWindows;
    bool m_edgeAvailable = false;
    bool m_hovered = false;
    bool m_attention = false;
    bool m_overlapping = false;
    bool m_hideRequested = false;
    bool m_queued = false;
    QRegion m_lastInput;
    QRegion m_dragRegion;
    Qt::KeyboardModifiers m_dropModifiers;
    KModifierKeyInfo *m_modifierKeys = nullptr;
    bool m_shortcutCursor = false;
};
