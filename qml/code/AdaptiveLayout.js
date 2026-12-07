// SPDX-License-Identifier: GPL-2.0-or-later
.pragma library

// Bound the sum of squared falloff weights, including a fractional pointer.
function zoomBudget(radius) {
    if (radius === 0) return 1;
    let weight = 1;
    for (let i = 1; i <= radius; ++i) weight += 2 * centeredWeight(i, radius);
    return Math.max(2, weight);
}
function centeredWeight(steps, radius) {
    const strength = Math.max(0, 1 - steps / (radius + 0.4));
    return strength * strength;
}
function hoverWeight(position, index, radius) {
    // A zero reach hands the full slot to the nearest icon. The shared
    // animation crossfades the two when the pointer crosses the midpoint.
    if (radius === 0) return Math.floor(position + 0.5) === index ? 1 : 0;
    const left = Math.floor(position);
    const t = position - left;
    // Interpolate whole, icon-centered waves. Their sum stays constant
    // between neighboring icons, including at the middle of the gap.
    return (1 - t) * centeredWeight(Math.abs(index - left), radius)
        + t * centeredWeight(Math.abs(index - left - 1), radius);
}
// The largest wave this layout can display. A disabled module or a divider
// contributes no width. Recalculate only when the slots or reach change.
function peakHoverWeight(eligible, radius) {
    let peak = 0;
    for (let i = 0; i < eligible.length; ++i) {
        if (!eligible[i]) continue;
        let sum = 1;
        for (let step = 1; step <= radius; ++step) {
            const neighbors = Number(!!eligible[i - step]) + Number(!!eligible[i + step]);
            sum += neighbors * centeredWeight(step, radius);
        }
        peak = Math.max(peak, sum);
    }
    return peak;
}
// Reserve the same zoom budget in the canvas and in animated delegates.
// The renderer caps animation tails to this same fixed budget.
// Sizing depends only on count/settings/output, never on animated row geometry.
function metrics(count, preferred, zoom, available, crossAvailable, gap, iconSpacing = 10, endPadding = 12, crossPadding = 10, blastRadius = 2, hoverLift = 0, bounceHeight = 0, separatorSpace = 0, freeThickness = 0, iconOffset = 0) {
    available = Math.max(1, available);
    crossAvailable = Math.max(1, crossAvailable);
    gap = Math.min(Math.max(0, gap), Math.max(0, crossAvailable - 1));
    const resting = separatorSpace + count * preferred + Math.max(0, count - 1) * iconSpacing + 2 * endPadding;
    const zoomReserve = Math.min(count, zoomBudget(blastRadius)) * preferred * (zoom - 1);
    const natural = Math.max(200, resting + zoomReserve);
    // In Free mode both screen-facing edges share an origin. Reserve the
    // offset before fitting icons so their baseline never depends on the bar.
    const freeEdge = Math.max(0, Math.min(crossAvailable - 1, gap + iconOffset));
    const animationDepth = preferred * zoom + hoverLift + bounceHeight;
    const crossDepth = animationDepth + (freeThickness ? 0 : 2 * crossPadding) + 4;
    const origin = freeThickness ? freeEdge : gap;
    const crossScale = Math.min(1, (crossAvailable - origin) / crossDepth);
    const scale = crossScale;
    const thickness = freeThickness ? Math.min(crossAvailable - gap, freeThickness * scale)
                                    : (preferred + 2 * crossPadding) * scale;
    return { scale: scale, base: preferred * scale, restingLength: resting * scale,
        length: Math.min(available, natural * scale),
        depth: Math.max(gap + thickness, origin + crossDepth * scale),
        thickness: thickness, iconEdge: freeThickness ? freeEdge : gap + crossPadding * scale,
        gap: gap };
}
function scrollPosition(position, delta, content, viewport) {
    return Math.max(0, Math.min(Math.max(0, content - viewport), position + delta));
}

