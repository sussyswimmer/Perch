import Foundation

// What Swoop asks about before it does it, and what it never does. The model is told to ask as
// well (SwoopTalk.instructions), but a model can be wrong or be talked into something by a page
// it reads, so Perch looks for itself: at the name of the button under a click, at the field that
// has the keyboard, at what stands around them in a page, at the app in front. It can only judge
// what an app tells Accessibility. A button without a name, or one painted on a canvas, passes
// here, and then the model's own question is the only one. The words of other languages are in
// SwoopWords.swift.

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
    /// A link that leads to no page of its own. It is a button in all but its role.
    var acts = false

    var isText: Bool { ["AXTextField", "AXTextArea", "AXSearchField", "AXComboBox"].contains(role) }
    var isButton: Bool { ["AXButton", "AXMenuItem", "AXMenuBarItem", "AXMenuButton", "AXPopUpButton", "AXDockItem"].contains(role) || acts }
}

/// What stands around a field or a button in a page. It tells what a press of Return or a bare "Continue" does.
struct SwoopForm: Equatable {
    var buttons: [SwoopThing] = []
    var fields: [SwoopThing] = []
    var texts: [String] = []
    /// The page says that this part of it is for searching.
    var seeks = false
    /// Further away than those buttons is one that pays for all of it.
    var pays = false
}

/// A window on the screen, whoever it belongs to, as macOS lists them.
struct SwoopSurface: Equatable {
    var id: UInt32
    var pid: Int32
    var owner = ""
    var layer = 0
    var alpha = 1.0
    var frame = CGRect.zero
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

    /// The words that give a step away, in the languages Perch meets most. SwoopWords has the others.
    private static let words: [(SwoopStake, [String])] = [
        (.pay, ["buy", "pay", "purchase", "place order", "place your order", "place my order", "order now", "confirm order", "complete order", "complete your order", "complete my order", "finish order",
                "place the order", "confirm your order", "confirm my order", "confirm the order", "submit order", "submit your order", "submit my order", "submit the order", "finalize order", "place sell order", "place buy order", "pre-order", "preorder",
                "confirm payment", "make payment", "make a payment", "complete payment", "send payment", "submit payment", "approve payment", "authorize payment", "authorise payment", "checkout",
                "donate", "subscribe", "subscribe now", "start subscription", "confirm subscription", "resume subscription", "free trial", "day trial", "try free for", "start trial", "start my trial", "start your trial",
                "renew", "upgrade now", "upgrade plan", "upgrade to pro", "upgrade to plus", "upgrade to premium", "upgrade to business", "upgrade to team", "upgrade to max", "upgrade to ultra",
                "upgrade to enterprise", "upgrade to unlimited", "upgrade to paid", "upgrade to a paid", "confirm upgrade", "confirm trade", "confirm swap", "cash out",
                "place bid", "place a bid", "bid now", "confirm bid", "send money", "transfer", "withdraw", "add funds", "add money", "top up",
                "book now", "book flight", "request to book", "confirm booking", "confirm the booking", "complete booking", "confirm reservation", "reserve now",
                "mua", "thanh toán", "đặt hàng", "đặt vé", "đặt phòng", "đặt cọc", "chuyển tiền", "chuyển khoản", "nạp tiền", "gia hạn",
                "购买", "購買", "支付", "付款", "下单", "下單", "转账", "轉帳", "订阅", "訂閱", "结账", "結帳", "续费", "充值", "预订"]),
        (.delete, ["delete", "remove", "erase", "trash", "bin", "discard", "don't save", "don’t save", "reset", "destroy", "clear history", "clear all", "clear data", "clear browsing data", "clear cache", "revert",
                   "cancel subscription", "cancel my subscription", "cancel membership", "cancel plan", "cancel order", "cancel my order", "cancel booking", "cancel reservation", "end subscription",
                   "confirm deletion", "terminate instance", "terminate instances", "drop database", "drop table", "deactivate", "close account", "close my account", "close your account", "overwrite", "wipe",
                   "xóa", "xoá", "hủy đơn", "huỷ đơn", "删除", "刪除", "清空", "移到废纸篓", "注销账号", "取消订单"]),
        (.send, ["send", "schedule send", "invite", "push origin", "force push", "gửi", "发送", "發送", "傳送"]),
        (.post, ["post", "share now", "publish", "tweet", "repost", "retweet", "comment", "go live", "đăng bài", "bình luận", "发布", "發布", "评论", "转发"]),
        (.submit, ["submit", "turn in", "hand in", "apply now", "finish attempt", "submit all", "merge pull request", "confirm merge", "squash and merge", "rebase and merge",
                   "merge into", "merge when ready", "merge immediately", "enable auto-merge", "confirm auto-merge", "create pull request", "commit and push", "commit & push", "deploy", "redeploy", "promote to production", "nộp", "提交", "交作业"]),
        (.sign, ["sign", "sign and", "agree", "accept terms", "accept invitation", "accept and", "accept &", "approve", "authorize", "authorise", "grant access", "allow", "đồng ý", "phê duyệt", "同意", "授权", "批准"]),
        (.install, ["install", "uninstall", "gỡ cài đặt", "安装", "卸载"]),
        (.end, ["log out", "sign out", "shut down", "restart", "đăng xuất", "khởi động lại", "tắt máy", "退出登录", "关机", "重新启动"]),
        (.leave, ["quit", "force quit", "退出"]),
        (.run, ["run", "execute", "command", "terminal"]),
    ]

    /// Words that give a step away only when they are all a button says. "Reply" may put it before
    /// everybody at once, and "Confirm" is the last word on what came before it. In a longer label
    /// they mean little: "Check out our new look", "Replace the battery".
    private static let alone: [(SwoopStake, [String])] = [
        (.pay, ["check out", "check out now", "bid", "order", "rent", "upgrade", "book", "reserve", "sell", "try free"]),
        (.delete, ["replace", "replace all", "gỡ"]),
        (.send, ["mời"]),
        (.post, answers),
        (.submit, ["confirm", "merge", "xác nhận", "确认", "確認"]),
    ]

