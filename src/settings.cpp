// SPDX-License-Identifier: GPL-2.0-or-later
#include "settings.h"
#include "settingsfile.h"
#include <KLocalizedString>
#include <QUrl>
#include <QDir>
#include <QFileInfo>
#include <QColor>
#include <QSet>
#include <cmath>
#include <algorithm>

DockSettings::DockSettings(const QString &file, bool persistent, QObject *parent, const QString &loginTemplate, const QString &group)
    : QObject(parent), m_file(file), m_group(group), m_persistent(persistent),
      m_loginTemplate(loginTemplate),
      m_loginEntry(QFileInfo(file).dir().filePath("autostart/org.sarbalabs.PlasmaNextDock.desktop"))
{
    QVariantMap saved;
    if (persistent) {
        const auto values = SettingsFile::read(file, group);
        for (auto it = defaults().cbegin(); it != defaults().cend(); ++it)
            if (values.contains(it.key())) saved.insert(it.key(), values.value(it.key()));
    }
    // Profiles from API 1 already have an enabledModules list, often empty.
    // Add the previously built-in task block once, preserving third-party modules.
    if (!saved.isEmpty() && !saved.value("unpinnedTasksMigrated").toBool()) {
        auto modules = saved.value("enabledModules").toStringList();
        if (!modules.contains("org.sarbalabs.unpinned")) modules.append("org.sarbalabs.unpinned");
        saved["enabledModules"] = modules;
        auto options = saved.value("moduleSettings").toMap();
        const QStringList orders{"name", "name", "recent", "desktop", "activity"};
        if (!options.contains("org.sarbalabs.unpinned"))
            options.insert("org.sarbalabs.unpinned", QVariantMap{{"sort", orders.value(saved.value("taskSort").toInt(), "name")}});
        saved["moduleSettings"] = options;
    }
    m_values = normalized(saved);
}
bool DockSettings::startsAtLogin() const
{
    return loginAvailable() && QFileInfo(m_loginEntry).symLinkTarget() == m_loginTemplate;
}
bool DockSettings::setStartAtLogin(bool enabled)
{
    if (!loginAvailable()) return false;
    if (startsAtLogin() == enabled) return true;
    if (!enabled) return QFile::remove(m_loginEntry);
    return QFileInfo(m_loginTemplate).isFile()
        && QDir().mkpath(QFileInfo(m_loginEntry).absolutePath())
        && QFile::link(m_loginTemplate, m_loginEntry);
}

