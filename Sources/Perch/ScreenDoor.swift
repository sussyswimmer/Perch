import Foundation

/// The door every look at the screen goes through: the pictures over the dock and in the switcher,
/// screenshots, text from the screen, recordings, the sound for the player.
///
/// From time to time macOS asks again whether Perch may see the screen. It does so once a look is back,
/// and notes that it has asked. Looks that are under way together each bring a question of their own then,
/// and a row of pictures left a pile of them. So the first look goes alone, and again once in a while;
/// the others wait for it and then go side by side as before.
actor ScreenDoor {
    private static let shared = ScreenDoor()

    /// How long one look alone is good for, and how long the others wait for one that does not come back.
    private let good: TimeInterval = 60
    private let patience: TimeInterval = 2

    private var seen = -TimeInterval.infinity
    private var alone: TimeInterval?

    private static var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Takes a picture or starts a stream.
    nonisolated static func look<Answer>(_ work: () async throws -> Answer) async rethrows -> Answer {
        guard await shared.goesAlone() else { return try await work() }
        do {
            let answer = try await work()
            await shared.back(worked: true)
            return answer
        } catch {
            await shared.back(worked: false)
            throw error
        }
    }

    /// Waits for a turn. True for the look the others wait for.
    private func goesAlone() async -> Bool {
        while !Task.isCancelled {
            let now = Self.now
            if now - seen < good { return false }
            guard let since = alone else {
                alone = now
                return true
            }
            // macOS's capture service can hang. Then each look is on its own.
            if now - since > patience { return false }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return false
    }

    private func back(worked: Bool) {
        alone = nil
        if worked { seen = Self.now }
    }
}
