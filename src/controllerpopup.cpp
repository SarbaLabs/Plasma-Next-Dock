// SPDX-License-Identifier: GPL-2.0-or-later
#include "controller.h"
#include "backgroundeffects.h"
#include <QMouseEvent>
#include <QPainterPathStroker>

// Popup and dock surfaces share the controller's pointer grab and input mask.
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
    QPainterPath blurShape;
    QRegion input;
    if (fanEntries.isEmpty()) {
        // The Wayland surface includes room for the shadow. Only the fill and
        // its outer border receive input, leaving the dock reachable underneath.
        blurShape = DockGeometry::capsule(item->mapRectToScene(item->boundingRect()), corners, vertical);
        if (blurShape.isEmpty()) return;
        input = QRegion(blurShape.toFillPolygon().toPolygon());
        if (border > 0) {
            QPainterPathStroker stroke;
            stroke.setWidth(2 * border);
            stroke.setJoinStyle(Qt::RoundJoin);
            input |= QRegion(stroke.createStroke(blurShape).toFillPolygon().toPolygon(), Qt::WindingFill);
        }
    } else {
        // KWin expects window coordinates. Keep the icon interactive but apply
        // backdrop blur only to the rotated, rounded surface behind the text.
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
    const bool documentDrag = window->property("dockDocumentDrag").toBool();
    if (documentDrag && !corridor.isEmpty())
        input |= item->mapRectToScene(corridor).toAlignedRect();
    if (keyboardMenu && !documentDrag && m_pointerWindow) {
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