// Share the schema across profiles. Normalization detaches its own working copy.
const QVariantMap &DockSettings::defaults()
{
    static const QStringList trailing{"org.sarbalabs.unpinned"};
    static const QVariantMap zones{{"left", QStringList{}}, {"center", QStringList{"#pinned"}}, {"disabled", QStringList{}}, {"right", trailing}};
    static const QVariantMap values{{"unpinnedTasksMigrated", true}, {"enabledModules", trailing}, {"moduleSettings", QVariantMap{}},
        {"launcherStacks", QVariantList{}}, {"moduleZones", zones}, {"edge", 0}, {"screen", ""}, {"iconSize", 40}, {"zoom", 1.5},
        {"dockShadowRole", "custom"}, {"dockShadowColor", "#000000"}, {"dockShadowX", 0}, {"dockShadowY", 2}, {"dockShadowStrength", 0}, {"dockShadowSize", 12},
        {"iconShadowRole", "custom"}, {"iconShadowColor", "#000000"}, {"iconShadowX", 0}, {"iconShadowY", 2}, {"iconShadowStrength", 0}, {"iconShadowSize", 6},
        {"grayscaleIcons", false}, {"tintIcons", false}, {"iconTintRole", "highlight"},
        {"iconTintColor", "#3daee9"}, {"iconTintSaturation", 100},
        {"hoverDuration", 90}, {"blastRadius", 2}, {"hoverLift", 0}, {"radius", 10}, {"spacing", 8}, {"glow", false}, {"glowRadius", 0}, {"glowIntensity", 100}, {"glowOpacity", 30}, {"dodge", true}, {"visibilityMode", 2}, {"dockAlignment", 1}, {"alignmentMargin", 0}, {"launchers", QStringList{}},
        {"bounceEnabled", true}, {"bounceOnLaunch", true}, {"bounceOnAttention", true},
        {"bounceHeight", 0}, {"bounceSpeed", 100}, {"bounceCount", 3},
        {"groupApplications", true}, {"groupingAppIdBlacklist", QStringList{}},
        {"groupingLauncherUrlBlacklist", QStringList{}}, {"taskSort", 0}, {"groupClick", 0},
        {"minimizeActive", false}, {"middleClick", 0}, {"wheelAction", 0}, {"skipMinimized", true},
        {"filterDesktop", true}, {"filterActivity", true}, {"filterScreen", false}, {"onlyMinimized", false},
        {"revealAttention", false},
        {"showWindowPreviews", true}, {"highlightPreviewWindow", true}, {"showAudioIndicator", true}, {"muteOnClick", true},
        {"showMediaControls", true}, {"showBadges", true}, {"showProgress", true},
        {"linkCornerRadii", false}, {"topLeftRadius", 10}, {"topRightRadius", 10}, {"bottomRightRadius", 10}, {"bottomLeftRadius", 10},
        {"backgroundRole", "automatic"}, {"backgroundColor", "#303030"}, {"gradientTopRole", "window"}, {"gradientTopColor", "#303030"}, {"gradientBottomRole", "highlight"},
        {"gradientBottomColor", "#3daee9"}, {"gradientTopOpacity", 1.0}, {"gradientBottomOpacity", 1.0},
        {"borderRole", "automatic"}, {"borderOpacity", 1.0}, {"backgroundType", 0}, {"backgroundOpacity", 1.0}, {"glassOpacity", 0.35}, {"systemBlur", false}, {"gradientMidpoint", 50},
        {"borderWidth", 1}, {"borderUseTheme", true}, {"borderColor", "#808080"},
        {"iconSpacing", 10}, {"horizontalPadding", 12}, {"verticalPadding", 10},
        {"extendDock", false}, {"freeLayout", false}, {"capsuleThickness", 60}, {"iconOffset", 0},
        {"indicatorUnfocusedColorEnabled", false},
        {"indicatorUnfocusedColor", "#3daee9"},
        {"indicatorMode", 0}, {"iconHoverHighlight", true},
        {"nativeGroupIndicator", 0},
        {"taskDecorations", 0},
        {"customIndicatorsEnabled", true},
        {"indicatorAnimations", true},
        {"indicatorStyle", 0},
        {"indicatorOverride", false},
        {"indicatorEdge", 0},
        {"indicatorEdgeDistance", 2},
        {"indicatorThickness", 4},
        {"indicatorLength", 12},
        {"indicatorRoundness", 100},
        {"indicatorSpacing", 2},
        {"indicatorResizeActive", true},
        {"indicatorActiveThickness", 5},
        {"indicatorActiveLength", 20},
        {"indicatorResizeHover", false},
        {"indicatorHoverSeparate", true},
        {"indicatorHoverThickness", 6},
        {"indicatorHoverLength", 24},
        {"indicatorGroupSeparate", false},
        {"indicatorGroupThickness", 4},
        {"indicatorGroupLength", 8},
        {"indicatorMaxSegments", 4},
        {"indicatorHighlightActive", true},
        {"indicatorDimInactive", true},
        {"indicatorInactiveOpacity", 55},
        {"indicatorDesaturate", false},
        {"indicatorColorSource", 0},
        {"indicatorCustomColor", "#3daee9"}};
    return values;
}