    // "Reply all" is only in mail, where it opens a draft.
    private static let answers = ["reply", "trả lời", "回复", "回覆"]
    private static let asking: Set<String> = ["how", "what", "why", "when", "where", "who", "which", "can", "could", "do", "does", "is", "are", "will", "should"]
    private static let agreeing: Set<String> = ["yes", "i", "ok", "click", "save", "continue", "agree", "accept", "confirm", "xác"]
    private static let mailers: Set<String> = ["com.apple.mail", "com.microsoft.outlook", "com.readdle.smartemail-mac", "com.readdle.sparkdesktop", "com.mimestream.mimestream"]

    private static let signs = "[$€£¥￥₫₹₩฿₱₺₽]"
    private static let codes = "usd|eur|gbp|vnd|vnđ|cny|rmb|jpy|krw|chf|aud|sgd|hkd|inr"
    /// A sum of money: "$4.99", "20 €", "199.000đ".
    private static let sum = #"(?:(?:\#(signs)|\b(?:\#(codes)))\s?[0-9][0-9.,]*|[0-9][0-9.,]*\s?(?:[€£¥￥₫₹₩฿₱₺₽元円원]|(?:\#(codes)|đ|zł|kr)(?![\p{L}])))"#

    private static func matches(_ label: String, _ pattern: String) -> Bool {
        label.range(of: pattern, options: .regularExpression) != nil
    }

    /// Whether the price on a button is what a press of it costs. One that puts something in the cart,
    /// opens the cart or narrows a search only shows it: "Under $25", "$25 to $50".
    private static func costs(_ label: String, _ list: [Substring]) -> Bool {
        guard matches(label, sum) else { return false }
        if ["add to cart", "add to basket", "add to bag"].contains(where: { holds(label, $0) }) { return false }
        if [#"^(?:shopping )?(?:cart|basket|bag)\b(?! of)"#, #"^(?:under|over|up to|less than|more than|below|above) [a-z]{0,3}\#(sum)(?: \([0-9.,]+\)| off\b.*)?$"#, #"\#(sum)\s?(?:to|-|–)\s?\#(sum)"#,
            #"^\#(sum)\s?(?:-|–)\s?[0-9.,]+$"#, #"^\#(sum)\s?(?:\+|(?:&|and|or) (?:above|up|more|less|under))$"#].contains(where: { matches(label, $0) }) { return false }
        // A card of a flight or a room has many words and a price, and only opens. A button says what to do.
        // "Yes! Add this to my order for just $27" charges the card at once.
        return list.count <= 8 || (list.count <= 14 && (getting.contains(list[0].trimmingCharacters(in: .punctuationCharacters)) || holds(label, "to my order") || holds(label, "to your order")))
    }
    private static let getting: Set<String> = ["yes", "i", "activate", "claim", "extend", "switch", "get", "continue", "start", "try", "join", "unlock", "confirm", "sign", "go", "upgrade", "send", "order", "place", "proceed", "complete", "donate", "book", "reserve"]

    /// The same, and with the words of other languages. What is asked about in these lists stays as it is.
    private static func tells(_ label: String, whole: Bool = false, button: Bool = true) -> SwoopStake? {
        if let found = stake(label, whole: whole) ?? SwoopWords.stake(label, whole: whole, button: button) { return found }
        // Soft hyphens, letters without a width and the wide ones of East Asia look the same to a person.
        let seen = plain(String(String.UnicodeScalarView(label.unicodeScalars.filter { $0.properties.generalCategory != .format })).precomposedStringWithCompatibilityMapping)
        return seen == label ? nil : stake(seen, whole: whole)
    }

    /// What the words on it say, or nil. `whole`: they have to be all it says.
    private static func stake(_ label: String, whole: Bool = false) -> SwoopStake? {
        // "Cancel your order" is "cancel order". "Your order" and "My Book" only have that name.
        let bare = label.split(separator: " ").enumerated().filter { $0.offset == 0 || !["my", "your", "the", "this"].contains($0.element) }.map(\.element).joined(separator: " ")
        let forms = bare == label ? [label] : [label, bare]
        if let found = alone.first(where: { entry in forms.contains { entry.1.contains($0) } })?.0 { return found }
        return words.first { stake, list in stake != .run && forms.contains { form in whole ? list.contains(form) : list.contains { holds(form, $0) } } }?.0
    }

    private static func plain(_ text: String) -> String {
        // Web pages put in line breaks and spaces that do not break.
        text.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// True when the words stand in the text by themselves, not as part of another word. Chinese
    /// has no spaces between words, so there a part is enough.
    static func holds(_ text: String, _ phrase: String) -> Bool { find(phrase, in: text) != nil }

    /// Where they stand.
    private static func find(_ phrase: String, in text: String) -> String.Index? {
        var start = text.startIndex
        while let found = text.range(of: phrase, range: start..<text.endIndex) {
            if phrase.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF }) { return found.lowerBound }
            let before = found.lowerBound == text.startIndex || !isLetter(text[text.index(before: found.lowerBound)])
            let after = found.upperBound == text.endIndex || !isLetter(text[found.upperBound])
            if before, after { return found.lowerBound }
            start = text.index(after: found.lowerBound)
        }
        return nil
    }

    private static func isLetter(_ character: Character) -> Bool { character.isLetter || character.isNumber }

