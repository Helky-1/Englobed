import Foundation

/// Cache mémoire LRU à capacité et TTL bornés. Horloge injectable pour les tests.
public struct TimedLRUCache<Key: Hashable, Value> {
    private struct Entry {
        var value: Value
        var storedAt: Date
    }

    private var store: [Key: Entry] = [:]
    /// Plus ancien en tête, plus récent en queue.
    private var order: [Key] = []
    private let capacity: Int
    private let ttl: TimeInterval
    private var now: () -> Date

    public var count: Int { store.count }

    public init(capacity: Int, ttl: TimeInterval, now: @escaping () -> Date = { Date() }) {
        self.capacity = max(1, capacity)
        self.ttl = max(0, ttl)
        self.now = now
    }

    /// Remplace l’horloge (tests / SWR).
    public mutating func setClock(_ now: @escaping () -> Date) {
        self.now = now
    }

    /// Lecture : `nil` si absent ou TTL dépassé. Un hit rafraîchit le rang LRU (pas le TTL).
    public mutating func value(for key: Key) -> Value? {
        guard let entry = store[key] else { return nil }
        if now().timeIntervalSince(entry.storedAt) > ttl {
            remove(key)
            return nil
        }
        touch(key)
        return entry.value
    }

    /// Insertion / mise à jour : TTL remis à zéro ; évince le plus ancien si plein.
    public mutating func insert(_ value: Value, for key: Key) {
        let stamped = Entry(value: value, storedAt: now())
        if store[key] != nil {
            store[key] = stamped
            touch(key)
            return
        }
        while store.count >= capacity, let oldest = order.first {
            remove(oldest)
        }
        store[key] = stamped
        order.append(key)
    }

    public mutating func removeAll() {
        store.removeAll(keepingCapacity: false)
        order.removeAll(keepingCapacity: false)
    }

    private mutating func touch(_ key: Key) {
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
        }
        order.append(key)
    }

    private mutating func remove(_ key: Key) {
        store[key] = nil
        if let idx = order.firstIndex(of: key) {
            order.remove(at: idx)
        }
    }
}