// Migrate the original two zones, then derive enabled modules in visual order.
static void normalizeModuleLayout(QVariantMap &result, const QVariantMap &input)
{
    auto zones = input.value("moduleZones").toMap();
    auto disabled = zones.value("disabled").toStringList();
    disabled.removeDuplicates();
    if (!zones.contains("center")) {
        // The original right-hand list was stored from the outer edge inward.
        auto right = zones.value("right").toStringList();
        std::reverse(right.begin(), right.end());
        if (zones.isEmpty()) right = result["enabledModules"].toStringList();
        zones["right"] = right + disabled;
        zones["center"] = QStringList{"#pinned"};
    }
    QSet<QString> placed;
    QStringList enabled;
    for (const auto key : {"left", "center", "right"}) {
        QStringList unique;
        for (const auto &id : zones.value(key).toStringList()) {
            if (id.isEmpty() || placed.contains(id)) continue;
            unique.append(id);
            placed.insert(id);
            if (id.startsWith('#')) disabled.removeAll(id);
            else if (!disabled.contains(id)) enabled.append(id);
        }
        zones[key] = unique;
    }
    if (!placed.contains("#pinned")) zones["center"] = QStringList{"#pinned"} + zones["center"].toStringList();
    zones["disabled"] = disabled;
    result["moduleZones"] = zones;
    result["enabledModules"] = enabled;

    // A separator ID can be reused after deletion. Keep preferences only for
    // separators that still exist in this profile.
    auto preferences = result.value("moduleSettings").toMap();
    for (auto it = preferences.begin(); it != preferences.end();) {
        if (it.key().startsWith("#separator-") && !placed.contains(it.key())) it = preferences.erase(it);
        else ++it;
    }
    for (const auto &id : placed) {
        if (!id.startsWith("#separator-")) continue;
        auto options = preferences.value(id).toMap();
        const auto style = options.value("style").toString();
        if (style != "dash" && style != "dot" && style != "dotted" && style != "invisible") options["style"] = "bar";
        // Zero follows the dock's existing icon and zone spacing.
        options["space"] = std::clamp(options.value("space").toInt(), 0, 256);
        options["markSize"] = std::clamp(options.value("markSize").toInt(), 0, 96);
        if (!QColor::isValidColorName(options.value("color").toString())) options["color"] = "#808080";
        preferences[id] = options;
    }
    result["moduleSettings"] = preferences;
}

static void normalizeLaunchers(QVariantMap &result)
{
    QStringList launchers;
    QSet<QString> pinned;
    for (const auto &entry : result["launchers"].toStringList()) {
        const QUrl url(entry);
        if (!url.isValid() || !(url.scheme() == "applications" || url.isLocalFile())
            || !url.path().endsWith(".desktop") || url.hasQuery() || url.hasFragment()) continue;
        const QString canonical = url.toString(QUrl::FullyEncoded);
        if (pinned.contains(canonical)) continue;
        pinned.insert(canonical);
        launchers << canonical;
    }
    result["launchers"] = launchers;
    // Members remain native launchers. Removing a pin from any settings entry
    // point also removes its membership and dissolves a one-member stack.
    QVariantList stacks;
    QSet<QString> used, ids;
    for (const auto &value : result.value("launcherStacks").toList()) {
        const auto stack = value.toMap();
        const auto id = stack.value("id").toString();
        if (id.isEmpty() || ids.contains(id)) continue;
        QStringList members;
        QSet<QString> seen;
        for (const auto &member : stack.value("members").toStringList()) {
            if (!pinned.contains(member) || used.contains(member) || seen.contains(member)) continue;
            seen.insert(member);
            members << member;
        }
        // A category can start with just one new launcher. Once it grows,
        // subsequent removals follow the usual automatic dissolution rule.
        const bool keepSingle = members.size() == 1 && stack.value("keepSingle").toBool();
        if (members.isEmpty() || (members.size() == 1 && !keepSingle)) continue;
        used.unite(seen);
        ids.insert(id);
        const auto anchor = stack.value("anchor").toString();
        QVariantMap normalizedStack{{"anchor", seen.contains(anchor) ? anchor : members.first()}, {"id", id}, {"name", stack.value("name").toString().trimmed()}, {"members", members}};
        if (keepSingle) normalizedStack.insert("keepSingle", true);
        stacks << normalizedStack;
    }
    result["launcherStacks"] = stacks;
}

