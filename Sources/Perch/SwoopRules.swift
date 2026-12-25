import Foundation

// What Swoop asks about before it does it, and what it never does. The model is told to ask as
// well (SwoopTalk.instructions), but a model can be wrong or be talked into something by a page
// it reads, so Perch looks for itself: at the name of the button under a click, at the field that
// has the keyboard, at the app in front. It can only judge what an app tells Accessibility. A
// button without a name, or one painted on a canvas, passes here, and then the model's own
// question is the only one.

/// What lies under a click, or has the keyboard.
struct SwoopThing: Equatable {
    /// As Accessibility calls it, such as "AXButton".
    var role = ""
    /// The words on it.
    var label = ""
    /// What an app calls a field without showing it.
    var hint = ""
    /// The app it is in, by its bundle ID and by its name.
    var app = ""
    var appName = ""
    var secure = false

    var isText: Bool { ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(role) }
    var isButton: Bool { ["AXButton", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXPopUpButton", "AXDockItem"].contains(role) }
}

enum SwoopStake: String, CaseIterable {
    case send, post, submit, delete, pay, sign, install, end, leave, run, settings, card

    /// Sending, posting and handing in are one thing to a person who was asked about it.
    var group: SwoopStake { self == .post || self == .submit ? .send : self }

    /// Asked about even when the person chose not to be asked.
    var always: Bool { self == .pay || self == .card }

    /// One yes is enough for the whole request. Logging out and shutting down (`end`) are asked
    /// about each time: a yes to quitting one app is no yes to that.
    var once: Bool { self == .settings || self == .leave }
}

enum SwoopRules {
    // MARK: Places it stays out of

    /// Password managers and the windows in which macOS asks for a password or a permission.
    /// They are left out of the pictures, and no click or key goes to them.
    private static let closed: Set<String> = [
        "com.1password.1password", "com.agilebits.onepassword7", "com.agilebits.onepassword-osx", "com.bitwarden.desktop",
        "org.keepassxc.keepassxc", "com.dashlane.dashlanephonefinal", "com.dashlane.dashlane", "com.lastpass.lastpass",
        "me.proton.pass.electron", "ch.protonmail.pass", "com.apple.keychainaccess", "com.apple.passwords",
        "com.apple.securityagent", "com.apple.localauthentication.uiagent", "com.apple.usernotificationcenter",
    ]
    private static let closedNames = ["1password", "bitwarden", "keepass", "dashlane", "lastpass", "proton pass", "keychain access", "passwords", "securityagent", "coreautha", "usernotificationcenter"]

    static func isClosed(app: String, name: String) -> Bool {
        if closed.contains(app.lowercased()) { return true }
        let name = name.lowercased()
        return closedNames.contains { name == $0 || name.hasPrefix($0 + " ") || ($0 != "passwords" && name.hasPrefix($0)) }
    }

    // MARK: Words

    /// The words that give a step away, in the languages Perch meets most.
    private static let words: [(SwoopStake, [String])] = [
        (.pay, ["buy", "pay", "purchase", "place order", "place your order", "order now", "confirm order", "donate", "subscribe now", "start trial", "send money", "transfer", "withdraw", "book now",
                "mua", "thanh toán", "đặt hàng", "chuyển tiền", "chuyển khoản", "购买", "購買", "支付", "付款", "下单", "转账"]),
        (.delete, ["delete", "remove", "erase", "trash", "bin", "discard", "don't save", "don’t save", "reset", "clear history", "revert", "cancel subscription", "deactivate",
                   "xóa", "xoá", "删除", "刪除", "清空", "移到废纸篓"]),
        (.send, ["send", "schedule send", "invite", "gửi", "发送", "發送", "傳送"]),
        (.post, ["post", "publish", "tweet", "comment", "go live", "đăng bài", "bình luận", "发布", "發布", "评论"]),
        (.submit, ["submit", "turn in", "hand in", "apply now", "finish attempt", "submit all", "nộp", "提交", "交作业"]),
        (.sign, ["sign", "sign and", "agree", "accept terms", "accept invitation", "accept and", "authorize", "authorise", "grant access", "allow", "đồng ý", "同意", "授权"]),
        (.install, ["install", "uninstall", "gỡ cài đặt", "安装", "卸载"]),
        (.end, ["log out", "sign out", "shut down", "restart", "đăng xuất", "khởi động lại", "tắt máy", "退出登录", "关机", "重新启动"]),
        (.leave, ["quit", "force quit", "退出"]),
        (.run, ["run", "execute", "command", "terminal"]),
    ]

    private static func plain(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// True when the words stand in the text by themselves, not as part of another word. Chinese
    /// has no spaces between words, so there a part is enough.
    static func holds(_ text: String, _ phrase: String) -> Bool {
        var start = text.startIndex
        while let found = text.range(of: phrase, range: start..<text.endIndex) {
            if phrase.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF }) { return true }
            let before = found.lowerBound == text.startIndex || !isLetter(text[text.index(before: found.lowerBound)])
            let after = found.upperBound == text.endIndex || !isLetter(text[found.upperBound])
            if before, after { return true }
            start = text.index(after: found.lowerBound)
        }
        return false
    }

    private static func isLetter(_ character: Character) -> Bool { character.isLetter || character.isNumber }

    /// What a question put to the person is about. A yes to it covers a step of that sort.
    static func about(_ question: String) -> Set<SwoopStake> {
        let text = plain(question)
        return Set(words.filter { entry in entry.1.contains { holds(text, $0) } }.map(\.0.group))
    }

    // MARK: Clicks

    static func click(_ thing: SwoopThing) -> SwoopStake? {
        if thing.app.lowercased() == "com.apple.systempreferences", ["AXCheckBox", "AXSwitch", "AXButton", "AXPopUpButton", "AXRadioButton", "AXSlider"].contains(thing.role) {
            // Restart Now is more than a setting.
            let label = plain(thing.label)
            return words.contains { stake, list in stake == .end && list.contains { holds(label, $0) } } ? .end : .settings
        }
        guard !thing.isText else { return nil }
        let label = plain(thing.label)
        // "Delete…" opens a window that asks again.
        guard !label.isEmpty, !label.hasSuffix("…"), !label.hasSuffix("...") else { return nil }
        // A title in the menu bar only opens its menu, and signing in is not signing.
        guard thing.role != "AXMenuBarItem", !["sign in", "sign up", "log in"].contains(where: { holds(label, $0) }) else { return nil }
        // Bare text is mostly there to be read, such as the folder named Trash. It counts when it
        // is nothing but the word, as on a button a web page made out of text.
        if ["AXStaticText", "AXCell", "AXRow", "AXHeading"].contains(thing.role) {
            return words.first { stake, list in stake != .run && list.contains(label) && !["trash", "bin", "post", "comment", "transfer"].contains(label) }?.0
        }
        // So is a long one: the headline "How to delete a file".
        let count = label.split(whereSeparator: \.isWhitespace).count
        guard count <= (thing.isButton ? 8 : 3), label.count <= 60 else { return nil }
        return words.first { stake, list in stake != .run && list.contains { holds(label, $0) } }?.0
    }

    /// The Paste of a menu, by its name or by the key beside it (SwoopEyes puts it in `hint`).
    static func pastes(_ thing: SwoopThing) -> Bool {
        guard thing.role == "AXMenuItem" else { return false }
        let label = plain(thing.label)
        return thing.hint.uppercased() == "V" || ["paste", "dán", "粘贴", "貼上"].contains { holds(label, $0) }
    }

    // MARK: Keys

    private static let terminals: Set<String> = [
        "com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "com.github.wez.wezterm", "co.zeit.hyper",
    ]
    private static let chats: Set<String> = [
        "com.apple.mobilesms", "com.apple.ichat", "net.whatsapp.whatsapp", "ru.keepcoder.telegram", "org.telegram.desktop", "com.tinyspeck.slackmacgap", "com.hnc.discord",
        "com.vng.zalo", "com.tencent.xinwechat", "com.microsoft.teams2", "com.microsoft.teams", "org.whispersystems.signal-desktop", "com.facebook.archon", "jp.naver.line.mac",
    ]
    private static let documents: Set<String> = [
        "com.apple.notes", "com.apple.textedit", "com.apple.iwork.pages", "com.apple.iwork.keynote", "com.apple.iwork.numbers", "com.microsoft.word", "com.microsoft.powerpoint", "com.microsoft.excel",
        "md.obsidian", "net.shinyfrog.bear", "com.apple.dt.xcode", "com.apple.mail", "com.apple.reminders", "com.apple.ical", "com.apple.finder",
    ]
    private static let browsers: Set<String> = [
        "com.apple.safari", "com.google.chrome", "com.google.chrome.canary", "com.microsoft.edgemac", "com.brave.browser", "company.thebrowser.browser", "company.thebrowser.dia", "com.vivaldi.vivaldi",
        "com.operasoftware.opera", "org.mozilla.firefox", "app.zen-browser.zen", "com.openai.atlas",
    ]
    /// Apps in which Delete by itself throws something away.
    private static let lists: Set<String> = ["com.apple.mail", "com.apple.photos", "com.apple.ical", "com.apple.reminders", "com.apple.addressbook", "com.microsoft.outlook", "com.apple.notes"]

    static func isTerminal(_ app: String) -> Bool { terminals.contains(app.lowercased()) }

    private static let looking = ["search", "find", "filter", "address", "url", "location", "go to", "tìm", "tìm kiếm", "搜索", "搜尋", "查找"]
    private static let writing = ["message", "reply", "comment", "chat", "ask", "prompt", "compose", "post", "write", "tin nhắn", "trả lời", "bình luận", "消息", "回复", "评论"]
    private static let pages = ["document content", "document", "editor", "slide", "cell", "formula"]

    /// Return in a field: does it send what is in it?
    static func sends(_ field: SwoopThing) -> SwoopStake? {
        let app = field.app.lowercased()
        if terminals.contains(app) { return .run }
        guard field.isText else { return nil }
        let name = plain(field.label + " " + field.hint)
        // Writing comes before looking: "Search or message" is where people write.
        let writes = writing.contains { holds(name, $0) }
        if field.role == "AXSearchField" || (!writes && looking.contains { holds(name, $0) }) { return nil }
        if chats.contains(app) { return .send }
        if documents.contains(app) { return nil }
        if writes { return .send }
        // A larger field in a web page is a message or a post, unless it is a document.
        if browsers.contains(app), field.role == "AXTextArea", !pages.contains(where: { holds(name, $0) }) { return .send }
        return nil
    }

    /// - Parameters:
    ///   - front: the app that gets the key.
    ///   - focus: what has the keyboard in it, when the app says.
    ///   - standard: the button Return presses in the window in front, when it has one.
    static func key(_ stroke: SwoopStroke, front: String, focus: SwoopThing?, standard: SwoopThing? = nil) -> SwoopStake? {
        let app = front.lowercased()
        let held = stroke.mods.subtracting([.function])
        let text = focus?.isText == true
        if stroke.isReturn {
            // With Shift, Option or Control as well: a shell runs the line all the same.
            if terminals.contains(app), !held.contains(.command) { return .run }
            if held == [.command] || held == [.control] {
                if app == "com.apple.finder" { return nil }
                return documents.contains(app) && app != "com.apple.mail" ? nil : .send
            }
            guard held.isEmpty else { return nil }
            if let focus, text {
                if let stake = sends(focus) { return stake }
                return focus.role == "AXTextArea" ? nil : standard.flatMap(click)
            }
            return focus.flatMap { $0.isButton ? click($0) : nil } ?? standard.flatMap(click)
        }
        switch stroke.key {
        case .code(49) where held.isEmpty:
            // Space presses the button that has the keyboard.
            return focus.flatMap { $0.isButton ? click($0) : nil }
        case .code(51), .code(117):
            if held.contains(.command) { return text ? nil : .delete }
            return held.isEmpty && !text && lists.contains(app) ? .delete : nil
        case .code(53) where held == [.command, .option]:
            return .leave
        case .character("q") where held.contains(.command):
            // With Shift it logs out.
            return held.contains(.shift) ? .end : .leave
        case .character(let sign) where held == [.control] && terminals.contains(app) && ["m", "j", "o"].contains(sign.lowercased()):
            // Return by another name.
            return .run
        case .character("d") where held == [.command, .shift] && app == "com.apple.mail":
            return .send
        default:
            return nil
        }
    }

    // MARK: Text

    /// A card number by its length and its check digit.
    static func hasCard(_ text: String) -> Bool {
        var digits: [Int] = []
        func isCard() -> Bool {
            guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
            let sum = digits.reversed().enumerated().reduce(0) { total, item in
                guard item.offset % 2 == 1 else { return total + item.element }
                let double = item.element * 2
                return total + (double > 9 ? double - 9 : double)
            }
            return sum % 10 == 0
        }
        for character in text {
            if let digit = character.wholeNumberValue, character.isASCII {
                digits.append(digit)
            } else if character == " " || character == "-" {
                continue
            } else {
                if isCard() { return true }
                digits = []
            }
        }
        return isCard()
    }

    // MARK: Answers

    /// A spoken or typed yes. Anything else is not one.
    static func isYes(_ text: String) -> Bool {
        let said = plain(text).filter { $0.isLetter || $0.isWhitespace }.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return ["yes", "yes please", "yeah", "yep", "sure", "ok", "okay", "allow", "allow it", "go ahead", "do it", "yes do it", "yes go ahead", "confirm", "có", "được", "vâng", "ừ", "đồng ý", "好", "好的", "可以", "是", "是的", "对"].contains(said)
    }

    // MARK: Questions

    static func question(_ stake: SwoopStake, _ thing: SwoopThing?, press: String? = nil, typed: String = "") -> String {
        let place = thing.map { $0.appName.isEmpty ? "" : " in " + $0.appName } ?? ""
        switch stake {
        case .run:
            let line = typed.trimmingCharacters(in: .whitespacesAndNewlines)
            if let press, press.hasPrefix("⌃"), press.count == 2 {
                return "Press " + press + place + "?" + (line.isEmpty ? "" : " It may run what is typed there.\n" + String(line.prefix(300)))
            }
            return line.isEmpty ? "Press Return" + place + "?" : "Run this" + place + "?\n" + String(line.prefix(300))
        case .card: return "Type a card number" + place + "?"
        case .settings: return "Change something in System Settings?"
        default: break
        }
        if let press {
            let why = [.send, .post, .submit].contains(stake) ? " It may send what is written there." : ""
            return "Press " + press + place + "?" + why
        }
        let label = String((thing?.label ?? "").split(whereSeparator: \.isNewline).joined(separator: " ").prefix(60))
        return "Click “" + label + "”" + place + "?"
    }
}
