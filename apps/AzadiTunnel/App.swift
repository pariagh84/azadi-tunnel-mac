import SwiftUI

// The power button, the map and the colours in Original/ come from AzadiTunnel
// for iOS (GPL-3.0). This file arranges them for a Mac window.

@main struct AzadiTunnelApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject var tunnel = Tunnel(AppInfo(name: "AzadiTunnel", port: 20820, arguments: ["-psiphon", AppInfo.helper("psiphon-core"), "-psiphon-config", AppInfo.resource("psiphon-config.json"), "-psiphon-servers", AppInfo.resource("servers.txt")]))
    init() {
        if let url = Bundle.main.url(forResource: "GrandHotel-Regular", withExtension: "ttf") { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
    }
    var body: some Scene { MainWindow(title: "AzadiTunnel", tunnel: tunnel) { AzadiHome(tunnel: tunnel) } }
}

// What the original views expect.
enum VPNStatusDisplay { case connected, connecting, disconnecting, disconnected, error }
enum HapticFeedback { static func light() {} }
enum L10n {
    enum Key: String { case status = "Status", connected = "Connected", connecting = "Connecting", disconnecting = "Disconnecting", disconnected = "Not connected", failed = "Could not connect", accessibilityDisconnect = "Disconnect", accessibilityConnect = "Connect" }
    static func t(_ k: Key) -> String { k.rawValue }
}

extension ConnectionState {
    var azadi: VPNStatusDisplay {
        switch self { case .off: return .disconnected; case .connecting: return .connecting; case .connected: return .connected; case .failed: return .error }
    }
}

struct AzadiHome: View {
    @ObservedObject var tunnel: Tunnel
    @Environment(\.colorScheme) private var scheme
    @AppStorage("region") private var region = ""
    @State private var choosing = false
    @State private var sharing = false

    private var look: Look {
        let dark = scheme == .dark
        return Look(bg: dark ? Color(0x080D17) : Color(0xEDF2F7), surface: dark ? Color(0x121A28) : Color(0xFFFFFF), raised: dark ? Color(0x1C2637) : Color(0xEEF2F6),
                    line: .gray.opacity(0.25), text: AppTheme.primaryText(for: scheme), muted: AppTheme.secondaryText(for: scheme),
                    accent: dark ? AppTheme.iranGreenBright : AppTheme.iranGreen, onAccent: .white, good: dark ? AppTheme.iranGreenBright : AppTheme.iranGreen, bad: AppTheme.iranRed, corner: 30)
    }

    var body: some View {
        ZStack(alignment: .top) {
            surface
            VPNWorldMapBackground(originCoordinate: Self.here, destinationCoordinate: Self.places[tunnel.country], originCountryCode: nil, destinationCountryCode: tunnel.country,
                                  isConnected: tunnel.state == .connected && !tunnel.country.isEmpty, isConnecting: tunnel.state == .connecting)
                .frame(height: 300).padding(.top, 76)
            VStack(spacing: 0) {
                header.padding(.top, 34)
                Spacer()
                sheet
            }
        }
        .sheet(isPresented: $choosing) { RegionSheet(tunnel: tunnel, region: $region) { if tunnel.isOn { connect() } }.environment(\.look, look) }
        .sheet(isPresented: $sharing) { ShareSheet(tunnel: tunnel).environment(\.look, look) }
        .onAppear { tunnel.connectNow = connect }
        .modifier(Shell(tunnel: tunnel, look: look, width: 420, height: 830))
    }

    private func connect() { tunnel.connect(["mode": "psiphon", "region": region]) }

