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
// Cache a wave centered on each eligible icon. Near the end of a run,
// distribute the missing side over the neighbors still within reach. Each
// wave in that run occupies the same width, even when only one icon fits.
function hoverProfiles(zones, radius) {
    const profiles = [];
    const sums = [0];
    for (let d = 1; d <= radius; ++d) sums.push(sums[d - 1] + centeredWeight(d, radius));
    for (let first = 0; first < zones.length;) {
        let end = first + 1;
        while (end < zones.length && zones[end] === zones[first]) ++end;
        if (zones[first] !== null) {
            const middle = Math.floor((end - first - 1) / 2);
            const neighbors = sums[Math.min(radius, middle)] + sums[Math.min(radius, end - first - 1 - middle)];
            for (let i = first; i < end; ++i) {
                const left = Math.min(radius, i - first), right = Math.min(radius, end - 1 - i);
                const available = sums[left] + sums[right];
                const headroom = left + right - available;
                const fill = headroom > 0 ? Math.max(0, neighbors - available) / headroom : 0;
                const weights = [];
                for (let d = -left; d <= right; ++d) {
                    const weight = centeredWeight(Math.abs(d), radius);
                    weights.push(weight + (1 - weight) * fill);
                }
                profiles[i] = {start: i - left, weights};
            }
        }
        first = end;
    }
    return profiles;
}
function sampleWeight(profiles, center, index) {
    const profile = profiles[center];
    return profile ? (profile.weights[index - profile.start] ?? 0) : 0;
}
function hoverWeight(profiles, position, index, radius) {
    if (radius === 0) return sampleWeight(profiles, Math.floor(position + 0.5), index);
    const left = Math.floor(position);
    const t = position - left;
    return (1 - t) * sampleWeight(profiles, left, index) + t * sampleWeight(profiles, left + 1, index);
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
    const scale = Math.min(1, (crossAvailable - origin) / crossDepth);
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
        if (item.row >= 0) positions[item.row] = {group: current, offset: current.natural, width: item.width, separator: item.separator};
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
