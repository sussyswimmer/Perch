# Temporary: answers of one language each, all with the same number of lines and of characters, cut into the pieces they arrive in.
import re
LINES, WIDE = 130, 52
SAID = {
 "zh": "如果你想把照片搬到另一台电脑，先看看硬盘还剩多少空间，再决定用数据线还是用网络。数据线通常更快，也不会因为信号不好而中断。复制之前请关闭正在使用这些文件的程序，否则有些内容可能不完整。完成以后打开几张图片检查一下，确认没有问题再删除原来的文件。平时最好保留两份备份，一份放在家里，一份放在别的地方。遇到错误提示时不要着急，把提示的文字记下来，然后重新启动一次。大多数情况下，这样就能解决问题。",
 "ja": "写真を別のパソコンに移すときは、まずディスクの空き容量を確認してから、ケーブルを使うかネットワークを使うかを決めましょう。ケーブルのほうが速く、電波が弱くて途中で止まることもありません。コピーを始める前に、そのファイルを開いているアプリを終了してください。終わったら何枚か開いて、問題がないことを確かめてから元のファイルを削除します。普段から二つのバックアップを残し、一つは家に、もう一つは別の場所に置くと安心です。",
 "ko": "사진을 다른 컴퓨터로 옮기려면 먼저 디스크에 남은 공간을 확인한 다음 케이블을 쓸지 네트워크를 쓸지 정하세요. 보통 케이블이 더 빠르고 신호가 약해서 중간에 끊기는 일도 없습니다. 복사하기 전에 그 파일을 사용하는 프로그램을 모두 닫아 주세요. 끝난 뒤에는 사진 몇 장을 열어 보고 문제가 없는지 확인한 다음 원래 파일을 지우면 됩니다. 평소에 백업을 두 개 만들어 하나는 집에, 다른 하나는 다른 곳에 두는 것이 좋습니다.",
 "vi": "Nếu bạn muốn chuyển ảnh sang một máy tính khác, trước hết hãy xem ổ đĩa còn trống bao nhiêu rồi mới quyết định dùng cáp hay dùng mạng. Dùng cáp thường nhanh hơn và không bị ngắt giữa chừng vì sóng yếu. Trước khi sao chép, hãy đóng những ứng dụng đang mở các tệp này. Sau khi xong, mở thử vài tấm ảnh để kiểm tra, chắc chắn mọi thứ đều ổn rồi hãy xóa tệp gốc. Bình thường nên giữ hai bản sao lưu, một bản ở nhà và một bản ở nơi khác. ",
 "en": "If you want to move your photos to another computer, first look at how much room is left on the disk and then decide between a cable and the network. A cable is usually faster and does not stop halfway because the signal is weak. Before you copy anything, close the apps that have these files open. When it is done, open a few pictures to check them, and only then delete the old files. Keep two backups, one at home and one in another place. ",
}
def common(word):
    """The usual characters of a script in the order of its own list, so that a text shows many different ones."""
    rows, code = {"zh": (range(0xB0, 0xD7), "gb2312"), "ja": (range(0xB0, 0xCF), "euc_jp"), "ko": (range(0xB0, 0xC8), "euc_kr")}[word]
    return "".join(bytes((r, c)).decode(code, "ignore") for r in rows for c in range(0xA1, 0xFF))