    /// Roughly where the Mac is, from its time zone. No lookup is made.
    private static let here: WorldMapCoordinate? = {
        guard let table = try? String(contentsOfFile: "/usr/share/zoneinfo/zone.tab", encoding: .utf8) else { return nil }
        let zone = TimeZone.current.identifier
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: "\t")
            guard f.count > 2, f[2] == zone, let cut = f[1].dropFirst().firstIndex(where: { "+-".contains($0) }),
                  let lat = Self.degrees(f[1][..<cut], whole: 2), let lon = Self.degrees(f[1][cut...], whole: 3) else { continue }
            return .init(latitude: lat, longitude: lon)
        }
        return nil
    }()

    /// Reads "+3540" or "+0512600", which are degrees, minutes and maybe seconds.
    private static func degrees(_ s: Substring, whole: Int) -> Double? {
        let n = s.dropFirst()
        guard let d = Double(n.prefix(whole)), let m = Double(n.dropFirst(whole).prefix(2)) else { return nil }
        return (d + m / 60) * (s.hasPrefix("-") ? -1 : 1)
    }

    private var surface: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark ? [Color(red: 0.03, green: 0.05, blue: 0.09), Color(red: 0.05, green: 0.08, blue: 0.14)] : [Color(red: 0.93, green: 0.95, blue: 0.97), Color(red: 0.97, green: 0.98, blue: 0.99)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [(tunnel.state == .connected || tunnel.state == .connecting ? AppTheme.iranGreenBright : AppTheme.iranRed).opacity(scheme == .dark ? 0.22 : 0.12), .clear], center: UnitPoint(x: 0.5, y: 0.32), startRadius: 10, endRadius: 360)
                .animation(.easeInOut(duration: 0.6), value: tunnel.state)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSImage(named: "logo") ?? NSImage()).resizable().frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text("AzadiTunnel").font(.custom("GrandHotel-Regular", size: 32)).foregroundStyle(look.text)
            Spacer()
        }.padding(.horizontal, 20).accessibilityElement(children: .combine)
    }

    private var sheet: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { AppTheme.iranGreen; AppTheme.iranWhite; AppTheme.iranRed }.frame(height: 4).accessibilityHidden(true)
            VStack(spacing: 12) {
                VStack(spacing: 5) {
                    Text(tunnel.title).font(.system(size: 22, weight: .bold)).foregroundStyle(look.text)
                    Group {
                        switch tunnel.state {
                        case .connected: LiveStats(tunnel: tunnel)
                        case .connecting: Text("Trying servers. This can take half a minute")
                        case .failed: Text(tunnel.detail)
                        case .off: Text("Your Mac is using its normal connection")
                        }
                    }.font(.system(size: 13)).foregroundStyle(look.muted).multilineTextAlignment(.center).frame(minHeight: 18)
                }.padding(.top, 18)
                ConnectPowerButton(status: tunnel.state.azadi, isEnabled: true, size: 190) { tunnel.isOn ? tunnel.disconnect() : connect() }
                Button { choosing = true } label: {
                    HStack(spacing: 12) {
                        Text(shown.isEmpty ? "⚡️" : shown.flag).font(.system(size: 20)).frame(width: 24)
                        Text(shown.isEmpty ? "Fastest country" : shown.countryName).font(.system(size: 14, weight: .medium)).foregroundStyle(look.text)
                        Spacer()
                        if tunnel.state == .connected { Text("\(tunnel.ping) ms").font(.system(size: 12)).monospacedDigit().foregroundStyle(look.muted) }
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(look.muted)
                    }
                }.buttonStyle(RowButton())
                Tools(tunnel: tunnel)
                Choices(tunnel: tunnel, sharing: $sharing)
            }.padding(.horizontal, 18).padding(.bottom, 20)
        }
        .background(look.surface)
        .clipShape(UnevenTop(radius: 30))
        .shadow(color: .black.opacity(0.25), radius: 24, y: -6)
        .environment(\.look, look)
    }
    private var shown: String { tunnel.state == .connected ? tunnel.country : region }

    static let places: [String: WorldMapCoordinate] = [
        "US": .init(latitude: 39.8, longitude: -98.6), "CA": .init(latitude: 56.1, longitude: -106.3), "GB": .init(latitude: 54.4, longitude: -2.5), "DE": .init(latitude: 51.2, longitude: 10.4),
        "FR": .init(latitude: 46.2, longitude: 2.2), "NL": .init(latitude: 52.1, longitude: 5.3), "CH": .init(latitude: 46.8, longitude: 8.2), "SE": .init(latitude: 60.1, longitude: 18.6),
        "JP": .init(latitude: 36.2, longitude: 138.3), "SG": .init(latitude: 1.35, longitude: 103.8), "AU": .init(latitude: -25.3, longitude: 133.8), "IR": .init(latitude: 32.4, longitude: 53.7),
        "AE": .init(latitude: 23.4, longitude: 53.8), "IN": .init(latitude: 20.6, longitude: 79.0), "BR": .init(latitude: -14.2, longitude: -51.9), "ZA": .init(latitude: -30.6, longitude: 22.9),
        "AT": .init(latitude: 47.5, longitude: 14.5), "BE": .init(latitude: 50.5, longitude: 4.5), "CZ": .init(latitude: 49.8, longitude: 15.5), "DK": .init(latitude: 56, longitude: 9.5),
        "ES": .init(latitude: 40.4, longitude: -3.7), "FI": .init(latitude: 61.9, longitude: 25.7), "ID": .init(latitude: -2.5, longitude: 118), "IE": .init(latitude: 53.4, longitude: -8.2),
        "IT": .init(latitude: 41.9, longitude: 12.6), "LT": .init(latitude: 55.2, longitude: 23.9), "NO": .init(latitude: 60.5, longitude: 8.5), "PL": .init(latitude: 51.9, longitude: 19.1),
        "RO": .init(latitude: 45.9, longitude: 25), "RS": .init(latitude: 44, longitude: 21), "TR": .init(latitude: 39, longitude: 35.2), "HK": .init(latitude: 22.3, longitude: 114.2),
    ]
}

struct UnevenTop: Shape {
    let radius: CGFloat
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.minY + radius))
            p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - radius, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY + radius), control: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        }
    }
}
