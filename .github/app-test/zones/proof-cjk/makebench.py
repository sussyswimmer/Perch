# Temporary: makebench.py AIAnswers.swift bench.swift : the bench with the own code of Perch in it.
import sys
own = open(sys.argv[1], encoding="utf-8").read(); bench = open(sys.argv[2], encoding="utf-8").read()
code = own[own.index("/// A part of an answer: some lines"):own.index("/// The conversation as it shows under the launcher")]
view = code[code.index("private struct AIAnswerText"):]
def kind(name, old, new, more=""):
    v = view.replace("struct AIAnswerText:", "struct %s:" % name).replace("    let parts: [AIAnswerPart]\n", "    let parts: [AIAnswerPart]\n" + more, 1)
    assert old in v, old
    return v.replace(old, new, 1)
told = "    let told: Told\n"
code += kind("AIAnswerTextBare", "            .textSelection(.enabled)\n", "")
code += kind("AIAnswerTextLanguage", "        Text(styled)\n", "        Text(styled).typesettingLanguage(Locale.Language(identifier: told.language))\n", told)
code += kind("AIAnswerTextCascade", ".font(.system(size: 14))", ".font(Font(CTFontCreateCopyWithAttributes(CTFontCreateUIFontForLanguage(.system, 14, nil)!, 14, nil, CTFontDescriptorCreateWithAttributes([kCTFontCascadeListAttribute: [CTFontDescriptorCreateWithNameAndSize(told.font as CFString, 14)]] as CFDictionary))))", told)
print(bench.replace("//PERCH//", code))
