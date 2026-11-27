import Foundation

/// Runs work with a hard time limit.
public enum Deadline {
    /// The operation's result, or nil once `limit` has passed. Returns at the limit even when the
    /// operation ignores cancellation: it is cancelled and left to finish on its own.
    public static func run<T: Sendable>(_ limit: Duration, _ operation: @escaping @Sendable () async -> T) async -> T? {
        let race = Race<T>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (c: CheckedContinuation<T?, Never>) in
                race.start(c, tasks: [
                    Task { race.finish(await operation()) },
                    Task {
                        try? await Task.sleep(for: limit)
                        race.finish(nil)
                    },
                ])
            }
        } onCancel: {
            race.finish(nil)
        }
    }
}

/// Resumes the continuation once, with whichever result comes first, then cancels the rest.
private final class Race<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?
    private var tasks: [Task<Void, Never>] = []
    private var done = false
    private var early: T??

    func start(_ c: CheckedContinuation<T?, Never>, tasks: [Task<Void, Never>]) {
        let finished: T?? = lock.withLock {
            if done { return early }
            continuation = c
            self.tasks = tasks
            return nil
        }
        if let finished {
            c.resume(returning: finished)
            tasks.forEach { $0.cancel() }
        }
    }

    func finish(_ value: T?) {
        let (c, toCancel): (CheckedContinuation<T?, Never>?, [Task<Void, Never>]) = lock.withLock {
            if done { return (nil, []) }
            done = true
            early = .some(value)
            defer { continuation = nil; tasks = [] }
            return (continuation, tasks)
        }
        c?.resume(returning: value)
        toCancel.forEach { $0.cancel() }
    }
}