def text(word, lines=LINES, end=None, plain=False):
    """plain: no bold, and every fifth line is so long that it takes two rows."""
    said, at, rare, out = SAID[word] * (lines // 3), 0, "", []
    if word in ("zh", "ja", "ko"): rare = common(word)
    for i in range(1, lines):
        head = "%d. " % i; room = (170 if plain and i % 5 == 0 else WIDE) - len(head) - 4
        if rare and i % 8 == 0: body = rare[i * 9 % 3000:][:room]
        else: body = said[at:at + room]; at += room
        out.append(head + (body.strip() if plain else body[:6] + "**" + body[6:12] + "**" + body[12:]))
    return "\n".join(out) + "\nTHEEND" + (end or {"zh": "701", "ja": "702", "ko": "703", "vi": "704", "en": "705", "hi": "741", "ar": "742", "th": "743", "ru": "744", "emoji": "745"}[word])
# The answer of the run before: three languages in every line, and code.
ASIAN = "".join("第%d行：这是**一段**中文，后面是日本語の文章です。「はい、そうです」と言いました。한국어도 있습니다。\n" % i + ("\n```swift\nlet 名字%d = \"小明\" // 名字\nlet 値 = 10\n```\n\n" % i if i % 9 == 0 else "") for i in range(1, 91)) + "就这些。THEEND777"
# Paragraphs instead of lines, with an empty line between two: 24 lines of them are far more than 24 rows.
def paragraphs(word, wide, end, many=30):
    said = SAID[word] * 200
    return "\n\n".join("%d. " % (i + 1) + said[i * wide:(i + 1) * wide].strip() for i in range(many)) + "\nTHEEND" + end
# What a person does with a finished answer: code, links, signs made of several characters, and a seam between two parts near its end.
def used():
    zh, out = SAID["zh"] * 40, []
    for i in range(1, 68):
        if i == 21: out.append("```swift")
        elif i == 32: out.append("```")
        elif 21 < i < 32: out.append("let 名字%d = \"小明 👩‍👩‍👧\" // 第%d行" % (i, i))
        else: out.append("%d. " % i + zh[i * 34:i * 34 + 12] + "**" + zh[i * 34 + 12:i * 34 + 18] + "**" + zh[i * 34 + 18:i * 34 + 34] + ["👨‍👩‍👧‍👦", "Tiếng Việt", "か\u3099き", "한국어 🇰🇷", "e\u0301"][i % 5])
    return "\n".join(out + ["[OPENFILE](file:///System/Applications/Calculator.app)", "[OPENPAGE](http://localhost:8099/hit?p=link)", "THEEND730"])
OTHER = {
 "hi": "अगर आप अपनी तस्वीरें किसी दूसरे कंप्यूटर पर ले जाना चाहते हैं, तो पहले देखें कि डिस्क पर कितनी जगह बची है और फिर तय करें कि केबल लेनी है या नेटवर्क। केबल आम तौर पर तेज़ होती है और बीच में नहीं रुकती। नकल करने से पहले उन ऐप को बंद करें जिनमें ये फ़ाइलें खुली हैं। ",
 "ar": "إذا أردت نقل صورك إلى حاسوب آخر فانظر أولا كم بقي من المساحة على القرص ثم قرر هل تستخدم السلك أم الشبكة. السلك أسرع في العادة ولا يتوقف في منتصف الطريق لأن الإشارة ضعيفة. قبل أن تنسخ أي شيء أغلق التطبيقات التي فتحت هذه الملفات. ",
 "th": "ถ้าคุณอยากย้ายรูปภาพไปยังคอมพิวเตอร์อีกเครื่อง ให้ดูก่อนว่าดิสก์เหลือที่ว่างเท่าไร แล้วค่อยเลือกว่าจะใช้สายหรือเครือข่าย ปกติสายจะเร็วกว่าและไม่หยุดกลางทางเพราะสัญญาณอ่อน ก่อนคัดลอกให้ปิดแอปที่เปิดไฟล์เหล่านี้อยู่ ",
 "ru": "Если вы хотите перенести фотографии на другой компьютер, сначала посмотрите, сколько места осталось на диске, а потом решите, брать ли кабель или сеть. Кабель обычно быстрее и не останавливается на полпути из-за слабого сигнала. Перед копированием закройте программы, в которых открыты эти файлы. ",
 "emoji": "📷 Move the photos first 🙂 then check them ✅ and keep two copies 💾 one at home 🏠 and one in another place 🌍 before you delete the old files 🗑️. ",
}
SAID.update(OTHER)
ARONE = 24 # so many lines of Arabic are still one text when they are over, and more than one part while they come in
def long(answer):
    """The rule of Perch: whether an answer stays in parts when it is over."""
    lines = changes = 0; other = False
    for c in answer:
        lines += c == "\n"; borrowed = 0x590 <= ord(c) < 0x1E00 or ord(c) >= 0x2600; changes += borrowed != other; other = borrowed
    return lines > 1000 or lines * changes > 15_000
def cut(text, n): return [text[i:i + n] for i in range(0, len(text), n)]
def answer(word):
    """The pieces and the seconds between two of them. A word may carry a number: zh2 is the text of zh."""
    word = re.sub(r"\d+$", "", word)
    if word == "short": return ["Two ", "and ", "two ", "are ", "four."], .1
    if word == "asian": return cut(ASIAN, 2), .004
    if word in SAID: return cut(text(word), 2), .004
    if word == "zhpara": return cut(paragraphs("zh", 250, "721"), 3), .004
    if word == "kopara": return cut(paragraphs("ko", 250, "723"), 3), .004
    if word == "enpara": return cut(paragraphs("en", 600, "725"), 7), .004
    if word in ("zhless", "jaless", "koless"): return cut(text(word[:2], {"zh": 49, "ja": 48, "ko": 55}[word[:2]], {"zh": "751", "ja": "752", "ko": "753"}[word[:2]]), 2), .004
    if word == "use": return cut(used(), 3), .01
    if word == "arone": return cut(text("ar", ARONE, "746", True), 2), .004
    if word == "arparts": return cut(text("ar", 130, "747", True), 2), .004
    if word == "longzh": return cut(text("zh", 910, "711"), 9), .004
    if word == "longen": return cut(text("en", 910, "712"), 9), .004
    return ["Fine."], 0
if __name__ == "__main__":
    import sys
    for w in list(SAID) + ["asian", "longzh", "longen", "zhpara", "kopara", "enpara", "use", "zhless", "jaless", "koless", "arone", "arparts"]:
        t = "".join(answer(w)[0]); open(sys.argv[1] + "/text-%s.txt" % w, "w", encoding="utf-8").write(t)
        print("%s: %d lines, %d characters, %d different, %d bytes, %d pieces, in the end %s" % (w, t.count("\n") + 1, len(t), len(set(t)), len(t.encode()), len(answer(w)[0]), "in parts" if long(t) else "one text"))
