import Foundation
import SystemConfiguration

/// A network interface LanGuard cares about (Ethernet or Wi-Fi).
public struct NetInterface: Identifiable, Hashable, Sendable {
    public let bsdName: String      // e.g. "en8"
    public let displayName: String  // e.g. "Realtek USB LAN"
    public let isWiFi: Bool
    /// Bridge / VPN / VM / tunnel adapter — these are off-by-default as triggers
    /// so a virtual NIC (e.g. VMware vmnet) can't pin Wi-Fi off forever.
    public let isVirtual: Bool
    /// The service name in System Settings > Network (the user may have renamed it).
    public let serviceName: String?
    public var id: String { bsdName }

    /// LanGuard-only name from Settings > Interfaces (`AppSettings.interfaceLabels`); wins over the macOS names.
    public let customName: String?

    public init(bsdName: String, displayName: String, isWiFi: Bool, isVirtual: Bool = false,
                serviceName: String? = nil, customName: String? = nil) {
        self.bsdName = bsdName
        self.displayName = displayName
        self.isWiFi = isWiFi
        self.isVirtual = isVirtual
        self.serviceName = serviceName
        let custom = customName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.customName = custom.isEmpty ? nil : custom
    }

    /// The macOS name: the System Settings name, else the hardware name.
    public var macOSName: String { InterfaceCatalog.names(self).primary }
    /// Short name for messages: the LanGuard name, else the macOS name.
    public var name: String { customName ?? macOSName }
    /// Settings row text, e.g. "Anker Adapter  (USB 10/100/1000 LAN, en8)"; with a LanGuard name
    /// the macOS name moves into the brackets: "Desk dock  (Anker Adapter, USB 10/100/1000 LAN, en8)".
    public var label: String { "\(name)  (\(details))" }
    /// What stands in the brackets: "USB 10/100/1000 LAN, en8".
    var details: String {
        let n = InterfaceCatalog.names(self)
        var details = [n.hardware, bsdName].compactMap { $0 }
        if name != n.primary { details.insert(n.primary, at: 0) }
        return details.joined(separator: ", ")
    }
}

/// Enumerates and classifies the machine's Ethernet / Wi-Fi interfaces.
public enum InterfaceCatalog {

    /// All Ethernet + Wi-Fi hardware interfaces, classified.
    public static func all() -> [NetInterface] {
        guard let raw = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] else { return [] }
        let services = serviceNames()
        let labels = AppSettings.storedLabels()
        var out: [NetInterface] = []
        let wifiType = kSCNetworkInterfaceTypeIEEE80211 as String
        let ethType = kSCNetworkInterfaceTypeEthernet as String

        for iface in raw {
            guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String? else { continue }
            let type = SCNetworkInterfaceGetInterfaceType(iface) as String?
            let name = (SCNetworkInterfaceGetLocalizedDisplayName(iface) as String?) ?? bsd
            if type == wifiType {
                out.append(NetInterface(bsdName: bsd, displayName: name, isWiFi: true,
                                        serviceName: services[bsd], customName: labels[bsd]))
            } else if type == ethType {
                out.append(NetInterface(bsdName: bsd, displayName: name, isWiFi: false,
                                        isVirtual: isVirtual(bsdName: bsd, displayName: name),
                                        serviceName: services[bsd], customName: labels[bsd]))
            }
        }
        // Stable order by BSD name.
        return out.sorted { $0.bsdName < $1.bsdName }
    }

    /// BSD name -> network service name (System Settings > Network), enabled services first.
    static func serviceNames() -> [String: String] {
        // Current network Location only: other Locations can name the same adapter differently.
        guard let prefs = SCPreferencesCreate(nil, "LanGuard" as CFString, nil),
              let all = (SCNetworkSetCopyCurrent(prefs).flatMap(SCNetworkSetCopyServices)
                         ?? SCNetworkServiceCopyAll(prefs)) as? [SCNetworkService] else { return [:] }
        var out: [String: String] = [:]
        for svc in all.filter(SCNetworkServiceGetEnabled) + all.filter({ !SCNetworkServiceGetEnabled($0) }) {
            guard let iface = SCNetworkServiceGetInterface(svc),
                  let bsd = SCNetworkInterfaceGetBSDName(iface) as String?,
                  let name = SCNetworkServiceGetName(svc) as String?, !name.isEmpty,
                  out[bsd] == nil else { continue }
            out[bsd] = name
        }
        return out
    }

    /// Pure (unit-tested). `primary` = the user's service name when set, else the hardware
    /// name; `hardware` = the hardware name only when it differs from `primary`. Some
    /// adapters' hardware name already ends in " (en2)" - that suffix is dropped.
    public static func names(_ i: NetInterface) -> (primary: String, hardware: String?) {
        var hw = i.displayName
        if hw.hasSuffix(" (\(i.bsdName))") { hw = String(hw.dropLast(i.bsdName.count + 3)) }
        guard let svc = i.serviceName?.trimmingCharacters(in: .whitespacesAndNewlines), !svc.isEmpty,
              svc.caseInsensitiveCompare(hw) != .orderedSame,
              svc.caseInsensitiveCompare(i.displayName) != .orderedSame else { return (hw, nil) }
        return (svc, hw)
    }

    public static func wired() -> [NetInterface] { all().filter { !$0.isWiFi } }
    public static func wifi() -> [NetInterface]  { all().filter {  $0.isWiFi } }

    /// Heuristic: is this a virtual / bridge / VPN / VM adapter (not a real cable)?
    /// Pure function (unit-tested). Conservative — only flags clear virtual signatures
    /// so a real USB/Thunderbolt Ethernet adapter is never misclassified.
    public static func isVirtual(bsdName: String, displayName: String) -> Bool {
        let bsd = bsdName.lowercased()
        let name = displayName.lowercased()

        let bsdPrefixes = [
            "bridge", "vmnet", "vnic", "utun", "ppp", "ipsec", "gif", "stf",
            "awdl", "llw", "vlan", "feth", "tap", "tun", "vboxnet",
        ]
        if bsdPrefixes.contains(where: { bsd.hasPrefix($0) }) { return true }

        let nameKeywords = [
            "bridge", "vmware", "parallels", "virtual", "vpn", "tailscale",
            "tunnel", "docker", "virtualbox", "vbox", "hyperkit", "wireguard",
            "tap adapter", "utun",
        ]
        if nameKeywords.contains(where: { name.contains($0) }) { return true }

        return false
    }
}
