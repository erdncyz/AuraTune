import Foundation

/// The result of the work, or nil when it takes longer than `seconds`. The work
/// itself goes on, so what it finds can still be remembered for the next time.
func result<Value: Sendable>(
    within seconds: TimeInterval,
    of work: @escaping () async -> Value?
) async -> Value? {
    let gate = Gate<Value>()

    return await withCheckedContinuation { continuation in
        gate.continuation = continuation
        Task { gate.open(with: await work()) }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            gate.open(with: nil)
        }
    }
}

/// Lets the first answer through and ignores the second.
private final class Gate<Value: Sendable> {
    var continuation: CheckedContinuation<Value?, Never>?

    func open(with value: Value?) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
