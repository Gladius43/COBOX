import SwiftUI

struct BatteryRow: View {
    @ObservedObject var controller: Controller

    var body: some View {
        HStack {
            Label(T("TimeBox battery"), systemImage: "battery.75percent")
            Spacer()
            Text(controller.batterySnapshot.label)
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
    }
}
