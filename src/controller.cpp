// SPDX-License-Identifier: GPL-2.0-or-later
#include "controller.h"
#include <KModifierKeyInfo>
#include <QMouseEvent>
#include <QGuiApplication>
#include <QIcon>
#include <QPainter>
#include <QPalette>
#include <QFileInfo>
#include <QEnterEvent>
#include <QtMath>

DockController::DockController(QQuickWindow *window, QObject *parent)
    : QObject(parent), m_window(window)
{
    m_leaveTimer.setSingleShot(true);
    m_leaveTimer.setInterval(180);
    connect(&m_leaveTimer, &QTimer::timeout, this, &DockController::evaluate);
}
DockController::~DockController()
{
    clearShortcutCursor();
}

bool DockController::insideDragRegion(QPointF position, bool includeCurrent) const
{
    const QPoint pixel(qFloor(position.x()), qFloor(position.y()));
    return m_dragRegion.contains(pixel) || (includeCurrent && m_lastInput.contains(pixel));
}

// An internal pointer grab keeps its cursor over other Wayland clients without
// offering them a file or starting a native drag-and-drop transaction.
void DockController::showShortcutCursor(const QVariant &decoration, const QString &label)
{
    QIcon icon = qvariant_cast<QIcon>(decoration);
    if (icon.isNull()) {
        const QString name = decoration.toString();
        icon = QFileInfo(name).isAbsolute() ? QIcon(name) : QIcon::fromTheme(name);
    }
    if (icon.isNull()) icon = QIcon::fromTheme(QStringLiteral("application-x-executable"));
    const QFont font = QGuiApplication::font();
    const QFontMetrics metrics(font);
    const QRect badge(8, 32, metrics.horizontalAdvance(label) + 12, metrics.height() + 4);
    const QSize size = label.isEmpty() ? QSize(32, 32) : QSize(qMax(32, badge.x() + badge.width()), badge.y() + badge.height());
    const qreal scale = m_pointerWindow ? m_pointerWindow->devicePixelRatio() : 1;
    QPixmap image(size * scale);
    image.setDevicePixelRatio(scale);
    image.fill(Qt::transparent);
    QPainter painter(&image);
    icon.paint(&painter, QRect(0, 0, 32, 32));
    if (!label.isEmpty()) {
        const auto palette = QGuiApplication::palette();
        painter.setRenderHint(QPainter::Antialiasing);
        painter.setBrush(palette.toolTipBase());
        painter.setPen(Qt::NoPen);
        painter.drawRoundedRect(badge, 4, 4);
        painter.setPen(palette.toolTipText().color());
        painter.setFont(font);
        painter.drawText(badge, Qt::AlignCenter, label);
    }
    painter.end();
    const QCursor cursor(image, 8, 8);
    if (m_shortcutCursor) QGuiApplication::changeOverrideCursor(cursor);
    else QGuiApplication::setOverrideCursor(cursor);
    m_shortcutCursor = true;
}

void DockController::clearShortcutCursor()
{
    if (!m_shortcutCursor) return;
    QGuiApplication::restoreOverrideCursor();
    m_shortcutCursor = false;
}

