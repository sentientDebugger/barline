import Foundation
import Synchronization

/// Lock-free single-producer / single-consumer ring buffer of beat events.
/// The render thread pushes, the main thread peeks and pops. When full, new
/// events are dropped (the consumer is far behind anyway).
nonisolated final class BeatEventQueue: @unchecked Sendable {
    let capacity: Int
    private let storage: UnsafeMutablePointer<BeatEvent>
    private let head = Atomic<Int>(0)   // next slot to read (consumer)
    private let tail = Atomic<Int>(0)   // next slot to write (producer)

    init(capacity: Int = 128) {
        self.capacity = max(64, capacity)
        storage = .allocate(capacity: self.capacity)
        storage.initialize(repeating: BeatEvent(beatIndex: 0, count: 0, hostTime: 0, duration: 0), count: self.capacity)
    }

    deinit {
        storage.deallocate()
    }

    /// Producer side. Returns false when the ring is full.
    @discardableResult
    func push(_ event: BeatEvent) -> Bool {
        let t = tail.load(ordering: .relaxed)
        let h = head.load(ordering: .acquiring)
        if t - h >= capacity { return false }
        storage[t % capacity] = event
        tail.store(t + 1, ordering: .releasing)
        return true
    }

    /// Consumer side.
    func peek() -> BeatEvent? {
        let h = head.load(ordering: .relaxed)
        let t = tail.load(ordering: .acquiring)
        if h == t { return nil }
        return storage[h % capacity]
    }

    /// Consumer side.
    func pop() -> BeatEvent? {
        let h = head.load(ordering: .relaxed)
        let t = tail.load(ordering: .acquiring)
        if h == t { return nil }
        let e = storage[h % capacity]
        head.store(h + 1, ordering: .releasing)
        return e
    }

    /// Consumer side: discard everything pending.
    func clear() {
        while pop() != nil {}
    }
}
