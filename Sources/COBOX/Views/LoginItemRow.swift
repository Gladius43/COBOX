import SwiftUI

struct LoginItemRow: View {
    @ObservedObject var controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Toggle(isOn: Binding(
                get: { controller.loginEnabled || controller.loginNeedsApproval },
                set: { controller.setLoginEnabled($0) }
            )) {
                Label(T("Open at login"), systemImage: "power")
            }
            .toggleStyle(.switch)
            .controlSize(.small)

            if controller.loginNeedsApproval {
                Text(T("Allow COBOX in Login Items in System Settings."))
                    .font(.caption)
                    .foregroundStyle(.orange)
                Button(T("Open Login Items")) { controller.openLoginSettings() }
                    .buttonStyle(.link)
            }
            if let error = controller.loginError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