// Observe window events before Qt Quick routes hover through moving tooltip/icon
// items. Never grab or consume input, and never query the global cursor in a timer.
void DockController::setPointerTarget(QQuickItem *target)
{
    if (m_pointerTarget == target) return;
    for (const auto &connection : m_pointerConnections) disconnect(connection);
    m_pointerConnections.clear();
    m_pointerTarget = target;
    attachPointerWindow(target ? target->window() : nullptr);
    if (!target) return;
    m_pointerConnections << connect(target, &QQuickItem::windowChanged, this, &DockController::attachPointerWindow)
        << connect(target, &QObject::destroyed, this, [this] { attachPointerWindow(nullptr); });
}
void DockController::attachPointerWindow(QQuickWindow *window)
{
    if (m_pointerWindow) m_pointerWindow->removeEventFilter(this);
    m_pointerWindow = window;
    m_pointerPresent = false;
    updatePointerHover();
    if (window) {
        window->installEventFilter(this);
        if (!m_modifierKeys && QGuiApplication::platformName().startsWith(QLatin1String("wayland")))
            m_modifierKeys = new KModifierKeyInfo(this);
    }
}
int DockController::dropModifiers() const
{
    // Wayland sends keyboard input to the source application during a drag.
    // KWin's modifier state also works when the external source still has focus.
    auto modifiers = m_dropModifiers;
    if (m_modifierKeys) {
        auto update = [&](Qt::Key key, Qt::KeyboardModifier flag) {
            if (m_modifierKeys->knowsKey(key))
                modifiers.setFlag(flag, m_modifierKeys->isKeyPressed(key) || m_modifierKeys->isKeyLatched(key) || m_modifierKeys->isKeyLocked(key));
        };
        update(Qt::Key_Control, Qt::ControlModifier);
        update(Qt::Key_Shift, Qt::ShiftModifier);
    }
    return modifiers;
}
bool DockController::eventFilter(QObject *watched, QEvent *event)
{
    if (m_modulePopup && (watched == m_modulePopup || watched == m_pointerWindow)
        && filterPopupEvent(watched, event)) return true;
    if (watched != m_pointerWindow || !m_pointerTarget) return false;
    QPointF position;
    switch (event->type()) {
    case QEvent::DragEnter:
    case QEvent::DragMove:
    case QEvent::Drop:
        // Qt Quick exposes the offered actions but omits the event modifiers.
        m_dropModifiers = static_cast<QDropEvent *>(event)->modifiers();
        return false;
    case QEvent::Enter:
        position = static_cast<QEnterEvent *>(event)->position();
        break;
    case QEvent::MouseMove:
    case QEvent::MouseButtonPress:
    case QEvent::MouseButtonRelease:
        position = static_cast<QMouseEvent *>(event)->position();
        break;
    case QEvent::Leave:
    case QEvent::Hide:
        m_pointerPresent = false;
        updatePointerHover();
        return false;
    default:
        return false;
    }

    // Ignore duplicate coordinates generated as animated items pass under the pointer.
    const auto local = m_pointerTarget->mapFromScene(position);
    const bool moved = local != m_pointerPosition;
    m_pointerPresent = true;
    m_pointerPosition = local;
    updatePointerHover();
    if (moved || event->type() == QEvent::Enter) Q_EMIT pointerPositionChanged();
    return false;
}
void DockController::updatePointerHover()
{
    const bool hovered = m_pointerPresent && m_pointerTarget
        && m_lastInput.contains(QPoint(qFloor(m_pointerPosition.x()), qFloor(m_pointerPosition.y())));
    if (hovered == m_pointerHovered) return;
    m_pointerHovered = hovered;
    Q_EMIT pointerHoveredChanged();
}
// The ungrouped collision model can be replaced or reset independently of
// the displayed tasks. Titles, icons and activation dates do not affect dodge.
void DockController::updateCollisionRoles()
{
    const auto roles = m_model->roleNames();
    m_geometryRole = roles.key("Geometry", -1);
    m_windowRole = roles.key("IsWindow", -1);
    m_minimizedRole = roles.key("IsMinimized", -1);
}