QVariantMap DockSettings::normalized(const QVariantMap &input)
{
    auto result = defaults();
    // Only known keys enter the profile. QSettings can return booleans as
    // strings after a restart, so use the declared type even for "false".
    for (auto it = result.begin(); it != result.end(); ++it) {
        const auto saved = input.constFind(it.key());
        if (saved == input.cend()) continue;
        it.value() = it.value().typeId() == QMetaType::Bool ? QVariant(saved->toBool()) : *saved;
    }
    const auto number = [&](const QString &key, double low, double high, bool integer) {
        bool ok;
        const double value = result[key].toDouble(&ok);
        result[key] = !ok || !std::isfinite(value) ? defaults()[key]
            : QVariant(integer ? std::round(std::clamp(value, low, high)) : std::clamp(value, low, high));
    };
    for (const auto &[key, maximum] : {std::pair{"taskSort", 4}, {"groupClick", 2},
                                     {"middleClick", 3}, {"wheelAction", 1}}) {
        bool ok = false;
        const int value = result[key].toInt(&ok);
        result[key] = ok && value >= 0 && value <= maximum ? value : defaults()[key];
    }
    number("bounceHeight", 0, 64, true); number("bounceSpeed", 50, 200, true); number("bounceCount", 1, 5, true);
    number("edge", 0, 3, true); number("iconSize", 24, 96, true);
    number("hoverDuration", 10, 140, true);
    number("blastRadius", 0, 8, true); number("hoverLift", 0, 64, true);
    number("zoom", 1, 2.5, false); number("radius", 0, 96, true); number("spacing", 0, 128, true);

    // Legacy backgrounds encoded blur and opacity in one mode.
    const int oldMode = result["backgroundType"].toInt();
    if (!input.contains("systemBlur")) {
        result["systemBlur"] = oldMode == 3 || oldMode == 4;
        result["glassOpacity"] = input.value("backgroundOpacity", 0.35);
        if (oldMode == 1) result["borderOpacity"] = 0.0;
        if (oldMode == 1) result["backgroundOpacity"] = 0.0;
        else if (oldMode == 2 || oldMode == 3) result["backgroundOpacity"] = input.value("backgroundOpacity", 0.35);
        else if (oldMode >= 0 && oldMode <= 5) result["backgroundOpacity"] = 1.0;
    }
    result["backgroundType"] = oldMode == 4 || oldMode == 5 ? oldMode : 0;
    number("gradientMidpoint", 1, 99, true);
    number("glassOpacity", 0, 1, false);
    for (const auto key : {"topLeftRadius", "topRightRadius", "bottomRightRadius", "bottomLeftRadius"}) {
        if (!input.contains(key)) result[key] = result["radius"];
        number(key, -96, 96, true);
    }
    if (!input.contains("borderRole") && !result["borderUseTheme"].toBool()) result["borderRole"] = "custom";
    for (const auto key : {"backgroundColor", "gradientTopColor", "gradientBottomColor", "iconTintColor", "dockShadowColor", "iconShadowColor",
                           "borderColor", "indicatorUnfocusedColor", "indicatorCustomColor"}) {
        const auto color = result[key].toString();
        result[key] = QColor::isValidColorName(color) ? color : defaults()[key].toString();
    }
    for (const auto key : {"borderOpacity", "gradientTopOpacity", "gradientBottomOpacity"}) number(key, 0, 1, false);
    number("backgroundOpacity", 0, 1, false);
    number("borderWidth", 0, 12, true);
    number("capsuleThickness", 1, 256, true); number("iconOffset", -256, 256, true);
    number("iconSpacing", 0, 64, true); number("horizontalPadding", 0, 128, true); number("verticalPadding", 0, 64, true);
    result["borderUseTheme"] = result["borderRole"].toString() != "custom";

    // Custom and native indicator settings can coexist across mode changes.
    if (result["indicatorMode"].toInt() < 0 || result["indicatorMode"].toInt() > 2) result["indicatorMode"] = 0;
    number("indicatorMode", 0, 2, true);
    number("nativeGroupIndicator", 0, 2, true);
    number("taskDecorations", 0, 2, true);
    number("indicatorStyle", 0, 2, true);
    number("indicatorEdge", 0, 3, true);
    number("indicatorEdgeDistance", 0, 32, true);
    number("indicatorThickness", 1, 24, true);
    number("indicatorLength", 1, 160, true);
    number("indicatorRoundness", 0, 100, true);
    number("indicatorSpacing", 0, 16, true);
    number("indicatorActiveThickness", 1, 24, true);
    number("indicatorActiveLength", 1, 160, true);
    number("indicatorHoverThickness", 1, 24, true);
    number("indicatorHoverLength", 1, 160, true);
    number("indicatorGroupThickness", 1, 24, true);
    number("indicatorGroupLength", 1, 160, true);
    number("indicatorMaxSegments", 1, 8, true);
    number("indicatorInactiveOpacity", 0, 100, true);
    number("indicatorColorSource", 0, 2, true);
    result["screen"] = result["screen"].toString();

    // The icon and capsule shadows use the same ranges, with separate values.
    for (const auto key : {"dockShadowStrength", "iconShadowStrength"}) number(key, 0, 100, true);
    for (const auto key : {"dockShadowX", "dockShadowY", "iconShadowX", "iconShadowY"}) number(key, -32, 32, true);
    for (const auto key : {"dockShadowSize", "iconShadowSize"}) number(key, 0, 32, true);
    number("glowRadius", 0, 256, true);
    number("glowIntensity", 0, 200, true);
    number("iconTintSaturation", 0, 100, true);
    number("glowOpacity", 0, 100, true);

    if (!input.contains("visibilityMode")) result["visibilityMode"] = result["dodge"].toBool() ? 2 : 0;
    // Stored mode 3 was the non-reserving overlay. Migrate it to Always visible.
    if (result["visibilityMode"].toInt() == 3) result["visibilityMode"] = 0;
    number("visibilityMode", 0, 2, true);
    number("dockAlignment", 0, 2, true);
    number("alignmentMargin", 0, 512, true);
    result["dodge"] = result["visibilityMode"].toInt() == 2;

    for (const auto *key : {"enabledModules", "groupingAppIdBlacklist", "groupingLauncherUrlBlacklist"})
        result[key] = result[key].toStringList();
    normalizeModuleLayout(result, input);
    normalizeLaunchers(result);
    return result;
}
static QVariantMap mergeChanges(QVariantMap merged, const QVariantMap &changes)
{
    for (auto it = changes.begin(); it != changes.end(); ++it) merged[it.key()] = it.value();
    if (changes.contains("enabledModules") && !changes.contains("moduleZones")) merged.remove("moduleZones");
    if (changes.contains("dodge") && !changes.contains("visibilityMode"))
        merged["visibilityMode"] = changes["dodge"].toBool() ? 2 : 0;
    if (changes.contains("radius")) {
        for (const auto key : {"topLeftRadius", "topRightRadius", "bottomRightRadius", "bottomLeftRadius"})
            if (!changes.contains(key)) merged[key] = changes["radius"];
    }
    if (changes.contains("borderUseTheme") && !changes.contains("borderRole"))
        merged["borderRole"] = changes["borderUseTheme"].toBool() ? "automatic" : "custom";
    return DockSettings::normalized(merged);
}
bool DockSettings::apply(const QVariantMap &changes)
{
    const auto next = mergeChanges(m_values, changes);
    if (m_persistent && next != m_saved) {
        // Write the complete migrated profile once. Compare subsequent edits
        // with the last write, not temporary command-line overrides.
        const bool saved = SettingsFile::edit(m_file, [&](QSettings &store) {
            if (!m_group.isEmpty()) store.beginGroup(m_group);
            for (auto it = next.cbegin(); it != next.cend(); ++it)
                if (m_saved.value(it.key()) != it.value()) store.setValue(it.key(), it.value());
        });
        if (!saved) {
            m_error = i18n("Could not save settings. Check that your configuration directory is writable.");
            Q_EMIT errorChanged(); return false;
        }
        m_saved = next;
    }
    if (!m_error.isEmpty()) { m_error.clear(); Q_EMIT errorChanged(); }
    if (m_values != next) { m_values = next; Q_EMIT changed(); }
    return true;
}
bool DockSettings::saveLaunchers(const QStringList &urls) { return apply({{"launchers", urls}}); }
void DockSettings::overrideSession(const QVariantMap &changes)
{
    m_values = mergeChanges(m_values, changes);
    Q_EMIT changed();
}

bool DockSettings::updateModuleSettings(const QString &id, const QVariantMap &changes)
{
    auto modules = m_values.value("moduleSettings").toMap();
    auto preferences = modules.value(id).toMap();
    preferences.insert(changes);
    modules.insert(id, preferences);
    return apply({{"moduleSettings", modules}});
}
