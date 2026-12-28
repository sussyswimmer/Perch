# Temporary: answers of one language each, as long as fits under a given border, cut into the pieces they arrive in.
import re
WIDE = 52
SAID = {
 "zh": "如果你想把照片搬到另一台电脑，先看看硬盘还剩多少空间，再决定用数据线还是用网络。数据线通常更快，也不会因为信号不好而中断。复制之前请关闭正在使用这些文件的程序，否则有些内容可能不完整。完成以后打开几张图片检查一下，确认没有问题再删除原来的文件。平时最好保留两份备份，一份放在家里，一份放在别的地方。遇到错误提示时不要着急，把提示的文字记下来，然后重新启动一次。大多数情况下，这样就能解决问题。",
 "ja": "写真を別のパソコンに移すときは、まずディスクの空き容量を確認してから、ケーブルを使うかネットワークを使うかを決めましょう。ケーブルのほうが速く、電波が弱くて途中で止まることもありません。コピーを始める前に、そのファイルを開いているアプリを終了してください。終わったら何枚か開いて、問題がないことを確かめてから元のファイルを削除します。普段から二つのバックアップを残し、一つは家に、もう一つは別の場所に置くと安心です。",
 "ko": "사진을 다른 컴퓨터로 옮기려면 먼저 디스크에 남은 공간을 확인한 다음 케이블을 쓸지 네트워크를 쓸지 정하세요. 보통 케이블이 더 빠르고 신호가 약해서 중간에 끊기는 일도 없습니다. 복사하기 전에 그 파일을 사용하는 프로그램을 모두 닫아 주세요. 끝난 뒤에는 사진 몇 장을 열어 보고 문제가 없는지 확인한 다음 원래 파일을 지우면 됩니다. 평소에 백업을 두 개 만들어 하나는 집에, 다른 하나는 다른 곳에 두는 것이 좋습니다.",
 "vi": "Nếu bạn muốn chuyển ảnh sang một máy tính khác, trước hết hãy xem ổ đĩa còn trống bao nhiêu rồi mới quyết định dùng cáp hay dùng mạng. Dùng cáp thường nhanh hơn và không bị ngắt giữa chừng vì sóng yếu. Trước khi sao chép, hãy đóng những ứng dụng đang mở các tệp này. Sau khi xong, mở thử vài tấm ảnh để kiểm tra, chắc chắn mọi thứ đều ổn rồi hãy xóa tệp gốc. Bình thường nên giữ hai bản sao lưu, một bản ở nhà và một bản ở nơi khác. ",
 "en": "If you want to move your photos to another computer, first look at how much room is left on the disk and then decide between a cable and the network. A cable is usually faster and does not stop halfway because the signal is weak. Before you copy anything, close the apps that have these files open. When it is done, open a few pictures to check them, and only then delete the old files. Keep two backups, one at home and one in another place. ",
 "hi": "अगर आप अपनी तस्वीरें किसी दूसरे कंप्यूटर पर ले जाना चाहते हैं, तो पहले देखें कि डिस्क पर कितनी जगह बची है और फिर तय करें कि केबल लेनी है या नेटवर्क। केबल आम तौर पर तेज़ होती है और बीच में नहीं रुकती। नकल करने से पहले उन ऐप को बंद करें जिनमें ये फ़ाइलें खुली हैं। ",
 "ar": "إذا أردت نقل صورك إلى حاسوب آخر فانظر أولا كم بقي من المساحة على القرص ثم قرر هل تستخدم السلك أم الشبكة. السلك أسرع في العادة ولا يتوقف في منتصف الطريق لأن الإشارة ضعيفة. قبل أن تنسخ أي شيء أغلق التطبيقات التي فتحت هذه الملفات. ",
 "th": "ถ้าคุณอยากย้ายรูปภาพไปยังคอมพิวเตอร์อีกเครื่อง ให้ดูก่อนว่าดิสก์เหลือที่ว่างเท่าไร แล้วค่อยเลือกว่าจะใช้สายหรือเครือข่าย ปกติสายจะเร็วกว่าและไม่หยุดกลางทางเพราะสัญญาณอ่อน ก่อนคัดลอกให้ปิดแอปที่เปิดไฟล์เหล่านี้อยู่ ",
 "ru": "Если вы хотите перенести фотографии на другой компьютер, сначала посмотрите, сколько места осталось на диске, а потом решите, брать ли кабель или сеть. Кабель обычно быстрее и не останавливается на полпути из-за слабого сигнала. Перед копированием закройте программы, в которых открыты эти файлы. ",
 "emoji": "📷 Move the photos first 🙂 then check them ✅ and keep two copies 💾 one at home 🏠 and one in another place 🌍 before you delete the old files 🗑️. ",
 "hy": "Եթե ցանկանում եք լուսանկարները տեղափոխել մեկ այլ համակարգիչ, նախ տեսեք, թե որքան տեղ է մնացել սկավառակի վրա, ապա որոշեք՝ մալուխ, թե ցանց։ Մալուխը սովորաբար ավելի արագ է և կեսից չի կանգնում թույլ ազդանշանի պատճառով։ Պատճենելուց առաջ փակեք այն ծրագրերը, որոնցում բաց են այս ֆայլերը։ ",
 "he": "אם תרצו להעביר את התמונות למחשב אחר, בדקו קודם כמה מקום נשאר בדיסק ואז החליטו אם להשתמש בכבל או ברשת. הכבל בדרך כלל מהיר יותר ואינו נעצר באמצע בגלל אות חלש. לפני שמעתיקים משהו, סגרו את היישומים שבהם הקבצים האלה פתוחים. ",
}
END = {"zh": "701", "ja": "702", "ko": "703", "vi": "704", "en": "705", "hi": "741", "ar": "742", "th": "743", "ru": "744", "emoji": "745", "hy": "746", "he": "747", "code": "748"}
def common(word):
    """The usual characters of a script in the order of its own list, so that a text shows many different ones."""
    rows, code = {"zh": (range(0xB0, 0xD7), "gb2312"), "ja": (range(0xB0, 0xCF), "euc_jp"), "ko": (range(0xB0, 0xC8), "euc_kr")}[word]
    return "".join(bytes((r, c)).decode(code, "ignore") for r in rows for c in range(0xA1, 0xFF))
