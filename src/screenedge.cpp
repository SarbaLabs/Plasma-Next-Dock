// SPDX-License-Identifier: GPL-2.0-or-later
// Uses KDE's MIT-CMU screen-edge protocol. See docs/licensing.md.
#include "screenedge.h"
#include "qwayland-kde-screen-edge-v1.h"
#include <QEvent>
#include <KWindowEffects>
#include <QPlatformSurfaceEvent>
#include <QWaylandClientExtension>
#ifdef PND_HAVE_KWAYLAND
#include <KWayland/Client/surface.h>
#else
#include <qpa/qplatformwindow_p.h>
#endif

// Qt Wayland may recreate a wl_surface. Resolve it for each new edge object
// and never retain the borrowed surface across a hide or platform teardown.
static wl_surface *windowSurface(QWindow *window)
{
#ifdef PND_HAVE_KWAYLAND
    auto *surface = KWayland::Client::Surface::fromWindow(window);
    return surface ? static_cast<wl_surface *>(*surface) : nullptr;
#else
    // Some Plasma installations ship only the KWayland runtime library.
    auto *native = window->nativeInterface<QNativeInterface::Private::QWaylandWindow>();
    return native ? native->surface() : nullptr;
#endif
}

class EdgeManager : public QWaylandClientExtensionTemplate<EdgeManager>, public QtWayland::kde_screen_edge_manager_v1
{
public:
    EdgeManager() : QWaylandClientExtensionTemplate(1) { initialize(); }
    ~EdgeManager() override { if (isInitialized()) destroy(); }
};
class EdgeObject : public QtWayland::kde_auto_hide_screen_edge_v1
{
public:
    explicit EdgeObject(::kde_auto_hide_screen_edge_v1 *edge) : QtWayland::kde_auto_hide_screen_edge_v1(edge) {}
    ~EdgeObject() override { destroy(); }
};
class ScreenEdge::Private
{
public:
    QWindow *window;
    DockGeometry::Edge edge;
    EdgeManager manager;
    std::unique_ptr<EdgeObject> object;
    bool requested = false;
    bool armed = false;
};
ScreenEdge::ScreenEdge(QWindow *window, DockGeometry::Edge edge) : QObject(window), d(std::make_unique<Private>())
{
    d->window = window;
    d->edge = edge;
    window->installEventFilter(this);
    connect(&d->manager, &QWaylandClientExtension::activeChanged, this, [this] {
        if (!available()) { d->object.reset(); d->armed = false; }
        synchronize();
        Q_EMIT availabilityChanged(available());
    });
}
ScreenEdge::~ScreenEdge() = default;
bool ScreenEdge::available() const { return d->manager.isActive(); }
void ScreenEdge::setHidden(bool hidden)
{
    d->requested = hidden;
    synchronize();
}
bool ScreenEdge::eventFilter(QObject *object, QEvent *event)
{
    if (event->type() == QEvent::Expose) synchronize();
    if (event->type() == QEvent::Hide
        || (event->type() == QEvent::PlatformSurface
            && static_cast<QPlatformSurfaceEvent *>(event)->surfaceEventType() == QPlatformSurfaceEvent::SurfaceAboutToBeDestroyed)) {
        d->object.reset();
        d->armed = false;
    }
    return QObject::eventFilter(object, event);
}
void ScreenEdge::synchronize()
{
    if (!available()) return;
    if (!d->object) {
        if (!d->window->isExposed()) return;
        auto *surface = windowSurface(d->window);
        if (!surface) return;
        uint32_t border = QtWayland::kde_screen_edge_manager_v1::border_bottom;
        switch (d->edge) {
        case DockGeometry::Top: border = QtWayland::kde_screen_edge_manager_v1::border_top; break;
        case DockGeometry::Left: border = QtWayland::kde_screen_edge_manager_v1::border_left; break;
        case DockGeometry::Right: border = QtWayland::kde_screen_edge_manager_v1::border_right; break;
        case DockGeometry::Bottom: break;
        }
        d->object = std::make_unique<EdgeObject>(d->manager.get_auto_hide_screen_edge(border, surface));
        d->armed = false;
        const KWindowEffects::SlideFromLocation directions[] = {KWindowEffects::BottomEdge,
            KWindowEffects::TopEdge, KWindowEffects::LeftEdge, KWindowEffects::RightEdge};
        KWindowEffects::slideWindow(d->window, directions[d->edge], 0);
    }
    if (d->armed == d->requested) return;
    d->armed = d->requested;
    if (d->armed) d->object->activate();
    else d->object->deactivate();
    // Do not hide/unmap QWindow: KWin owns edge recall. Pointer entry after
    // recall clears requested; leaving can arm it again if overlap remains.
}
