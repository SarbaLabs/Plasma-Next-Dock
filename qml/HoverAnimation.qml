// SPDX-License-Identifier: GPL-2.0-or-later
import QtQuick

// All moving icons transfer their share in the same frame. Independent
// easing clocks can briefly grow or shrink the entire strip on a reversal.
FrameAnimation {
    required property int durationMs
    required property real peakWeight
    property real animatedWeight: 0
    readonly property var moving: new Set()
    readonly property var targets: new Set()
    property bool hasTarget: false
    property real remaining: 0
    property real capsuleWeight: 0
    readonly property real targetWeight: hasTarget ? peakWeight : 0
    onTargetWeightChanged: schedule()
    function schedule() {
        remaining = durationMs;
        if (!running) start();
    }
    function updateSlot(slot) {
        if (slot.factor > 0) targets.add(slot);
        else targets.delete(slot);
        hasTarget = targets.size > 0;
        if (slot.animatedFactor !== slot.factor) {
            moving.add(slot);
            schedule();
        }
    }
    function forget(slot) {
        moving.delete(slot);
        targets.delete(slot);
        hasTarget = targets.size > 0;
    }
    function syncWeight() {
        let sum = 0;
        for (const slot of targets) sum += slot.animatedFactor;
        for (const slot of moving) {
            if (!targets.has(slot)) sum += slot.animatedFactor;
        }
        animatedWeight = sum;
    }
    onTriggered: {
        const dt = frameTime * 1000;
        const step = dt >= remaining ? 1 : 1 - Math.pow(1 - dt / remaining, 3);
        remaining = Math.max(0, remaining - dt);
        for (const slot of moving) {
            if (step === 1 || Math.abs(slot.factor - slot.animatedFactor) < 0.00001) {
                slot.animatedFactor = slot.factor;
                moving.delete(slot);
            } else {
                slot.animatedFactor += (slot.factor - slot.animatedFactor) * step;
            }
        }
        capsuleWeight = step === 1 || Math.abs(targetWeight - capsuleWeight) < 0.00001
            ? targetWeight : capsuleWeight + (targetWeight - capsuleWeight) * step;
        if (moving.size === 0 && capsuleWeight === targetWeight) stop();
    }
}
