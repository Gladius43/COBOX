import SwiftUI

struct BatteryRow: View {
    @ObservedObject var controller: Controller

    var body: some View {
        let snapshot = controller.batterySnapshot
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label(T("TimeBox battery"), systemImage: "battery.75percent")
                Spacer()
                Text(snapshot.percent.map { "\($0)%" } ?? "—")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if snapshot.power == .unknown {
                Picker(T("Power source"), selection: Binding(
                    get: { controller.batteryPowerPreference },
                    set: { controller.setBatteryPowerPreference($0) }
                )) {
                    ForEach(BatteryPowerPreference.allCases) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                .controlSize(.small)
                Text(T("If TimeBox does not report its power source, choose USB or battery manually."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(snapshot.power == .external ? T("USB power") : T("Battery power"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
