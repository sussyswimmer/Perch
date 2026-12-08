import AppKit
import SQLite3
import SwiftUI

// A notice for a message that arrives in Messages, with a field to answer it. macOS has no
// interface for this. Perch reads the Messages database, which needs Full Disk Access, and
// sends the answer through Messages' own scripting. Off until it is turned on in Settings.
// Only text: pictures, video and voice messages show as "Attachment".

@MainActor
final class MessagesWatcher: ObservableObject {
    static let shared = MessagesWatcher()

    struct Incoming: Sendable {
        let row: Int64
        let sender: String
        let text: String
        let chat: String
    }

    /// Why there are no notices, in words for Settings.
    @Published private(set) var problem: String?
    private var timer: Timer?
    private var lastRow: Int64 = -1
    private var busy = false
    nonisolated private static let path = NSHomeDirectory() + "/Library/Messages/chat.db"

    private init() {}

    func apply() {
        let prefs = NotchPrefs.shared
        if prefs.enabled, prefs.noticeMessages {
            guard timer == nil else { return }
            lastRow = -1
            timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.check() }
            }
            timer?.tolerance = 0.5
            check()
        } else {
            timer?.invalidate()
            timer = nil
            problem = nil
        }
    }

    private func check() {
        guard !busy, Power.shared.awake else { return }
        busy = true
        let after = lastRow
        DispatchQueue.global(qos: .utility).async {
            let result = Self.read(after: after)
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self.busy = false
                    // Turned off while this was reading: nothing to show.
                    guard self.timer != nil else { return }
                    guard result.readable else {
                        self.problem = "Needs Full Disk Access"
                        return
                    }
                    self.problem = nil
                    self.lastRow = result.last
                    if let newest = result.rows.last {
                        NoticeCenter.shared.post(.message(sender: newest.sender, text: newest.text, chat: newest.chat), hold: 7)
                    }
                }
            }
        }
    }

    /// Reads the messages that came in after a row. The first call only finds the newest row,
    /// so messages from before Perch started are never shown.
    nonisolated private static func read(after: Int64) -> (rows: [Incoming], last: Int64, readable: Bool) {
        var opened: OpaquePointer?
        guard sqlite3_open_v2(path, &opened, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db = opened else {
            sqlite3_close(opened)
            return ([], after, false)
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        if after < 0 {
            guard sqlite3_prepare_v2(db, "SELECT IFNULL(MAX(ROWID), 0) FROM message", -1, &statement, nil) == SQLITE_OK else { return ([], after, false) }
            defer { sqlite3_finalize(statement) }
            return sqlite3_step(statement) == SQLITE_ROW ? ([], sqlite3_column_int64(statement, 0), true) : ([], after, false)
        }
        let sql = """
        SELECT m.ROWID, m.text, m.attributedBody, h.id, c.guid, c.display_name
        FROM message m
        LEFT JOIN handle h ON m.handle_id = h.ROWID
        LEFT JOIN chat_message_join j ON j.message_id = m.ROWID
        LEFT JOIN chat c ON c.ROWID = j.chat_id
        WHERE m.ROWID > ? AND m.is_from_me = 0 AND m.associated_message_type = 0
        ORDER BY m.ROWID ASC LIMIT 5
        """
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else { return ([], after, false) }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int64(statement, 1, after)
        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        var rows: [Incoming] = []
        var last = after
        while sqlite3_step(statement) == SQLITE_ROW {
            let row = sqlite3_column_int64(statement, 0)
            last = max(last, row)
            var body = text(1) ?? ""
            if body.isEmpty, let bytes = sqlite3_column_blob(statement, 2) {
                // Newer macOS keeps the words in an archived attributed string.
                body = words(in: Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 2)))) ?? ""
            }
            body = body.replacingOccurrences(of: "\u{FFFC}", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            let group = text(5) ?? ""
            let from = text(3) ?? "Someone"
            guard let chat = text(4) else { continue }
            rows.append(Incoming(row: row, sender: group.isEmpty ? from : from + " in " + group, text: body.isEmpty ? "Attachment" : body, chat: chat))
        }
        return (rows, last, true)
    }

    /// The words inside an archived attributed string, found by hand. The archive is never
    /// unpacked into objects: its bytes came from outside this Mac.
    nonisolated private static func words(in data: Data) -> String? {
        let bytes = [UInt8](data)
        guard let name = data.range(of: Data("NSString".utf8)) else { return nil }
        // After the class name come a few bytes, a "+", and the length of the text.
        var index = name.upperBound
        let limit = min(index + 16, bytes.count)
        while index < limit, bytes[index] != 0x2B { index += 1 }
        index += 1
        guard index < bytes.count else { return nil }
        var length = Int(bytes[index])
        index += 1
        if length == 0x81 {
            guard index + 1 < bytes.count else { return nil }
            length = Int(bytes[index]) | Int(bytes[index + 1]) << 8
            index += 2
        }
        guard length > 0, length < 0x80 || length >= 0x80, index + length <= bytes.count else { return nil }
        return String(bytes: bytes[index..<(index + length)], encoding: .utf8)
    }

    /// Sends a text answer to a chat through Messages.
    func reply(_ text: String, chat: String) {
        // Both values go into the script as quoted strings, with the two marks that could end a string made harmless.
        func quoted(_ value: String) -> String {
            let plain = String(value.unicodeScalars.filter { $0.value >= 32 || $0 == "\t" })
            return "\"" + plain.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let source = "tell application \"Messages\" to send " + quoted(text) + " to chat id " + quoted(chat)
        MediaController.scriptQueue.async {
            let sent = MediaController.runScript(source) != nil
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    NoticeCenter.shared.post(.info(
                        symbol: sent ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        title: sent ? "Sent" : "Not sent",
                        detail: sent ? "Your answer is on its way" : "Messages did not take it. Allow Perch to control Messages under Automation."
                    ))
                }
            }
        }
    }
}