void DockController::setModel(QAbstractItemModel *model)
{
    if (m_model == model) return;
    for (const auto &c : m_connections) disconnect(c);
    m_connections.clear();
    m_model = model;
    if (model) {
        updateCollisionRoles();
        auto update = [this] { scheduleEvaluation(); };
        auto reset = [this] { updateCollisionRoles(); scheduleEvaluation(); };
        auto changed = [this](const QModelIndex &, const QModelIndex &, const QList<int> &roles) {
            if (roles.isEmpty() || roles.contains(m_geometryRole) || roles.contains(m_windowRole)
                || roles.contains(m_minimizedRole)) scheduleEvaluation();
        };
        m_connections << connect(model, &QAbstractItemModel::dataChanged, this, changed)
                      << connect(model, &QAbstractItemModel::rowsInserted, this, update)
                      << connect(model, &QAbstractItemModel::rowsRemoved, this, update)
                      << connect(model, &QAbstractItemModel::modelReset, this, reset)
                      << connect(model, &QAbstractItemModel::layoutChanged, this, update)
                      << connect(model, &QObject::destroyed, this, update);
    }
    Q_EMIT modelChanged();
    scheduleEvaluation();
}
void DockController::setSurfacePlacement(QPoint origin, QRect output)
{
    if (origin == m_origin && output == m_output) return;
    m_origin = origin;
    m_output = output;
    scheduleEvaluation();
}
QVariantMap DockController::capsuleDrawing(QSizeF size, const QList<qreal> &corners, bool vertical, qreal border) const
{
    return DockGeometry::capsuleDrawing(size, corners, vertical, border);
}
void DockController::setGeometry(QRectF rect, qreal radius, const QVariantList &icons, int edge, const QList<qreal> &corners, QRectF interactionBounds, QRectF dodgeBounds)
{
    const QSize bounds = m_pointerTarget ? m_pointerTarget->size().toSize()
        : (m_window ? m_window->size() : QSize());
    const QRect canvas(QPoint(), bounds);
    const QRect hitBounds = interactionBounds.isEmpty() ? canvas : interactionBounds.toAlignedRect().intersected(canvas);
    // Scrolling within a fixed viewport moves icons but often leaves all
    // input bands unchanged. Never reuse a mask across a canvas resize.
    InputGeometry geometry{rect, radius, icons, edge, corners, hitBounds};
    if (geometry == m_inputGeometry && dodgeBounds == m_dodgeBounds) return;
    m_inputGeometry = std::move(geometry);
    QList<QRectF> iconRects;
    iconRects.reserve(icons.size());
    for (const auto &icon : icons) iconRects << icon.toRectF();
    const auto shape = corners.size() == 4 ? DockGeometry::capsule(rect, corners, edge >= DockGeometry::Left)
                                           : DockGeometry::capsule(rect, radius);
    const QRegion input = DockGeometry::inputRegion(rect, shape, iconRects,
        hitBounds, static_cast<DockGeometry::Edge>(edge));
    if (input != m_lastInput) {
        m_lastInput = input;
        // Under Qt Wayland this is the surface input region, not a rendering clip.
        if (m_window) m_window->setMask(input);
        updatePointerHover();
    }
    const bool capsuleChangedShape = shape != m_shape;
    if (capsuleChangedShape) {
        m_shape = shape;
        Q_EMIT capsuleChanged(shape);
    }
    if (dodgeBounds == m_dodgeBounds && (!dodgeBounds.isEmpty() || !capsuleChangedShape)) return;
    m_dodgeBounds = dodgeBounds;
    // Zoom changes capsule bounds during hover; test the final geometry on leave.
    if (!m_hovered && !m_leaveTimer.isActive()) scheduleEvaluation();
}
void DockController::setHovered(bool hovered)
{
    if (hovered == m_hovered) return;
    m_hovered = hovered;
    if (hovered) {
        m_leaveTimer.stop();
        evaluate();
    } else {
        m_leaveTimer.start();
    }
}
void DockController::setEdgeAvailable(bool value)
{
    if (value == m_edgeAvailable) return;
    m_edgeAvailable = value;
    evaluate();
    Q_EMIT stateChanged();
}
void DockController::setVisibility(DockGeometry::Visibility value)
{
    if (m_visibility == value) return;
    m_visibility = value;
    evaluate();
}
void DockController::setAttention(bool attention)
{
    if (m_attention == attention) return;
    m_attention = attention;
    scheduleEvaluation();
}
void DockController::scheduleEvaluation()
{
    if (m_queued) return;
    m_queued = true;
    QMetaObject::invokeMethod(this, [this] { m_queued = false; evaluate(); }, Qt::QueuedConnection);
}
// The collision model is ungrouped and already filtered to the current activity
// and desktop. Test the dock footprint in compositor coordinates.
bool DockController::overlapsVisibleWindow() const
{
    if (!m_model || m_geometryRole < 0 || m_windowRole < 0 || m_minimizedRole < 0) return false;

    const auto bounds = m_dodgeBounds.translated(m_origin);
    const auto capsule = bounds.isEmpty() ? m_shape.translated(m_origin) : QPainterPath{};
    // A path intersection includes boundary contact. Require positive area
    // on this output first, including when inverted corners extend past it.
    QRectF footprint = bounds.isEmpty() ? capsule.boundingRect() : bounds;
    if (!m_output.isEmpty()) footprint = footprint.intersected(m_output);
    if (footprint.isEmpty()) return false;
    const int count = m_model->rowCount();
    for (int row = 0; row < count; ++row) {
        const auto index = m_model->index(row, 0);
        if (!index.data(m_windowRole).toBool() || index.data(m_minimizedRole).toBool()) continue;
        const QRectF window = index.data(m_geometryRole).toRectF();
        const QRectF overlap = window.intersected(footprint);
        if (!overlap.isEmpty() && (!bounds.isEmpty() || capsule.intersects(overlap))) return true;
    }
    return false;
}

void DockController::evaluate()
{
    const bool overlap = overlapsVisibleWindow();
    const bool hide = (m_visibility == DockGeometry::AutoHide || (m_visibility == DockGeometry::DodgeWindows && overlap))
        && m_edgeAvailable && !m_attention && !m_hovered && !m_leaveTimer.isActive();
    if (overlap == m_overlapping && hide == m_hideRequested) return;
    m_overlapping = overlap;
    m_hideRequested = hide;
    Q_EMIT stateChanged();
}