// Measure zone contact without the boundary dividers: their own width must
// never trigger their appearance or keep them visible after a window closes.
function arrange(items, length, padding, spacing, zoneGap, extended, alignment) {
    const pack = entries => packBlocks(entries, length, padding, spacing, zoneGap, extended, alignment);
    if (!extended || !items.some(item => item.separator)) return pack(items);

    const boundaries = new Map();
    const pending = [];
    let previous;
    for (const item of items) {
        if (item.row < 0) continue; // An insertion preview is not a populated module.
        if (item.separator) {
            pending.push(item);
            continue;
        }
        if (previous && previous.zone !== item.zone) {
            for (const divider of pending) boundaries.set(divider, [previous.zone, item.zone]);
        }
        pending.length = 0;
        previous = item;
    }
    if (!boundaries.size) return pack(items);
    const waiting = new Map(boundaries);
    let layout = pack(items.filter(item => !waiting.has(item)));
    // Opening one seam can bring the center into contact with the other.
    // There are only two seams and each is admitted once per measurement.
    while (waiting.size) {
        const previousSize = waiting.size;
        for (const [divider, [before, after]] of waiting) {
            const left = layout.zones[before + 1], right = layout.zones[after + 1];
            if (left.width > 0 && right.width > 0 && right.start - left.start - left.width <= zoneGap + 0.001)
                waiting.delete(divider);
        }
        if (waiting.size === previousSize) break;
        const visible = items.filter(item => !waiting.has(item)).map(item => {
            // A separator alone in an empty middle zone belongs at the seam.
            const pair = boundaries.get(item);
            return pair && !pair.includes(item.zone) ? Object.assign({}, item, {zone: pair[0]}) : item;
        });
        layout = pack(visible);
    }
    return layout;
}

// Pack the visible blocks in model order. Fixed modules take their natural
// width. A small application block yields its unused share to the larger one.
function packBlocks(items, length, padding, spacing, zoneGap, extended, alignment) {
    const groups = [];
    const positions = [];
    const apps = {};
    let current;
    for (const item of items) {
        if (!current || current.id !== item.block || current.zone !== item.zone) {
            current = {id: item.block, zone: item.zone, customSpace: item.customSpace, natural: 0, count: 0};
            groups.push(current);
            if (item.block === "#pinned" || item.block === "org.sarbalabs.unpinned")
                apps[item.block] = current;
        }
        if (current.count++) current.natural += spacing;
        if (item.row >= 0) positions[item.row] = {group: current, offset: current.natural};
        current.natural += item.width;
    }
    let remaining = length - 2 * padding;
    for (let i = 0; i < groups.length; ++i) {
        const g = groups[i];
        const previous = groups[i - 1];
        g.gap = !previous || previous.customSpace || g.customSpace ? 0
            : extended && g.zone !== previous.zone ? zoneGap : spacing;
        remaining -= g.gap;
        if (apps[g.id] !== g) remaining -= g.natural;
        g.width = g.natural;
    }
    const flexible = Object.values(apps).sort((a, b) => a.natural - b.natural);
    for (let i = 0; i < flexible.length; ++i) {
        const g = flexible[i];
        g.width = Math.min(g.natural, Math.max(0, remaining) / (flexible.length - i));
        remaining -= g.width;
    }
    const zones = [0, 1, 2].map(() => ({width: 0, start: 0, count: 0}));
    let occupied = 0;
    for (const g of groups) {
        const z = zones[g.zone + 1];
        if (z.count++) z.width += g.gap;
        else z.leadingGap = g.gap;
        g.offset = z.width;
        z.width += g.width;
        occupied += g.gap + g.width;
    }
    let left = padding + (extended ? 0 : Math.max(0, length - 2 * padding - occupied) * alignment);
    const right = length - padding;
    const centerStart = extended && zones[0].count ? padding + zones[0].width + (zones[1].leadingGap ?? zoneGap) : padding;
    const centerEnd = extended && zones[2].count ? right - zones[2].width - (zones[1].count ? zones[2].leadingGap : zoneGap) : right;
    for (const g of groups) {
        const z = zones[g.zone + 1];
        if (extended) {
            z.start = g.zone < 0 ? padding : g.zone > 0 ? right - z.width
                : Math.max(centerStart, Math.min(centerEnd - z.width, (length - z.width) / 2));
            g.x = z.start + g.offset;
        } else {
            left += g.gap;
            g.x = left;
            z.start = left - g.offset;
            left += g.width;
        }
    }
    return {positions, apps, zones, centerStart, centerEnd};
}
