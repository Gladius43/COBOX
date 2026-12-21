import SwiftUI

struct ConnectionHelp: View {
    @ObservedObject var controller: Controller
    var dismiss: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(T("TimeBox is offline"), systemImage: "bolt.horizontal.circle")
                .font(.headline)
                .foregroundStyle(.orange)

            Text(controller.status)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 7) {
                instruction("power", T("Wake or turn on TimeBox. Connect its USB power if the battery is low."))
                instruction("desktopcomputer", T("In System Settings → Bluetooth, connect TimeBox-audio."))
                instruction("iphone", T("If another device is using TimeBox, disconnect it there. If needed, restart the speaker."))
            }

            Text(T("COBOX keeps trying and restores the selected mode when TimeBox reconnects."))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                Button(T("Bluetooth Settings")) {
                    controller.openBluetoothSettings()
                }
                Spacer()
                if let dismiss {
                    Button(T("Later"), action: dismiss)
                }
                Button {
                    controller.retryConnection()
                } label: {
                    Text(controller.isConnecting ? T("Connecting…") : T("Try again"))
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundStyle(.white)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 6))
                        .opacity(controller.isConnecting ? 0.5 : 1)
                }
                .buttonStyle(.plain)
                .disabled(controller.isConnecting)
            }
            .controlSize(.small)
        }
        .padding(12)
        .background(Color.orange.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    private func instruction(_ icon: String, _ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
                .frame(width: 17)
            Text(message)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
