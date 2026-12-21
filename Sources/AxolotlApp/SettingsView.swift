import AxolotlKit
import SwiftUI

public struct SettingsView: View {
    @ObservedObject public var coordinator: AxolotlCoordinator
    public let palette: AxolotlPalette

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                HStack {
                    Text(coordinator.catalog.text("settings_title"))
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(palette.foreground)
                    Spacer()
                    Text(
                        coordinator.catalog.text(
                            coordinator.metrics.hasHardwareNotch
                                ? "settings_notch_detected" : "settings_pill_mode"
                        )
                    )
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.secondaryAccent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(palette.elevated, in: Capsule())
                }

                if coordinator.displays.contains(where: { !$0.metrics.hasHardwareNotch }) {
                    Toggle(coordinator.catalog.text("settings_transparent_collapsed"), isOn: $coordinator.transparentWhenCollapsed)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.foreground)
                }

                HStack(spacing: 8) {
                    Text(coordinator.catalog.text("settings_appearance"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .frame(width: 82, alignment: .leading)
                    ForEach(AxolotlTheme.allCases) { theme in
                        Button {
                            coordinator.updateTheme(theme)
                        } label: {
                            Text(coordinator.catalog.text(theme.localizationKey))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(
                                    coordinator.preferences.theme == theme ? palette.onAccent : palette.foreground
                                )
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    coordinator.preferences.theme == theme ? palette.accentFill : palette.elevated,
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Text(coordinator.catalog.text("accent_color"))
                        .foregroundStyle(palette.muted).frame(width: 82, alignment: .leading)
                    ForEach([0xF57A9E, 0xFFA85F, 0xFFE380, 0x62E0B8, 0x62CEFF, 0xADA1FF], id: \.self) { rgb in
                        Button { coordinator.accent = AccentColor(rgb: rgb) } label: {
                            Circle().fill(AccentColor(rgb: rgb).color()).frame(width: 17, height: 17)
                                .overlay(Circle().stroke(.white, lineWidth: coordinator.accent?.rgb == rgb ? 2 : 0))
                        }.buttonStyle(.plain).accessibilityLabel(String(format: "#%06X", rgb))
                    }
                    ColorPicker(coordinator.catalog.text("accent_choose"), selection: Binding(
                        get: { palette.accentFill }, set: { coordinator.accent = AccentColor($0) }), supportsOpacity: false)
                    Spacer()
                    Button(coordinator.catalog.text("accent_default")) { coordinator.accent = nil }
                        .buttonStyle(.plain).foregroundStyle(palette.secondaryAccent)
                }.font(.system(size: 10.5, weight: .semibold))

                HStack(spacing: 8) {
                    Text(coordinator.catalog.text("settings_modules"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.muted)
                        .frame(width: 82, alignment: .leading)
                    ForEach(AxolotlCategory.allCases.filter(\.isOptional)) { category in
                        let active = coordinator.preferences.enabledCategories.contains(category)
                        Button {
                            coordinator.toggleCategoryEnabled(category)
                        } label: {
                            Text(coordinator.catalog.text(category.titleKey))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(active ? .black : palette.muted)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(active ? palette.secondaryAccent : palette.elevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                }

                HStack(spacing: 8) {
                    Text(coordinator.catalog.text("effects_title"))
                        .foregroundStyle(palette.muted)
                        .frame(width: 82, alignment: .leading)
                    ForEach(WeatherEffect.allCases, id: \.self) { effect in
                        let selected = coordinator.effect == effect
                        Button {
                            coordinator.effect = effect
                        } label: {
                            Text(coordinator.catalog.text("effects_" + effect.rawValue))
                                .foregroundStyle(selected ? .black : palette.foreground)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(selected ? palette.secondaryAccent : palette.elevated, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                }.font(.system(size: 10.5, weight: .medium, design: .rounded))

                VStack(spacing: 6) {
                    toggleRow(title: coordinator.catalog.text("weather_widgets"), isOn: $coordinator.widgetWeather)
                    toggleRow(
                        title: coordinator.catalog.text("friend_setting"), isOn: $coordinator.friendVisible)
                    toggleRow(
                        title: coordinator.catalog.text("media_auto"),
                        isOn: Binding(get: { coordinator.media.detect }, set: { coordinator.media.detect = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("system_auto"),
                        isOn: Binding(get: { coordinator.media.detectSystem }, set: { coordinator.media.detectSystem = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("lyrics_auto_setting"),
                        isOn: Binding(get: { coordinator.media.automaticLyrics }, set: { coordinator.media.automaticLyrics = $0 }))
                    HStack {
                        Text(coordinator.catalog.text("caption_bg"))
                        Spacer()
                        Slider(value: Binding(get: { coordinator.media.backdrop }, set: { coordinator.media.backdrop = $0 }), in: 0...1)
                            .frame(width: 135)
                        Text(coordinator.media.backdrop, format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(width: 42)
                    }.font(.caption)
                    toggleRow(
                        title: coordinator.catalog.text("media_title"),
                        isOn: Binding(get: { coordinator.media.showTrack }, set: { coordinator.media.showTrack = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("cal_privacy"),
                        isOn: Binding(get: { coordinator.upcoming.titles }, set: { coordinator.upcoming.titles = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("cal_live"),
                        isOn: Binding(get: { coordinator.upcoming.visible }, set: { coordinator.upcoming.visible = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("hud_setting"),
                        isOn: Binding(
                            get: { coordinator.system.soundHUD }, set: { coordinator.system.soundHUD = $0 }))
                    toggleRow(
                        title: coordinator.catalog.text("badge_setting"),
                        isOn: Binding(
                            get: { coordinator.system.badges }, set: { coordinator.system.badges = $0 }))
                    toggleRow(title: coordinator.catalog.text("banner_setting"),
                              isOn: Binding(get: { coordinator.system.banners }, set: { coordinator.system.banners = $0 }))
                    if coordinator.system.needsAccess {
                        Button(coordinator.catalog.text("badge_permission")) {
                            if let url = URL(
                                string:
                                    "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
                            {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.plain).foregroundStyle(palette.secondaryAccent).font(.caption)
                    }
                    toggleRow(
                        title: coordinator.catalog.text("gesture_setting"),
                        isOn: Binding(
                            get: { coordinator.preferences.gesturesEnabled },
                            set: {
                                coordinator.preferences.gesturesEnabled = $0
                                coordinator.persistPreferences()
                            }
                        )
                    )
                    toggleRow(
                        title: coordinator.catalog.text("settings_halo_toggle"),
                        isOn: Binding(
                            get: { coordinator.preferences.enableHalo },
                            set: {
                                coordinator.preferences.enableHalo = $0
                                coordinator.persistPreferences()
                                if $0 { coordinator.pulse(.hover) }
                            }
                        )
                    )
                    toggleRow(
                        title: coordinator.catalog.text("settings_liquid_toggle"),
                        isOn: Binding(
                            get: { coordinator.preferences.enableLiquidElasticity },
                            set: {
                                coordinator.preferences.enableLiquidElasticity = $0
                                coordinator.persistPreferences()
                            }
                        )
                    )
                    toggleRow(
                        title: coordinator.catalog.text("settings_hover_toggle"),
                        isOn: Binding(
                            get: { coordinator.preferences.openOnHover },
                            set: {
                                coordinator.preferences.openOnHover = $0
                                coordinator.persistPreferences()
                            }
                        )
                    )
                    toggleRow(
                        title: coordinator.catalog.text("settings_sounds_toggle"),
                        isOn: Binding(
                            get: { coordinator.preferences.gameSoundsEnabled },
                            set: { coordinator.setGameSoundsEnabled($0) }
                        )
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func toggleRow(title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.foreground)
            Spacer()
            Toggle("", isOn: isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(palette.elevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
