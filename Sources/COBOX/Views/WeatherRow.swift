import SwiftUI

struct WeatherRow: View {
    @ObservedObject var controller: Controller
    var body: some View {
        let c = controller
        VStack(alignment: .leading, spacing: 5) {
            if c.weatherEnabled {
                HStack {
                    Button { c.select(.weather) } label: {
                        HStack(spacing: 9) {
                            if let weather = c.currentWeather {
                                PixelView(frame: Frame.weather(weather), side: 44)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(T("Kyiv") + " · " + weather.time.local("HH:mm", kyiv: true)).font(.caption).foregroundStyle(.secondary)
                                    Text(String(format: T("%d °C · %@"), weather.celsius, weather.title)).font(.headline)
                                }
                            } else {
                                Text(c.loadingWeather ? T("Kyiv · Updating…") : T("Kyiv · Forecast unavailable"))
                            }
                        }
                    }.buttonStyle(.plain)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Link(T(" Weather"), destination: URL(string:"https://weatherkit.apple.com/legal-attribution.html")!)
                            .buttonStyle(.plain).foregroundStyle(.blue)
                        Button(T("Turn off")) { c.toggleWeather() }.buttonStyle(.plain).foregroundStyle(.secondary)
                    }.font(.caption)
                }
                if let error = c.weatherError {
                    Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Button(T("Enable the Kyiv forecast")) { c.toggleWeather() }
                Text(T("First, review and add the COBOX Weather shortcut. COBOX runs it every 15 minutes."))
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