/// The inside of a message notice: who, what, and a field to answer.
struct MessageNotice: View {
    let sender: String
    let text: String
    let chat: String
    @State private var answer = ""
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(String(sender.first { $0.isLetter || $0.isNumber } ?? "?").uppercased())
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Film.ink)
                    .frame(width: 32, height: 32)
                    .overlay(Circle().strokeBorder(Film.strong, lineWidth: 1))
                VStack(alignment: .leading, spacing: 1) {
                    Text(sender).font(.system(size: 13, weight: .semibold)).foregroundStyle(Film.ink).lineLimit(1).truncationMode(.middle)
                    Text(text).font(.system(size: 12)).foregroundStyle(Film.secondary).lineLimit(2)
                }
                Spacer(minLength: 4)
                Button { NoticeCenter.shared.dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(Film.secondary)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(Film.hairline, lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
            }
            HStack(spacing: 6) {
                TextField("Reply", text: $answer, prompt: Text("Reply").foregroundColor(Film.label))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(Film.ink)
                    .focused($typing)
                    .onSubmit(send)
                Button(action: send) {
                    // A white block with a dark arrow once there is something to send. Its corner
                    // is the field's less the space between them.
                    Image(systemName: "arrow.up").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(answer.isEmpty ? Film.label : Film.onInk)
                        .frame(width: 20, height: 20)
                        .background(answer.isEmpty ? Color.clear : Film.ink, in: Film.shape(Film.Radius.xs))
                        .overlay(Film.shape(Film.Radius.xs).strokeBorder(answer.isEmpty ? Film.hairline : Film.ink, lineWidth: 1))
                        .contentShape(Film.shape(Film.Radius.xs))
                }
                .buttonStyle(.plain)
                .disabled(answer.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Send")
            }
            .padding(.leading, 11)
            .padding(.trailing, 4)
            .frame(height: 28)
            .filmPane(Film.well, radius: Film.Radius.m)
        }
        // A notice that is being read or answered stays until it is closed.
        .onHover { if $0 { NoticeCenter.shared.keep() } }
        .onChange(of: typing) { _, now in if now { NoticeCenter.shared.keep() } }
        .onExitCommand { NoticeCenter.shared.dismiss() }
    }

    private func send() {
        let words = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return }
        MessagesWatcher.shared.reply(words, chat: chat)
    }
}
