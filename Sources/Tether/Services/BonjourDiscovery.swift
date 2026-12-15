import Foundation

/// Finds phones announcing Wireless debugging using macOS's own Bonjour
/// (mDNSResponder), independently of adb. adb's built-in discovery can go
/// stale after a phone restarts or the network changes; the system's does not.
///
/// Must be created and used on the main thread (NetService uses the run loop).
final class BonjourDiscovery: NSObject {
    /// Called on the main thread whenever the set of resolved services changes.
    var onChange: (([DiscoveredService]) -> Void)?

    private var browsers: [NetServiceBrowser] = []
    /// Services found but maybe not resolved yet, keyed by "name|type".
    private var pending: [String: NetService] = [:]
    private var resolved: [String: DiscoveredService] = [:]

    private static let types: [(type: String, kind: DiscoveredService.Kind)] = [
        ("_adb-tls-connect._tcp.", .connect),
        ("_adb-tls-pairing._tcp.", .pairing),
    ]

    var services: [DiscoveredService] {
        resolved.values.sorted { $0.name < $1.name }
    }

    func start() {
        guard browsers.isEmpty else { return }
        for entry in Self.types {
            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.searchForServices(ofType: entry.type, inDomain: "local.")
            browsers.append(browser)
        }
    }

    func stop() {
        browsers.forEach { $0.stop() }
        browsers.removeAll()
        pending.values.forEach { $0.stop() }
        pending.removeAll()
        resolved.removeAll()
    }

    /// Resolves every known service again, in case a port changed without a remove/add.
    func refresh() {
        for service in pending.values {
            service.stop()
            service.resolve(withTimeout: 5)
        }
    }

    private static func key(_ service: NetService) -> String { "\(service.name)|\(service.type)" }

    private static func kind(of service: NetService) -> DiscoveredService.Kind? {
        types.first { service.type.hasPrefix($0.type.trimmingCharacters(in: CharacterSet(charactersIn: "."))) }?.kind
    }

    /// First IPv4 address of a resolved service.
    private static func ipv4(of service: NetService) -> String? {
        for data in service.addresses ?? [] {
            let ip: String? = data.withUnsafeBytes { raw -> String? in
                guard raw.count >= MemoryLayout<sockaddr_in>.size else { return nil }
                let family = raw.load(as: sockaddr.self).sa_family
                guard family == sa_family_t(AF_INET) else { return nil }
                var addr = raw.load(as: sockaddr_in.self).sin_addr
                var buffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                guard inet_ntop(AF_INET, &addr, &buffer, socklen_t(INET_ADDRSTRLEN)) != nil else { return nil }
                return String(cString: buffer)
            }
            if let ip, !ip.hasPrefix("169.254.") { return ip }
        }
        return nil
    }

    private func publish() {
        onChange?(services)
    }
}

extension BonjourDiscovery: NetServiceBrowserDelegate {
    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        let key = Self.key(service)
        pending[key]?.stop()
        pending[key] = service
        service.delegate = self
        service.resolve(withTimeout: 5)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        let key = Self.key(service)
        pending.removeValue(forKey: key)?.stop()
        if resolved.removeValue(forKey: key) != nil, !moreComing { publish() }
    }
}

extension BonjourDiscovery: NetServiceDelegate {
    func netServiceDidResolveAddress(_ service: NetService) {
        guard let kind = Self.kind(of: service), let ip = Self.ipv4(of: service), service.port > 0 else { return }
        let found = DiscoveredService(name: service.name, kind: kind, host: ip, port: service.port)
        let key = Self.key(service)
        if resolved[key] != found {
            resolved[key] = found
            publish()
        }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        // Leave it pending; the next refresh() tries again.
    }
}