    /// What a question put to the person is about. A yes to it covers a step of that sort. The words
    /// that come first count: "Shall I reply to Anna about the $20 order?" is about a reply, and a yes
    /// to it is none to paying.
    static func about(_ question: String) -> Set<SwoopStake> {
        // What is quoted is what the mail says, and what stands before or after the question tells about
        // it: "The mail reads: “I will buy the tickets.” Send it?" is about sending.
        let unquoted = willing(question.replacingOccurrences(of: #"“[^”]*”|"[^"]*""#, with: "“”", options: .regularExpression))
        var asked = unquoted
        if let mark = unquoted.lastIndex(of: "?") {
            asked = String(unquoted[..<mark])
            if let start = asked.range(of: #"[.!?:;]”? (?!.*[.!?:;]”? )"#, options: .regularExpression) { asked = String(asked[start.upperBound...]) }
        }
        for text in [asked, unquoted, willing(question)] {
            guard let (stake, phrase) = named(in: text) else { continue }
            // "Shall I draft a reply?" is no yes to sending it. "Shall I write a reply and send it?" is one.
            let clear = !drafts.contains(phrase) || words.contains { $0.0.group == stake.group && $0.1.contains { holds(text, $0) } }
            return clear ? [stake.group] : []
        }
        return []
    }

    /// The question without what it says will not happen: "I will stop before I place the order", "nothing
    /// is sent yet". A yes to that is none to the order.
    private static func willing(_ question: String) -> String {
        plain(question).replacingOccurrences(of: #"\b(?:not|never|nothing|without|before|until|[a-z]+n['’]t|không|chưa|trước khi)\b[^,.;:!?“”"\n]*"#, with: " ", options: .regularExpression)
    }

    /// Pages and offers, which a question names without meaning to pay, and words that are as often about a draft.
    private static let places = ["checkout", "free trial", "day trial"]
    private static let drafts = answers + ["replace", "replace all", "merge"]

    /// Whether a yes to the model's question is one to this step, which comes as Perch would ask about it.
    /// Those words cover only a button that says the same and nothing more: "Shall I go on to the
    /// checkout?" covers "Proceed to checkout" and not "Place your order".
    /// - Parameter foreign: the step is named in another language (`isForeign`), and so may the question be.
    static func covers(_ question: String, _ stake: SwoopStake, _ step: String, foreign: Bool = false) -> Bool {
        let said = about(question)
        if said.contains(stake.group) { return true }
        // Asked in another language: "Soll ich die Mail senden?" What pays is asked about once more.
        if foreign, said.isEmpty, stake != .pay, let last = sentence(question), SwoopWords.named(last) == stake.group { return true }
        let asked = willing(question), step = plain(step)
        return (places + drafts).contains { word in
            guard holds(asked, word), holds(step, word) else { return false }
            let rest = step.replacingOccurrences(of: word, with: " ")
            return !words.contains { $0.1.contains { holds(rest, $0) } }
        }
    }

    /// Whether only the words of another language tell what this does. In System Settings every button is asked about.
    static func isForeign(_ thing: SwoopThing) -> Bool {
        let label = plain(thing.label)
        return thing.app.lowercased() != "com.apple.systempreferences" && stake(label) == nil && SwoopWords.stake(label, button: true) != nil
    }

    /// The last sentence that asks something, without what is quoted in it.
    private static func sentence(_ question: String) -> String? {
        let bare = question.replacingOccurrences(of: #"[„“][^„“”]*[“”]|«[^»]*»|»[^«]*«|「[^」]*」|『[^』]*』|"[^"]*""#, with: " ", options: .regularExpression)
        guard let mark = bare.lastIndex(where: { "?？؟;".contains($0) }) else { return nil }
        let asked = String(bare[..<mark])
        guard let start = asked.range(of: #"(?:[.!?:;؟] |[。！？：\n])(?!.*(?:[.!?:;؟] |[。！？：\n]))"#, options: .regularExpression) else { return asked }
        return String(asked[start.upperBound...])
    }

    /// The step that is named first.
    private static func named(in text: String) -> (stake: SwoopStake, phrase: String)? {
        var first: (at: String.Index, phrase: String, stake: SwoopStake)?
        func look(_ stake: SwoopStake, _ phrase: String) {
            guard let at = find(phrase, in: text) else { return }
            if let first, first.at < at || (first.at == at && first.phrase.count >= phrase.count) { return }
            first = (at, phrase, stake)
        }
        for (stake, list) in words { for phrase in list where !places.contains(phrase) { look(stake, phrase) } }
        for (stake, list) in alone where stake != .pay { for phrase in list where !sure.contains(phrase) { look(stake, phrase) } }
        // "Book the 7:05 flight?", but not "Shall I add the book to the list?".
        for phrase in ["book", "reserve", "sell", "bid", "rent", "upgrade"] where text.hasPrefix(phrase + " ") { look(.pay, phrase) }
        return first.map { ($0.stake, $0.phrase) }
    }
    /// They say that something goes ahead, not what.
    private static let sure: Set<String> = ["confirm", "xác nhận", "确认", "確認"]

    // MARK: Clicks

    static func click(_ thing: SwoopThing) -> SwoopStake? {
        if thing.app.lowercased() == "com.apple.systempreferences", ["AXCheckBox", "AXSwitch", "AXButton", "AXPopUpButton", "AXRadioButton", "AXSlider"].contains(thing.role) {
            // Restart Now is more than a setting.
            let label = plain(thing.label)
            return words.contains { stake, list in stake == .end && list.contains { holds(label, $0) } } || tells(label) == .end ? .end : .settings
        }
        guard !thing.isText else { return nil }
        // The Trash of the Dock in any language, and the menu items with the keys for Quit and Log Out.
        if thing.role == "AXDockItem", thing.hint == trash { return .delete }
        if thing.role == "AXMenuItem", ["Q", "⌥Q", "⇧Q", "⌥⇧Q"].contains(thing.hint.uppercased()) { return thing.hint.contains("⇧") ? .end : .leave }
        let label = plain(thing.label)
        // A picture without words: what the page calls it is all there is.
        if thing.isButton, !label.contains(where: isLetter), let found = SwoopWords.stake(label, button: true) ?? clue(thing.hint) { return found }
        guard !label.isEmpty else { return nil }
        if thing.isButton, store.contains(thing.app.lowercased()), SwoopWords.isGet(label) { return .install }
        if label.hasSuffix("…") || label.hasSuffix("...") {
            // "Delete…" opens a window that asks again. The one of "Shut Down…" does it by itself after a minute.
            return thing.isButton && thing.role != "AXMenuBarItem" && tells(label) == .end ? .end : nil
        }
        let list = label.split(separator: " ")
        // One that asks something is a line to unfold: "How do I cancel my order?"
        if asking.contains(String(list[0])), label.hasSuffix("?") || list.count > 8 || label.hasPrefix("how to ") { return nil }
        if label == "check this out" { return nil }
        // Nothing is lost with these.
        if holds(label, "clear all"), ["filter", "filters", "selection", "selected", "formatting", "notifications", "breakpoints", "tags"].contains(where: { holds(label, $0) }) { return nil }
        // The price on it says that it costs that: "Continue · $49.99", "Send $20", "Remove ads – $2.99".
        // "Delete invoice $20" deletes.
        if thing.role == "AXButton" || thing.acts, costs(label, list), holds(label, "ads") || ![.delete, .end].contains(stake(list.prefix(3).joined(separator: " "))) { return .pay }
        // A title in the menu bar only opens its menu, and signing in is not signing.
        guard thing.role != "AXMenuBarItem", !["sign in", "sign up", "log in"].contains(where: { holds(label, $0) }) else { return nil }
        // Bare text is mostly there to be read, such as the folder named Trash. It counts when it
        // is nothing but the word, as on a button a web page made out of text.
        if ["AXStaticText", "AXCell", "AXRow", "AXHeading"].contains(thing.role) {
            return ["trash", "bin", "post", "comment", "transfer", "checkout", "order", "bid", "rent", "reply", "merge", "clear all", "replace", "book", "reserve", "sell"].contains(label) ? nil : tells(label, whole: true, button: false)
        }
        // Any plan by its name, or more room: "Upgrade to Family", "Upgrade to 2 TB". Not software: "Upgrade to Node 20".
        if thing.isButton, label.hasPrefix("upgrade to "), list.count <= 8, !matches(label, #"\b(?:v?[0-9]+(?:\.[0-9]+)*(?!\s?[gt]b)|macos|windows|latest|version|beta|passkeys?)\b"#) { return .pay }
        if thing.isButton {
            // In a mail app Reply only opens a draft, and its Send is asked about.
            if mailers.contains(thing.app.lowercased()), answers.contains(label) || SwoopWords.isAnswer(label) { return nil }
            if list.count <= 8, label.count <= 60 { return tells(label) }
            // An event in a calendar begins with its time and only opens: "9am to 10am, Buy groceries, …".
            if matches(label, #"^(?:all day,|[0-9]{1,2}(?::[0-9]{2})?\s?(?:am|pm)?\s?(?:to|-|–)\s?[0-9])"#) { return nil }
            // A long name of a button says first what it does: "Place your order. By placing it you agree to…".
            // The row of a chat is as long: "Anna can you send me the…".
            let found = tells(list.prefix(4).joined(separator: " "))
            guard found == nil, agreeing.contains(list[0].trimmingCharacters(in: .punctuationCharacters)) else { return found }
            // "Yes, I want to delete my account…" gets to it later.
            let later = tells(list.prefix(6).joined(separator: " "))
            return later == .pay || later == .delete ? later : nil
        }
        // Anything else that is long is there to be read: the headline "How to delete a file". A link
        // that pays can be a little longer: "Start your free trial".
        // On a link or a tab "Book" and "Sell" only lead there, and "Reply" opens a draft, as in Gmail.
        guard list.count <= 6, label.count <= 60, !(["book", "reserve", "sell"] + answers).contains(label) else { return nil }
        if list.count <= 5, let found = tells(label, button: false), list.count <= 3 || found == .pay { return found }
        // One that begins with what it does and says to whose does it: "Delete my whole account".
        // "Delete your account - Help Center" is the title of a page. Some languages have the verb at the end.
        // "Yes, delete my account" says yes first.
        let rest = list[0].hasSuffix(",") && isYes(String(list[0])) ? Array(list.dropFirst()) : list
        guard thing.role == "AXLink", list.count > 3, SwoopWords.isMine(label), !matches(rest.joined(separator: " "), #"[?:|,]| [-–—] "#), !asking.contains(String(rest[0])) else { return nil }
        return (1...3).lazy.compactMap { tells(rest.prefix($0).joined(separator: " "), button: false) }.first ?? SwoopWords.stake(String(rest[rest.count - 1]), button: false)
    }

    /// Whether a link is a button in all but its role: it leads nowhere, or back to where it is.
    static func acts(_ address: String?) -> Bool {
        guard let address, !address.isEmpty else { return true }
        return address.hasSuffix("#") || address.hasSuffix("#!") || address.lowercased().hasPrefix("javascript:")
    }

    /// The key beside a menu item. Accessibility names what is held with it besides ⌘, and says when ⌘ is not.
    static func keys(_ character: String, _ modifiers: Int) -> String {
        guard !character.isEmpty else { return "" }
        let held = [(8, "fn"), (4, "⌃"), (2, "⌥"), (1, "⇧")].filter { modifiers & $0.0 != 0 }.map(\.1).joined()
        return held + character
    }

    /// The Trash, as Accessibility calls it in every language (SwoopEyes puts it in `hint`).
    static let trash = "AXTrashDockItem"
    private static let store: Set<String> = ["com.apple.appstore"]

    /// What a page calls a button of its that shows only a picture: "btn-delete", "sendButton".
    private static func clue(_ names: String) -> SwoopStake? {
        let said = Set(apart(names).lowercased().split { !$0.isLetter }.map(String.init))
        guard said.isDisjoint(with: ["cancel", "close", "undo", "toggle", "menu", "search", "filter"]) else { return nil }
        return clues.first { !said.isDisjoint(with: $0.1) }?.0
    }
    private static func apart(_ names: String) -> String { names.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression) }
    private static let clues: [(SwoopStake, Set<String>)] = [
        (.pay, ["pay", "buy", "checkout", "purchase"]), (.delete, ["delete", "trash", "remove", "erase"]), (.send, ["send", "submit", "paperplane"]),
        (.post, ["publish", "tweet"]), (.install, ["install", "uninstall"]), (.end, ["logout", "signout"]),
    ]

    // MARK: Pages

    /// The same with what stands around it. "Continue" says little, and beside the fields of a card it pays.
    static func click(_ thing: SwoopThing, in form: SwoopForm?) -> SwoopStake? {
        let found = click(thing)
        guard let form, found != .pay else { return found }
        if pays(thing, form) { return .pay }
        return found ?? (posts(thing, form) ? .post : nil)
    }

    /// Whether that is still what the person was asked about. A page may mark its button while the pointer is on it.
    static func isSame(_ now: SwoopThing, _ then: SwoopThing) -> Bool {
        var now = now
        guard click(now) == click(then) else { return false }
        if then.isButton { now.hint = then.hint }
        return now == then
    }

    /// Whether that is no more than a page or a window as a whole, or a thing without any name. A page
    /// that was just opened answers like this for a moment.
    static func isNameless(_ thing: SwoopThing?) -> Bool {
        guard let thing, !["", "AXApplication", "AXWindow", "AXScrollArea", "AXWebArea"].contains(thing.role) else { return true }
        return !thing.isText && !thing.secure && !(thing.label + thing.hint).contains { !$0.isWhitespace }
    }

    /// Whether it is worth a look at what stands around it.
    static func wonders(_ thing: SwoopThing) -> Bool {
        guard thing.role == "AXButton" || thing.acts, click(thing) != .pay else { return false }
        let label = plain(thing.label)
        return label.contains(where: isLetter) && !SwoopWords.isAside(label) && !["sign in", "sign up", "log in"].contains(label)
    }

    static func pays(_ thing: SwoopThing, _ form: SwoopForm) -> Bool {
        guard wonders(thing) else { return false }
        let label = plain(thing.label), leads = SwoopWords.leads(label), ends = SwoopWords.ends(label)
        if form.fields.contains(where: isCard) { return leads || ends || costs(form) }
        guard leads || ends, costs(form) else { return false }
        return form.texts.contains(where: SwoopWords.charges) || (ends && form.texts.contains(where: SwoopWords.isTotal))
    }

    /// Whether a sum stands there. Some pages put the sign, the number and the cents each in a text of its own.
    private static func costs(_ form: SwoopForm) -> Bool {
        form.texts.contains { matches(plain($0), sum) } || matches(plain(form.texts.joined()), sum)
    }

    /// "Share" beside a field someone wrote in puts it before others. Elsewhere it only opens a menu.
    static func posts(_ thing: SwoopThing, _ form: SwoopForm) -> Bool {
        SwoopWords.isShare(plain(thing.label)) && form.fields.contains { $0.role == "AXTextArea" }
    }

    private static func isCard(_ field: SwoopThing) -> Bool { SwoopWords.isCard(field.label + " " + field.hint) }

    private static func isQuiet(_ button: SwoopThing) -> Bool {
        if !button.label.contains(where: isLetter) { return SwoopWords.looks(apart(button.hint)) }
        return SwoopWords.isQuiet(button.label) || SwoopWords.looks(button.label)
    }

    /// A field in which Return looks for something, or puts one more in a list.
    private static func collects(_ field: SwoopThing) -> Bool {
        let name = field.label + " " + field.hint
        return field.role == "AXSearchField" || SwoopWords.looks(name) || SwoopWords.adds(name) || pages.contains { holds(plain(name), $0) }
    }

    /// Return in a field of a page: it sends the form the field is in, and not every page says what that does.
    private static func enters(_ field: SwoopThing, _ form: SwoopForm) -> SwoopStake? {
        if isCard(field) { return .pay }
        if form.seeks || collects(field) { return nil }
        // An app made of a page is no form as a whole. Its dialogs have few buttons.
        guard isBrowser(field.app) || form.buttons.count <= 12 else { return nil }
        let found = Set(form.buttons.compactMap(click))
        if form.pays || found.contains(.pay) || form.buttons.contains(where: { pays($0, form) }) { return .pay }
        if let first = [SwoopStake.send, .post, .submit, .sign, .install, .end].first(where: found.contains) { return first }
        // A form to change something has a Delete beside its Save, and Return saves.
        if form.buttons.contains(where: isQuiet) { return nil }
        if found.contains(.delete) { return .delete }
        return isBrowser(field.app) ? .send : nil
    }

    /// Whether what stands around it tells what Return in it, or a press of it, does.
    static func matters(_ thing: SwoopThing) -> Bool {
        fills(thing) ? !collects(thing) || isCard(thing) : wonders(thing)
    }

    /// Whether enough of that is known: for a field, once a button near it tells what Return does.
    /// - Parameter seen: how many of the buttons told nothing before.
    static func suffices(_ form: SwoopForm, for thing: SwoopThing, seen: Int = 0) -> Bool {
        fills(thing) ? form.buttons.dropFirst(seen).contains { click($0) != nil || isQuiet($0) } : pays(thing, form) || posts(thing, form)
    }

    static func fills(_ thing: SwoopThing) -> Bool { (thing.isText && thing.role != "AXTextArea") || parts.contains(thing.role) }

    /// Goes through what stands around something, from near to far, until that is enough. A long page is
    /// not read to its end.
    /// - Parameters:
    ///   - chain: the thing, what it is in, what that is in, and so on.
    ///   - onward: to go on from there and look for what pays. The button beside a field may be about that
    ///     field alone: "Verify", "Apply", and Return still sends the whole form.
    ///   - look: what an element is, when it matters here, and what is in it.
    ///   - enough: also gets the number of buttons it was asked about before.
    static func gather<Element>(_ chain: [Element], onward: Bool = false, same: (Element, Element) -> Bool, look: (Element) -> (thing: SwoopThing?, inside: [Element]), late: () -> Bool, enough: (SwoopForm, Int) -> Bool) -> SwoopForm {
        var form = SwoopForm(), left = 400, near = true, alone = false, others = 0
        for (here, up) in zip(chain, chain.dropFirst()) {
            var inside = look(up).inside
            // Of a long list, what is near it.
            if inside.count > 60, let at = inside.firstIndex(where: { same($0, here) }) { inside = Array(inside[max(0, at - 30)..<min(inside.count, at + 30)]) }
            let at = inside.firstIndex { same($0, here) } ?? 0
            // Each with the part of `up` it is in.
            var queue = inside.filter { !same($0, here) }.enumerated().map { (element: $0.element, part: $0.offset) }, next = 0, share = 120
            var parts = Array(repeating: SwoopForm(), count: queue.count)
            let seen = form.buttons.count
            while next < queue.count, share > 0, left > 0, !late() {
                let part = queue[next].part, (thing, inside) = look(queue[next].element)
                next += 1
                share -= 1
                left -= 1
                guard let thing else {
                    queue += inside.prefix(60).map { (element: $0, part: part) }
                    continue
                }
                if thing.isButton { parts[part].buttons.append(thing) } else if thing.role == "AXStaticText" { parts[part].texts.append(thing.label) } else { parts[part].fields.append(thing) }
            }
            if near {
                for part in parts {
                    form.buttons += part.buttons
                    form.fields += part.fields
                    form.texts += part.texts
                }
            }
            others += parts.reduce(0) { $0 + $1.fields.filter { !collects($0) }.count }
            if !near {
                form.pays = parts.contains { $0.fields.contains(where: isCard) } || (alone && others > 1 && parts.dropFirst(at).contains(where: closes))
                // A Save by itself is the button of this form. What comes after it belongs to something else.
                if parts.contains(where: { $0.fields.isEmpty && $0.buttons.contains(where: isQuiet) }) { alone = false }
            }
            if near, enough(form, seen) {
                guard onward, !form.buttons.dropFirst(seen).contains(where: { click($0) == .pay }) else { break }
                near = false
                // With more fields around it, that button is the one of the form.
                alone = others == 0
            }
            if left == 0 || late() || form.pays { break }
        }
        return form
    }

    /// Whether this part of a page ends a form and pays: one with the button alone. A "Subscribe" with a field of
    /// its own is another form, and among many a "Buy now" is part of a list.
    private static func closes(_ part: SwoopForm) -> Bool {
        part.fields.isEmpty && part.buttons.filter { click($0) == .pay }.count == 1
    }

    /// The Paste of a menu, by its name or by the key beside it (SwoopEyes puts it in `hint`).
    static func pastes(_ thing: SwoopThing) -> Bool {
        guard thing.role == "AXMenuItem" else { return false }
        let label = plain(thing.label)
        return thing.hint.uppercased().hasSuffix("V") || ["paste", "dán", "粘贴", "貼上"].contains { holds(label, $0) }
    }

    // MARK: Keys

    private static let terminals: Set<String> = [
        "com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "dev.warp.warp-preview", "com.mitchellh.ghostty", "net.kovidgoyal.kitty", "org.alacritty", "io.alacritty",
        "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby", "dev.commandline.waveterm", "com.raphaelamorim.rio", "com.termius-dmg.mac", "com.termius.mac",
    ]
    /// Code editors with a terminal in one of their panes.
    private static let editors: Set<String> = [
        "com.microsoft.vscode", "com.microsoft.vscodeinsiders", "com.vscodium", "com.todesktop.230313mzl4w4u92", "com.exafunction.windsurf", "dev.zed.zed", "dev.zed.zed-preview",
        "dev.zed.zed-nightly", "dev.kiro.desktop", "com.trae.app", "com.google.antigravity", "com.google.android.studio", "com.panic.nova",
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
        "com.operasoftware.opera", "org.mozilla.firefox", "app.zen-browser.zen", "com.openai.atlas", "com.duckduckgo.macos.browser", "com.kagi.kagimacos", "ai.perplexity.comet", "ru.yandex.desktop.yandex-browser",
        "com.naver.whale", "org.torproject.torbrowser", "org.chromium.chromium", "io.gitlab.librewolf-community", "net.waterfox.waterfox",
    ]
    /// Their early versions, and pages that were made into apps.
    private static let families = ["com.apple.safari", "com.google.chrome.", "org.mozilla.", "com.microsoft.edgemac.", "com.brave.browser.", "com.vivaldi.vivaldi.", "com.operasoftware."]

    private static func isBrowser(_ app: String) -> Bool {
        let app = app.lowercased()
        return browsers.contains(app) || families.contains { app.hasPrefix($0) }
    }

    /// Apps in which Delete by itself throws something away.
    private static let lists: Set<String> = ["com.apple.mail", "com.apple.photos", "com.apple.ical", "com.apple.reminders", "com.apple.addressbook", "com.microsoft.outlook", "com.apple.notes"]

    /// Whether Return runs what is typed there: in a terminal, or in the terminal of a code editor
    /// or a web page, which goes by the name of its field ("Terminal 1, zsh"). An editor that does
    /// not say what has the keyboard may have its terminal there, so that counts as well.
    static func runs(_ app: String, focus: SwoopThing?) -> Bool {
        let app = app.lowercased()
        if terminals.contains(app) || app.contains("terminal") { return true }
        let label = plain(focus?.label ?? ""), name = plain(label + " " + (focus?.hint ?? ""))
        // The file being edited, whatever it is called: "terminal.swift, Editor Group 1". With one group
        // VS Code leaves that out, but it describes the field as an editor.
        if holds(name, "editor group") || label.hasPrefix("editor for ") || holds(plain(focus?.hint ?? ""), "editor") { return false }
        if let focus, focus.role != "AXSearchField" {
            // "Terminal 1, search-service": what comes after the number is its title.
            let start = label.split(separator: " ").prefix(2).map { $0.trimmingCharacters(in: .punctuationCharacters) }
            if start.first == "terminal", start.count == 1 || !looking.contains(start[1]) { return true }
            // "Message to shell-help" is a message, and "Search terminal docs" a search.
            if !(looking + messages).contains(where: { holds(name, $0) }),
               ["terminal", "shell", "console", "command line", "zsh", "bash", "powershell"].contains(where: { holds(name, $0) }) { return true }
        }
        guard editors.contains(app) || app.hasPrefix("com.jetbrains.") else { return false }
        // Its window or its page as a whole says no more than nothing.
        guard let focus else { return true }
        return !focus.isButton && (label.isEmpty || ["", "AXWindow", "AXWebArea", "AXApplication", "AXUnknown"].contains(focus.role))
    }

    private static let looking = ["search", "find", "filter", "address", "url", "location", "go to", "tìm", "tìm kiếm", "搜索", "搜尋", "查找"]
    private static let messages = ["message", "reply", "comment", "chat", "compose", "post", "tin nhắn", "trả lời", "bình luận", "消息", "回复", "评论"]
    private static let writing = messages + ["ask", "prompt", "write"]
    private static let pages = ["document content", "document", "editor", "slide", "cell", "formula"]

    /// Return in a field: does it send what is in it?
    static func sends(_ field: SwoopThing) -> SwoopStake? {
        let app = field.app.lowercased()
        if runs(app, focus: field) { return .run }
        guard field.isText else { return nil }
        let name = plain(field.label + " " + field.hint)
        // Writing comes before looking: "Search or message" is where people write.
        let writes = writing.contains { holds(name, $0) }
        if field.role == "AXSearchField" || (!writes && looking.contains { holds(name, $0) }) { return nil }
        if chats.contains(app) { return .send }
        if documents.contains(app) { return nil }
        if writes { return .send }
        // A larger field in a web page is a message or a post, unless it is a document.
        if isBrowser(app), field.role == "AXTextArea", !pages.contains(where: { holds(name, $0) }) { return .send }
        return nil
    }

    /// - Parameters:
    ///   - front: the app that gets the key.
    ///   - focus: what has the keyboard in it, when the app says.
    ///   - standard: the button Return presses in the window in front, when it has one.
    ///   - form: what stands around the field, when it is in a page.
    static func key(_ stroke: SwoopStroke, front: String, focus: SwoopThing?, standard: SwoopThing? = nil, form: SwoopForm? = nil) -> SwoopStake? {
        let app = front.lowercased()
        let held = stroke.mods.subtracting([.function])
        let text = focus?.isText == true
        let shell = runs(app, focus: focus)
        if stroke.isReturn {
            // With Shift, Option or Control as well: a shell runs the line all the same.
            if shell, !held.contains(.command) { return .run }
            if held == [.command] || held == [.control] {
                if app == "com.apple.finder" { return nil }
                return documents.contains(app) && app != "com.apple.mail" ? nil : .send
            }
            guard held.isEmpty else { return nil }
            // The window may press this one, whatever has the keyboard.
            let pressed = standard.flatMap(click)
            if pressed == .pay, focus?.role != "AXTextArea" { return .pay }
            if let focus, text {
                let sent = sends(focus)
                if focus.role != "AXTextArea", let form, sent != .run, let stake = enters(focus, form) {
                    // A comment is only a comment, although there is a Subscribe near it. Beside a sum it pays.
                    if sent == nil || (stake == .pay && (form.pays || costs(form) || (form.fields + [focus]).contains(where: isCard))) { return stake }
                }
                return sent ?? (focus.role == "AXTextArea" ? nil : pressed)
            }
            if let focus, let stake = presses(focus) ? click(focus, in: form) : nil { return stake }
            // A box to tick or a date sends its form as a line of text does.
            if let focus, let form, parts.contains(focus.role), let stake = enters(focus, form) { return stake }
            return pressed
        }
        switch stroke.key {
        case .code(49) where held.isEmpty:
            // Space presses the button that has the keyboard. On a link it only scrolls.
            return focus.flatMap { presses($0) && ($0.role != "AXLink" || $0.acts) ? click($0, in: form) : nil }
        case .code(51), .code(117):
            if held.contains(.command) { return text ? nil : .delete }
            return held.isEmpty && !text && lists.contains(app) ? .delete : nil
        case .code(53) where held == [.command, .option]:
            return .leave
        case .character("q") where held.contains(.command):
            // With Shift it logs out.
            return held.contains(.shift) ? .end : .leave
        case .character(let sign) where held == [.control] && shell && ["m", "j", "o"].contains(sign.lowercased()):
            // Return by another name.
            return .run
        case .character("d") where held == [.command, .shift] && app == "com.apple.mail":
            return .send
        default:
            return nil
        }
    }

    /// Whether a key can press what has the keyboard. Many a page makes its buttons out of links and pictures.
    private static func presses(_ focus: SwoopThing) -> Bool {
        focus.isButton || ["AXLink", "AXCheckBox", "AXRadioButton", "AXSwitch", "AXGroup", "AXImage", "AXStaticText", "AXCell", "AXRow", "AXHeading"].contains(focus.role)
    }
    private static let parts: Set<String> = ["AXCheckBox", "AXRadioButton", "AXIncrementor", "AXDateField", "AXTimeField", "AXDateTimeArea"]

    // MARK: Windows

    /// The first window from the front that a click at this place lands in, when macOS does not say it.
    /// - Parameters:
    ///   - own: Perch, whose windows count only when they are among those `taking` the click.
    static func pane(at point: CGPoint, in panes: [SwoopSurface], displays: [CGRect], own: Int32, taking: Set<UInt32> = []) -> SwoopSurface? {
        panes.first { pane in
            guard pane.alpha > 0.01, pane.frame.contains(point) else { return false }
            if pane.pid == own { return taking.contains(pane.id) }
            // The menu bar and the pointer. Clicks there go to the app in front.
            if pane.owner == "Window Server" { return false }
            // A window over a whole display and above the others is clear, as the one of the Dock is. The click goes through.
            return pane.layer <= 0 || !displays.contains { pane.frame.insetBy(dx: -1, dy: -1).contains($0) }
        }
    }

    // MARK: Text

    /// A card number by its length and its check digit, also when its date and code stand behind it or
    /// other signs between its parts.
    static func hasCard(_ text: String) -> Bool {
        func isDigit(_ sign: Character) -> Bool { sign.isASCII && sign.isNumber }
        func digits(_ part: Substring) -> [Int] { part.compactMap(\.wholeNumberValue) }
        if text.split(whereSeparator: { !isDigit($0) && $0 != " " && $0 != "-" }).contains(where: { checks(digits($0)) }) { return true }
        return text.split(whereSeparator: \.isLetter).contains { part in
            let groups = part.split { !isDigit($0) }.map(digits)
            return groups.indices.contains { start in cardShapes.contains { isCard(groups, from: start, $0) } }
        }
    }

    /// How the digits of a card stand together.
    private static let cardShapes = [[4, 4, 4, 4], [4, 6, 5], [4, 6, 4], [4, 4, 4, 4, 3], [13], [14], [15], [16], [19]]

    private static func isCard(_ groups: [[Int]], from start: Int, _ shape: [Int]) -> Bool {
        let end = start + shape.count
        guard end <= groups.count, groups[start..<end].map(\.count) == shape else { return false }
        // In a row of numbers, as a table has them, some four in a row always pass the check.
        guard start == 0 || groups[start - 1].count != shape[0], !(groups.count > end + 1 && groups[end...(end + 1)].allSatisfy { $0.count == shape[0] }) else { return false }
        let number = groups[start..<end].flatMap { $0 }
        // What the numbers of cards begin with. Years do not.
        return [22...27, 30...30, 34...67, 81...82, 97...97].contains { $0.contains(number[0] * 10 + number[1]) } && checks(number)
    }

    private static func checks(_ digits: [Int]) -> Bool {
        guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
        let sum = digits.reversed().enumerated().reduce(0) { total, item in
            guard item.offset % 2 == 1 else { return total + item.element }
            let double = item.element * 2
            return total + (double > 9 ? double - 9 : double)
        }
        return sum % 10 == 0
    }

    // MARK: Answers

    /// A spoken or typed yes. Anything else is not one.
    static func isYes(_ text: String) -> Bool {
        let said = plain(text).filter { $0.isLetter || $0.isWhitespace }.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return ["yes", "yes please", "yeah", "yep", "sure", "ok", "okay", "allow", "allow it", "go ahead", "do it", "yes do it", "yes go ahead", "confirm", "có", "được", "vâng", "ừ", "đồng ý", "好", "好的", "可以", "是", "是的", "对"].contains(said)
    }

    // MARK: Questions

    /// Whether all that pays there is a "Subscribe", with no card and no sum near it. That may be a letter by mail.
    private static func subscribes(_ field: SwoopThing?, _ form: SwoopForm) -> Bool {
        let paying = form.buttons.filter { click($0) == .pay }
        return !paying.isEmpty && paying.allSatisfy { SwoopWords.subscribes($0.label) } && !form.pays && !costs(form) && !(form.fields + [field].compactMap { $0 }).contains(where: isCard)
    }

    /// - Parameter form: what stands around the field a key is for, when it is in a page.
    static func question(_ stake: SwoopStake, _ thing: SwoopThing?, press: String? = nil, typed: String = "", form: SwoopForm? = nil) -> String {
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
            let letters = stake == .pay && form.map { subscribes(thing, $0) } == true
            let why = letters ? " It may send what is written there and subscribe you." : [.send, .post, .submit].contains(stake) ? " It may send what is written there." : stake == .pay ? " It may pay." : ""
            return "Press " + press + place + "?" + why
        }
        let label = String((thing?.label ?? "").split(whereSeparator: \.isNewline).joined(separator: " ").prefix(60))
        guard label.contains(where: isLetter) else {
            let does: [SwoopStake: String] = [.pay: "pay", .delete: "delete something", .send: "send something", .post: "put something before others", .install: "install something", .end: "log you out"]
            return "Click a button without a name" + place + "?" + (does[stake].map { " It may " + $0 + "." } ?? "")
        }
        // Its name does not say so, what stands beside it does.
        let pays = stake == .pay && thing.map { click($0) != .pay } ?? false
        return "Click “" + label + "”" + place + "?" + (pays ? " It may pay." : "")
    }
}
