import AppKit
// Temporary: a made-up player. It says it is Spotify and plays one song that never ends; it makes no sound.
@objc(TalkSong) final class TalkSong: NSObject {
    @objc let name = "Weightless Test", artist = "Marconi Onion", album = "Ambient", artworkUrl = "https://art.example/art.png"
    @objc let duration = 240_000
}
final class Delegate: NSObject, NSApplicationDelegate {
    @objc let currentSong = TalkSong()
    @objc var playerState = "playing", playerPosition = 61.0, soundVolume = 40, shuffling = false
    func application(_ app: NSApplication, delegateHandlesKey key: String) -> Bool { ["currentSong", "playerState", "playerPosition", "soundVolume", "shuffling"].contains(key) }
}
let app = NSApplication.shared, d = Delegate(); app.setActivationPolicy(.accessory); app.delegate = d
/// What a script gets from this player. It asks itself, and that needs nobody's leave.
DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
    var wrong: NSDictionary?
    let said = NSAppleScript(source: "tell application id \"com.spotify.client\" to return (name of current track) & \", \" & (player state as text) & \", \" & (artwork url of current track) & \", \" & (duration of current track as text)")?.executeAndReturnError(&wrong).stringValue
    try? (said ?? "nothing: \(wrong ?? [:])").write(toFile: "/tmp/song.txt", atomically: true, encoding: .utf8)
}
app.run()
