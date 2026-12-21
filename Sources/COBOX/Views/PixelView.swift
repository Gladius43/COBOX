import SwiftUI

extension Color {
    init(rgb: UInt16) {
        self.init(red: Double(rgb >> 8) / 15,
                  green: Double((rgb >> 4) & 15) / 15, blue: Double(rgb & 15) / 15)
    }
}

struct PixelView: View {
    let frame: Frame
    let side: CGFloat
    var body: some View {
        Canvas { ctx, size in
            let pitch = size.width / 11
            for y in 0..<11 {
                for x in 0..<11 {
                    let value = frame[x, y]
                    let rect = CGRect(x: CGFloat(x)*pitch, y: CGFloat(y)*pitch,
                                      width: pitch, height: pitch).insetBy(dx: pitch*0.09, dy: pitch*0.09)
                    let path = Path(roundedRect: rect, cornerRadius: pitch*0.18)
                    ctx.fill(path, with: .color(value == 0 ? .white.opacity(0.09) : Color(rgb: value)))
                }
            }
        }
        .frame(width: side, height: side)
        .padding(side > 150 ? 10 : 7)
        .background(Color(.sRGB, red: 0.047, green: 0.06, blue: 0.08), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)
    }
}

struct PaintView: View {
    @ObservedObject var controller: Controller
    @State private var ink: UInt16 = 0x0FA
    @State private var previous: Frame?
    @State private var drawing = false
    let back: () -> Void
    private let palette: [UInt16] = [0xF22, 0xF83, 0xFC0, 0x0FA, 0x3BF, 0x95F, 0xF4A, 0xFFF, 0]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button(action: back) { Label(T("Back"), systemImage: "chevron.left") }.buttonStyle(.plain)
                Spacer()
                Text(T("11 × 11 drawing")).font(.headline)
                Spacer()
                Button { if let previous { controller.updateArt(previous); self.previous = nil } }
                    label: { Image(systemName: "arrow.uturn.backward") }
                    .disabled(previous == nil).help(T("Undo last edit"))
            }
            PixelView(frame: controller.picture, side: 242)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { event in
                    let x = Int(floor((event.location.x-10)/22))
                    let y = Int(floor((event.location.y-10)/22))
                    guard (0...10).contains(x), (0...10).contains(y), controller.picture[x,y] != ink else { return }
                    if !drawing { previous = controller.picture; drawing = true }
                    var new = controller.picture
                    new[x,y] = ink
                    controller.updateArt(new)
                }.onEnded { _ in drawing = false })
            HStack(spacing: 9) {
                ForEach(palette, id: \.self) { color in
                    Button { ink = color } label: {
                        Circle().fill(Color(rgb: color)).frame(width: 23, height: 23)
                            .overlay {
                                if color == 0 { Image(systemName: "eraser").foregroundColor(.white).font(.caption) }
                            }
                            .overlay(Circle().strokeBorder(.primary.opacity(0.24)))
                            .padding(2)
                            .overlay(Circle().strokeBorder(ink == color ? Color.primary : .clear, lineWidth: 2))
                    }.buttonStyle(.plain)
                }
            }
            HStack {
                ForEach(Frame.Art.allCases, id: \.self) { item in
                    Button { previous = controller.picture; controller.updateArt(.art(item)) } label: {
                        Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 28)
                            .background(Color.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.controlSize(.small)
            HStack {
                Button(T("Clear")) { previous = controller.picture; controller.updateArt(Frame()) }
                Spacer()
                Text(controller.status).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
