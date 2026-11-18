import Foundation

/// Filtrage RFC1918 strict + préférence d’interface Wi‑Fi/Ethernet (`en0`).
public enum PrivateLANAddress {
    /// `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16` uniquement.
    public static func isPrivateIPv4(_ ip: String) -> Bool {
        let parts = ip.split(separator: ".").map(String.init)
        guard parts.count == 4,
              let a = Int(parts[0]), let b = Int(parts[1]),
              let c = Int(parts[2]), let d = Int(parts[3]),
              (0...255).contains(a), (0...255).contains(b),
              (0...255).contains(c), (0...255).contains(d)
        else { return false }
        if a == 10 { return true }
        if a == 192 && b == 168 { return true }
        if a == 172 && (16...31).contains(b) { return true }
        return false
    }

    /// Préfère `en0` parmi les adresses privées ; sinon la première privée.
    public static func preferredAddress(from interfaces: [(name: String, address: String)]) -> String? {
        let privateOnes = interfaces.filter { isPrivateIPv4($0.address) }
        if let en0 = privateOnes.first(where: { $0.name == "en0" }) {
            return en0.address
        }
        return privateOnes.first?.address
    }
}
