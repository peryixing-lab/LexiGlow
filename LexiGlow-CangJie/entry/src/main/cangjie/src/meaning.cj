package lexicore

import std.collection.*
import std.regex.*
import std.random.*
import std.unicode.*

private let shortNote = utfRe(#"([㐀-鿿])\(([㐀-鿿]{1,2})\)"#)
private let fullNote = utfRe(#"([㐀-鿿])（([㐀-鿿]{1,2})）"#)
private let notes = utfRe(#"\([^()]*\)|（[^（）]*）|\[[^\[\]]*\]|【[^【】]*】|<[^<>]*>"#)
private let englishPart = utfRe(#"(?i)\b(n|v|vt|vi|a|adj|adv|prep|pron|conj|interj|int|aux|num|det|art|abbr)\s*\."#)
private let chinesePart = utfRe(#"(名词|动词|形容词|副词|介词|代词|连词|数词|感叹词)\s*[:：]"#)
private let delimiters = utfRe(#"[,，;；、\n\r/|]+"#)
private let numberPrefix = utfRe(#"^(?:[0-9]+[.．)）:：]|[①-⑳]|[一二三四五六七八九十]+[、.．])\s*"#)
private let punctuation = utfRe(#"^[：:。.!！?？“”‘’"'\-]+|[：:。.!！?？“”‘’"'\-]+$"#)
private let keyPunctuation = utfRe(#"[⋯…\s.．。!！?？:：“”‘’"'\-()（）\[\]【】]"#)
let han = utfRe("[㐀-鿿]")
let spaces = utfRe(#"\s+"#)

private func stripNotes(s: String): String {
    let combine = { m: MatchData => m.matchString(1) + m.matchString(2) }
    return notes.replaceAll(replaceMatches(fullNote, replaceMatches(shortNote, s, combine), combine), "")
}

func meaningAnswers(s: String): Array<String> {
    let alternate = s.replace("(使)", "使").replace("（使）", "使")
    let sources = if (alternate == s) { [stripNotes(s)] } else { [stripNotes(s), stripNotes(alternate)] }
    let parts = ArrayList<String>()
    let seen = HashSet<String>()
    for (source in sources) {
        let separated = chinesePart.replaceAll(englishPart.replaceAll(source, ";"), ";")
        for (raw in delimiters.split(separated)) {
            let part = punctuation.replaceAll(spaces.replaceAll(numberPrefix.replaceAll(raw.trim(), ""), ""), "")
            if (han.find(part).isSome() && seen.add(part)) { parts.add(part) }
        }
    }
    return parts.toArray()
}

private func key(s: String): String { keyPunctuation.replaceAll(s, "") }

func matchesMeaning(answer: String, meaning: String): Bool {
    if (answer.trim().isEmpty()) { return false }
    let expected = HashSet<String>()
    for (s in meaningAnswers(meaning)) { expected.add(key(s)) }
    // Only adjectives allow omitting 的. A noun such as 目的 must stay intact.
    let source = replaceMatches(chinesePart, stripNotes(meaning), { m =>
        if (m.matchString(1) == "形容词") { "adj." } else { "n." }
    })
    var start: Int64 = -1
    func addAliases(end: Int64): Unit {
        if (start < 0) { return }
        for (s in meaningAnswers(source[start..end])) {
            let k = key(s)
            if (k.endsWith("的") && k.size > "的".size) { expected.add(k[0..k.size-3]) }
        }
    }
    for (m in englishPart.findAll(source, group: true)) {
        addAliases(m.matchPosition().start)
        let kind = m.matchString(1).toAsciiLower()
        start = if (kind == "adj" || kind == "a") { m.matchPosition().end } else { -1 }
    }
    addAliases(source.size)
    for (s in meaningAnswers(answer)) {
        let k = key(s)
        if (!k.isEmpty() && expected.contains(k)) { return true }
    }
    return false
}

func shuffled<T>(a: Array<T>): Array<T> {
    let rng = Random()
    var i = a.size
    while (i > 1) {
        let j = rng.nextInt64(i)
        i--
        let item = a[i]
        a[i] = a[j]
        a[j] = item
    }
    return a
}

func challengeWords(a: Array<String>): Array<String> {
    let seen = HashSet<String>()
    let ids = ArrayList<String>()
    for (i in 0..a.size : 3) {
        let id = a[i]
        if (id == "" || seen.contains(id) || a[i+1].trim().isEmpty() || meaningAnswers(a[i+2]).isEmpty()) { continue }
        seen.add(id)
        ids.add((i / 3).toString())
    }
    return shuffled(ids.toArray())
}

// [action, total, cursor, score, answered, correct, answer, meaning]
func challengeStep(a: Array<String>): Array<String> {
    let index = num(a[2])
    let score = num(a[3])
    let answered = a[4] == "1"
    let done = index >= num(a[1])
    if (a[0] == "next") {
        if (done) { return a[2..6] }
        if (!answered) { throw IllegalArgumentException("请先提交答案") }
        return [(index+1).toString(), a[3], "0", "0"]
    }
    if (answered) { return a[2..6] }
    if (a[6].trim().isEmpty()) { throw IllegalArgumentException("请输入一个中文意思") }
    if (done) { throw IllegalArgumentException("本轮挑战已结束") }
    let right = matchesMeaning(a[6], a[7])
    return [a[2], (score + (if (right) { 1 } else { 0 })).toString(), "1", flag(right)]
}

func spelling(a: Array<String>): Array<String> {
    let word = a[0]
    let letters = word.toRuneArray()
    let middle = if (letters.size < 3) { Array<Rune>() } else { letters[1..letters.size-1] }
    let mode = a[1]
    if (mode == "letters") {
        return shuffled(middle).map({ c => c.toString() })
    }
    if (mode == "hint") {
        let first = if (letters.isEmpty()) { "" } else { letters[0].toString() }
        let last = if (letters.isEmpty()) { "" } else { letters[letters.size-1].toString() }
        return [first + " " + String.join(Array<String>(middle.size, repeat: "_"), delimiter: " ") + " " + last]
    }
    let answer = lower(a[2].trim())
    return [flag(answer == lower(word) || (mode == "middle" && answer == lower(String(middle))))]
}
