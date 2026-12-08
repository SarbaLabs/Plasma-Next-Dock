// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// All moving icons transfer their share in the same frame. Independent
// easing clocks can briefly grow or shrink the entire strip on a reversal.
FrameAnimation {
    required property int durationMs
    // Publish all widths together. Reading live delegate widths while they
    // change would repack the whole dock once per moving icon in this frame.
    property var wave: ({weights: new Map(), total: 0})
    readonly property var moving: new Set()
    readonly property var targets: new Set()
    property bool advancing: false
    property real remaining: 0
    function schedule() {
        remaining = durationMs;
        if (!running) start();
    }
    function updateSlot(slot) {
        if (slot.factor > 0) targets.add(slot);
        else targets.delete(slot);
        if (slot.animatedFactor !== slot.factor) {
            moving.add(slot);
            schedule();
        }
    }
    function forget(slot) {
        moving.delete(slot);
        targets.delete(slot);
    }
    function publishWave() {
        const weights = new Map();
        for (const slot of targets) weights.set(slot, slot.animatedFactor);
        for (const slot of moving) weights.set(slot, slot.animatedFactor);
        let total = 0;
        for (const weight of weights.values()) total += weight;
        wave = {weights, total};
    }
    onTriggered: {
        const dt = frameTime * 1000;
        const step = dt >= remaining ? 1 : 1 - Math.pow(1 - dt / remaining, 3);
        remaining = Math.max(0, remaining - dt);
        advancing = true;
        for (const slot of moving) {
            slot.animatedFactor = step === 1 ? slot.factor
                : slot.animatedFactor + (slot.factor - slot.animatedFactor) * step;
        }
        // Finish the entire wave before retiring its slots, including on Qt 6.8.
        if (remaining === 0) moving.clear();
        advancing = false;
        publishWave();
        if (moving.size === 0) stop();
    }
}
