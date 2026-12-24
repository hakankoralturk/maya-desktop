import SwiftUI

/// Menü çubuğundaki simgeye tıklayınca açılan panel.
struct MayaPanel: View {
    @ObservedObject var model: MayaModel

    private let foodTint = Color(red: 0.94, green: 0.52, blue: 0.40)
    private let waterTint = Color(red: 0.30, green: 0.60, blue: 0.93)
    private let energyTint = Color(red: 0.96, green: 0.72, blue: 0.22)
    private let loveTint = Color(red: 0.96, green: 0.38, blue: 0.55)
    private let callTint = Color(red: 0.55, green: 0.45, blue: 0.90)
    private let playTint = Color(red: 0.24, green: 0.68, blue: 0.62)
    private let sleepTint = Color(red: 0.36, green: 0.42, blue: 0.80)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            VStack(spacing: 9) {
                StatRow(icon: "fork.knife", title: "Tokluk", value: model.needs.satiety, tint: foodTint)
                StatRow(icon: "drop.fill", title: "Su", value: model.needs.hydration, tint: waterTint)
                StatRow(icon: "bolt.fill", title: "Enerji", value: model.needs.energy, tint: energyTint)
                StatRow(icon: "heart.fill", title: "Mutluluk", value: model.needs.happiness, tint: loveTint)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ActionButton(icon: "fork.knife", title: "Mama Ver", tint: foodTint, level: model.foodLevel) { model.feed() }
                ActionButton(icon: "drop.fill", title: "Su Ver", tint: waterTint, level: model.waterLevel) { model.giveWater() }
                ActionButton(icon: "heart.fill", title: "Sev", tint: loveTint) { model.pet() }
                ActionButton(icon: "tennisball.fill", title: "Oyna", tint: playTint) { model.play() }
                ActionButton(icon: "hand.wave.fill", title: "Çağır", tint: callTint) { model.call() }
                ActionButton(icon: model.sleeping ? "sun.max.fill" : "moon.zzz.fill",
                             title: model.sleeping ? "Uyandır" : "Uyut", tint: sleepTint) { model.toggleSleep() }
            }
            Divider().padding(.vertical, 2)
            settings
            Divider().padding(.vertical, 2)
            footer
        }
        .padding(16)
        .frame(width: 308)
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.90, blue: 0.82), Color(red: 0.93, green: 0.88, blue: 1.0)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                if let img = model.avatar {
                    Image(nsImage: img).resizable().interpolation(.high).scaledToFit().padding(2)
                }
            }
            .frame(width: 60, height: 60)
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text("Maya")
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                HStack(spacing: 6) {
                    Circle().fill(statusColor).frame(width: 7, height: 7)
                    Text(model.status)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { model.hidden.toggle() } label: {
                Image(systemName: model.hidden ? "eye.fill" : "eye.slash.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
                    .contentShape(Circle())
            }
            .buttonStyle(PressStyle())
            .help(model.hidden ? "Maya'yı göster" : "Maya'yı gizle")
            .accessibilityLabel(model.hidden ? "Göster" : "Gizle")
        }
    }

    private var statusColor: Color {
        let n = model.needs
        if model.sleeping { return sleepTint }
        if n.satiety < 25 || n.hydration < 25 { return Color.orange }
        return Color.green
    }

    private var settings: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                Text("Boyut").font(.system(size: 12))
                Slider(value: $model.size, in: 0.6...1.6)
                    .controlSize(.small)
            }
            SettingToggle(icon: "cursorarrow.motionlines", title: "Masaüstündeyken fareyi takip et", isOn: $model.followMouse)
            SettingToggle(icon: "takeoutbag.and.cup.and.straw", title: "Mama ve su kaplarını göster", isOn: $model.showBowls)
            SettingToggle(icon: "power", title: "Oturum açılınca başlat", isOn: $model.launchAtLogin)
        }
    }

    private var footer: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Maya'ya tıkla: sev, uyandır · sağ tık: menü")
                Text("Kaba tıkla: doldur · yumağı tut, fırlat")
            }
            .font(.system(size: 10.5))
            .foregroundStyle(.tertiary)
            Spacer()
            Button("Çık") { model.quit() }
                .controlSize(.small)
        }
    }
}

struct StatRow: View {
    let icon: String
    let title: String
    let value: Double
    let tint: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 62, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(7, g.size.width * CGFloat(value / 100)))
                }
            }
            .frame(height: 7)
            .animation(.easeOut(duration: 0.5), value: value)
            Text("\(Int(value.rounded()))%")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 36, alignment: .trailing)
        }
    }
}

struct ActionButton: View {
    let icon: String
    let title: String
    let tint: Color
    var level: Double? = nil
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(height: 19)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.primary)
                if let level {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                        .frame(width: 34, height: 3)
                        .overlay(alignment: .leading) {
                            Capsule().fill(tint).frame(width: max(0, 34 * CGFloat(level)), height: 3)
                        }
                        .help("Kapta kalan: %\(Int(level * 100))")
                } else {
                    Color.clear.frame(height: 3)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(hover ? tint.opacity(0.16) : Color.primary.opacity(0.05))
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

struct SettingToggle: View {
    let icon: String
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            Text(title).font(.system(size: 12))
            Spacer(minLength: 8)
            Toggle("", isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
    }
}
