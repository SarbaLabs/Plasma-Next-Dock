// SPDX-License-Identifier: GPL-2.0-or-later
.pragma library

function barLength(iconSize) { return iconSize * 0.65; }
function dashLength(iconSize, space) { return Math.min(space || 6, iconSize * 0.35); }

// Work in logical pixels before cross-axis fitting. Automatic slots have an
// icon gap on each side; explicit slots already include both gaps.
function maximumSize(style, iconSize, space, iconSpacing) {
    const available = space || (6 + 2 * iconSpacing);
    let limit = iconSize;
    if (style === "dotted") limit = (barLength(iconSize) - 2) / 3; // Two one-pixel gaps.
    else if (style === "bar") limit = barLength(iconSize);
    else if (style === "dash") limit = dashLength(iconSize, space);
    return Math.max(1, Math.floor(Math.min(available, limit)));
}
