// Temporary: put behind the part of Perch's own source that takes the sound of an app (AudioHW, AppRoute), so that the same code runs without Perch around it.
// listen PID SECONDS FILE : is there any sound in what the process plays, before anything of Perch or of the loop device touches it?
// cycle PID COUNT LEVEL FILE KIND : takes the sound of the process and gives it back, COUNT times. KIND: close (as Perch does), twice (closed and made again at once), exit (the program ends with it open), kill (it is killed)
func earsNow() -> String { String(format: "%.3f", Date().timeIntervalSince1970) }
func earsObject(_ pid: pid_t) -> AudioObjectID? {
    AudioHW.list(AudioHW.system, kAudioHardwarePropertyProcessObjectList).first { AudioHW.get($0, kAudioProcessPropertyPID, kAudioObjectPropertyScopeGlobal, pid_t(0)) == pid }
}
let earsArgs = Array(CommandLine.arguments.dropFirst())
var earsLines: [String] = []
func earsSay(_ s: String, _ file: String) { earsLines.append(s); try? (earsLines.joined(separator: "\n") + "\n").write(toFile: file, atomically: true, encoding: .utf8) }
guard earsArgs.count >= 4, let earsPid = pid_t(earsArgs[1]) else { exit(2) }
switch earsArgs[0] {
case "listen":
    let file = earsArgs[3]
    guard let object = earsObject(earsPid) else { earsSay("no object for \(earsPid)", file); exit(1) }
    guard let made = earsRoute(object, 0, false) else { earsSay("no route", file); exit(1) }
    usleep(useconds_t((Double(earsArgs[2]) ?? 2) * 1_000_000))
    earsSay("heard \(made.hasHeard ? 1 : 0)", file); made.close(); exit(0)
case "cycle":
    let file = earsArgs[4], kind = earsArgs[5], level = Float(earsArgs[3]) ?? 0.19
    guard let object = earsObject(earsPid) else { earsSay("no object for \(earsPid)", file); exit(1) }
    for n in 0..<(Int(earsArgs[2]) ?? 1) {
        earsSay("\(n) take \(earsNow())", file)
        guard var made = earsRoute(object, level, true) else { earsSay("\(n) failed \(earsNow())", file); continue }
        if kind == "twice" { for _ in 0..<3 { made.close(); if let next = earsRoute(object, level, true) { made = next } } }
        earsSay("\(n) taken \(earsNow())", file); usleep(900_000); earsSay("\(n) give \(earsNow()) heard \(made.hasHeard ? 1 : 0)", file)
        if kind == "exit" { exit(0) }
        if kind == "kill" { kill(getpid(), SIGKILL) }
        made.close(); earsSay("\(n) given \(earsNow())", file); usleep(900_000)
    }
    earsSay("end \(earsNow())", file); exit(0)
default: exit(2)
}