def text(word, lines):
    """A numbered list with bold words, as an answer has it. In code every line has a comment in Chinese."""
    if word == "code":
        zh = SAID["zh"] * 40
        return "```swift\n" + "\n".join("let value%d = %d // %s" % (i, i, zh[i * 14:i * 14 + 14]) for i in range(1, lines - 2)) + "\n```\nTHEEND748"
    said, at, rare, out = SAID[word] * 60, 0, "", []
    if word in ("zh", "ja", "ko"): rare = common(word)
    for i in range(1, lines):
        head = "%d. " % i; room = WIDE - len(head) - 4
        if rare and i % 8 == 0: body = rare[i * 9 % 3000:][:room]
        else: body = said[at:at + room]; at += room
        out.append(head + body[:6] + "**" + body[6:12] + "**" + body[12:])
    return "\n".join(out) + "\nTHEEND" + END[word]
def counted(answer):
    """As Perch counts it: the lines, and the changes between the font of the system and another one."""
    lines = changes = 0; other = False
    for c in answer:
        lines += c == "\n"; borrowed = 0x530 <= ord(c) < 0x1E00 or ord(c) >= 0x2600; changes += borrowed != other; other = borrowed
    return lines, changes, lines * changes
def under(word, border):
    """The longest one whose lines times changes are not over the border, and never more than 130 lines."""
    return text(word, max((n for n in range(6, 131) if counted(text(word, n))[2] <= border), default=6))
def cut(text, n): return [text[i:i + n] for i in range(0, len(text), n)]
def answer(said):
    """The pieces and the seconds between two of them. ko30: Korean, just under 30,000. ko999: 130 lines. A letter after it: once more."""
    m = re.fullmatch(r"([a-z]+?)(\d+)[a-z]?", said)
    if m and m[1] == "short": return ["Two ", "and ", "two ", "are ", "four."], .1
    if m and m[1] in END: return cut(under(m[1], int(m[2]) * 1000), 3), .004
    return ["Fine."], 0
if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1: t = "".join(answer(sys.argv[1])[0]); print("%d lines, %d changes, together %d" % counted(t)); sys.exit()
    for w in END:
        for g in (30, 22, 16): t = "".join(answer("%s%d" % (w, g))[0]); print("%s under %d000: %d characters, %d lines, %d changes, together %d" % ((w, g, len(t)) + counted(t)))
