// SPDX-License-Identifier: GPL-2.0-or-later
#include "controller.h"
#include "backgroundeffects.h"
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
void DockController::setModel(QAbstractItemModel *model)
{
    if (m_model == model) return;
    for (const auto &c : m_connections) disconnect(c);
    m_connections.clear();
    m_model = model;
    if (model) {
        auto update = [this] { scheduleEvaluation(); };
        m_connections << connect(model, &QAbstractItemModel::dataChanged, this, update)
                      << connect(model, &QAbstractItemModel::rowsInserted, this, update)
                      << connect(model, &QAbstractItemModel::rowsRemoved, this, update)
                      << connect(model, &QAbstractItemModel::modelReset, this, update)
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
void DockController::setGeometry(QRectF rect, qreal radius, QVariantList icons, int edge, const QList<qreal> &corners, QRectF interactionBounds, QRectF dodgeBounds)
{
    QList<QRectF> iconRects;
    for (const auto &icon : icons) iconRects << icon.toRectF();
    const QSize bounds = m_pointerTarget ? m_pointerTarget->size().toSize()
        : (m_window ? m_window->size() : QSize());
    const auto shape = corners.size() == 4 ? DockGeometry::capsule(rect, corners, edge >= DockGeometry::Left) : DockGeometry::capsule(rect, radius);
    const QRect canvas(QPoint(), bounds);
    const QRect hitBounds = interactionBounds.isEmpty() ? canvas : interactionBounds.toAlignedRect().intersected(canvas);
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
    if (!m_model) return false;
    const auto roles = m_model->roleNames();
    const int geometryRole = roles.key("Geometry", -1);
    const int windowRole = roles.key("IsWindow", -1);
    const int minimizedRole = roles.key("IsMinimized", -1);
    if (geometryRole < 0 || windowRole < 0 || minimizedRole < 0) return false;

    const auto bounds = m_dodgeBounds.translated(m_origin);
    const auto capsule = bounds.isEmpty() ? m_shape.translated(m_origin) : QPainterPath{};
    // A path intersection includes boundary contact. Require positive area
    // on this output first, including when inverted corners extend past it.
    QRectF footprint = bounds.isEmpty() ? capsule.boundingRect() : bounds;
    if (!m_output.isEmpty()) footprint = footprint.intersected(m_output);
    for (int row = 0; row < m_model->rowCount(); ++row) {
        const auto index = m_model->index(row, 0);
        if (!index.data(windowRole).toBool() || index.data(minimizedRole).toBool()) continue;
        const QRectF window = index.data(geometryRole).toRectF();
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

bool DockController::filterPopupEvent(QObject *watched, QEvent *event)
{
    if (event->type() == QEvent::Hide && m_resizingPopup) {
        m_resizingPopup = false;
        Q_EMIT popupResizeFinished(false);
    }
    if (event->type() != QEvent::MouseMove && event->type() != QEvent::MouseButtonPress
        && event->type() != QEvent::MouseButtonRelease) return false;

    const auto *mouse = static_cast<QMouseEvent *>(event);
    if (m_resizingPopup) {
        // Qt 6.8 drops Quick grabs while forwarding popup moves. Track the
        // window events through release even if the pointer outruns the resize.
        if (event->type() == QEvent::MouseMove && mouse->buttons().testFlag(Qt::LeftButton)) {
            Q_EMIT popupResizeMoved(mouse->globalPosition() - m_resizePress);
            return true;
        }
        if (event->type() == QEvent::MouseButtonRelease && mouse->button() == Qt::LeftButton) {
            m_resizingPopup = false;
            Q_EMIT popupResizeMoved(mouse->globalPosition() - m_resizePress);
            Q_EMIT popupResizeFinished(true);
        }
        return false;
    }
    // The grabbed popup and its dock can move when a gap opens. Follow the
    // event in screen coordinates even when Qt forwards it to the other window.
    if (m_stackMemberGrab) {
        const bool released = event->type() == QEvent::MouseButtonRelease && mouse->button() == Qt::LeftButton;
        if (released || (event->type() == QEvent::MouseMove && mouse->buttons().testFlag(Qt::LeftButton))) {
            Q_EMIT stackMemberPointer(mouse->globalPosition(), released);
            // Leave the release to Quick so its button and handler can reset.
            return !released;
        }
        return false;
    }
    if (watched != m_modulePopup || !m_pointerWindow) return false;
    const auto global = mouse->globalPosition().toPoint();
    // Qt offers the active popup a copy of dock mouse events even when Wayland
    // selected the dock through the shadow. Decline it so Qt delivers the original.
    if (!m_modulePopup->mask().contains(m_modulePopup->mapFromGlobal(global))
        && m_lastInput.contains(m_pointerWindow->mapFromGlobal(global))) {
        event->ignore();
        return true;
    }
    return false;
}

void DockController::beginPopupResize(QQuickItem *grip, QPointF press)
{
    if (!grip || !m_modulePopup || grip->window() != m_modulePopup) return;
    m_resizePress = grip->mapToGlobal(press);
    m_resizingPopup = true;
}

void DockController::updatePopupSurface(QQuickItem *item, const QList<qreal> &corners, bool vertical, qreal border, bool blur, const QVariantList &fanEntries, QRectF corridor)
{
    if (!item || !item->window() || item->size().isEmpty()) return;
    auto *window = item->window();
    const bool keyboardMenu = window->property("dockKeyboardMenu").toBool();
    if (!keyboardMenu && window->type() != Qt::Popup) return;
    if (m_modulePopup != window) {
        if (m_modulePopup) m_modulePopup->removeEventFilter(this);
        m_resizingPopup = false;
        m_modulePopup = window;
        window->installEventFilter(this);
    }
    const auto fill = DockGeometry::capsule(item->mapRectToScene(item->boundingRect()), corners, vertical);
    if (fill.isEmpty()) return;
    // The Wayland surface includes room for the shadow. Only the fill and
    // its outer border receive input, leaving the dock reachable underneath.
    QRegion input(fill.toFillPolygon().toPolygon());
    if (border > 0) {
        QPainterPathStroker stroke;
        stroke.setWidth(2 * border);
        stroke.setJoinStyle(Qt::RoundJoin);
        input |= QRegion(stroke.createStroke(fill).toFillPolygon().toPolygon(), Qt::WindingFill);
    }
    QPainterPath blurShape = fill;
    if (!fanEntries.isEmpty()) {
        // KWin expects window coordinates. Keep the icon interactive but apply
        // backdrop blur only to the rotated, rounded surface behind the text.
        blurShape = {};
        input = {};
        for (const auto &entry : fanEntries) {
            const auto parts = entry.toMap();
            for (const auto &key : {QStringLiteral("label"), QStringLiteral("icon")}) {
                auto *part = qobject_cast<QQuickItem *>(parts.value(key).value<QObject *>());
                if (!part || part->window() != window) continue;
                QPainterPath local;
                const bool label = key == QStringLiteral("label");
                if (label) local.addRoundedRect(part->boundingRect(), 4, 4);
                else local.addRect(part->boundingRect());
                const auto scene = part->itemTransform(window->contentItem(), nullptr).map(local);
                input |= QRegion(scene.toFillPolygon().toPolygon());
                if (label) blurShape.addPath(scene);
            }
        }
    }
    if (window->property("dockDocumentDrag").toBool() && !corridor.isEmpty())
        input |= item->mapRectToScene(corridor).toAlignedRect();
    if (keyboardMenu && !window->property("dockDocumentDrag").toBool() && m_pointerWindow) {
        // Outside clicks dismiss the menu; dock icons remain directly reachable.
        const QPoint offset = window->mapFromGlobal(m_pointerWindow->mapToGlobal(QPoint()));
        input |= QRegion(QRect(QPoint(), window->size())) - m_lastInput.translated(offset);
    }
    if (window->mask() != input) window->setMask(input);
    auto *effects = window->findChild<BackgroundEffects *>(QString(), Qt::FindDirectChildrenOnly);
    if (!effects) effects = new BackgroundEffects(window, window);
    effects->configure({{"systemBlur", blur}});
    effects->setGeometry(blurShape);
}
