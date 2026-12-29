package lexicore

import std.collection.*
import std.unicode.*
import std.sort.*

let englishToken = utfRe(#"[A-Za-z]+(?:['’][A-Za-z]+)*"#)
private let allTokens = utfRe(#"[A-Za-z]+(?:['’][A-Za-z]+)*|[^A-Za-z]+"#)
private let stopMark = utfRe("[.!?。！？]")
private let leadingWord = utfRe(#"^[A-Za-z]+(?:['’][A-Za-z]+)*"#)
private let whitespace = utfRe("^[\\s\u{00a0}\u{1680}\u{2000}-\u{200a}\u{2028}\u{2029}\u{202f}\u{205f}\u{3000}\u{feff}]+")
func trimStart(s: String): String { whitespace.replaceAll(s, "") }

func articleBody(body: String): String {
    let s = body.removePrefix("\u{feff}").replace("\r\n", "\n").replace("\r", "\n")
        .replace("\u{2028}", "\n").replace("\u{2029}", "\n")
    if (units(s) > 60000) { throw IllegalArgumentException("每篇文章不能超过 60,000 字符") }
    for (b in s.toArray()) {
        if (b < 32 && b != 9 && b != 10) { throw IllegalArgumentException("文章含无法显示的字符，请选择文本或 Word 文档") }
    }
    let result = s.trim().removePrefix("\u{feff}").removeSuffix("\u{feff}").trim()
    if (result.isEmpty()) { throw IllegalArgumentException("请先粘贴或导入文章正文") }
    return result
}

// Return spans, not copies of the source. UTF-16 offsets preserve the exact
// original slice even at the boundary of a very long non-interactive token.
func articleSpans(body: String, paragraphs: Bool): Array<String> {
    let out = ArrayList<String>()
    let lines = if (paragraphs) { body.split("\n", removeEmpty: false) } else { [body] }
    for (line in 0..lines.size) {
        if (paragraphs && lines[line].trim().isEmpty()) { continue }
        var part: Int64 = 0
        var length: Int64 = 0
        var count: Int64 = 0
        var start: Int64 = 0
        func emit(size: Int64, spelling: String): Unit {
            out.add(line.toString())
            out.add(part.toString())
            out.add(start.toString())
            out.add(size.toString())
            out.add(spelling)
            start += size
        }
        for (m in allTokens.findAll(lines[line])) {
            let value = m.matchString()
            let n = units(value)
            if (paragraphs && count > 0 && (length + n > 1200 || count >= 160)) {
                part++; count = 0; length = 0
            }
            if (paragraphs && n > 1200) {
                for (offset in 0..n : 1200) {
                    emit(min(1200, n-offset), "")
                    part++
                }
                continue
            }
            let b = value[0]
            let word = (b >= 65 && b <= 90) || (b >= 97 && b <= 122)
            emit(n, if (word && n <= 80) { normalized(value) } else { "" })
            count++
            length += n
        }
    }
    return out.toArray()
}

func targetChoices(s: String): Array<String> {
    let result = ArrayList<String>()
    var base: Int64 = 0
    var offset: Int64 = 0
    for (m in englishToken.findAll(s)) {
        let size = units(m.matchString())
        offset += units(s[base..m.matchPosition().start])
        if (size <= 80) {
            result.add(m.matchString())
            result.add(offset.toString())
        }
        base = m.matchPosition().end
        offset += size
    }
    return result.toArray()
}

func validTarget(sentence: String, target: String, position: String): Bool {
    if (target.isEmpty() || position == "-1") { return false }
    let choices = targetChoices(sentence)
    for (i in 0..choices.size : 2) {
        if (choices[i] == target && choices[i+1] == position) { return true }
    }
    return false
}

// Return the UTF-16 spans, so the original ArkUI string can be spliced
// without re-encoding a surrogate at the edge of a clipped selection.
func maskSpans(a: Array<String>): Array<String> {
    if (!validTarget(a[0], a[1], a[2])) { return [] }
    let answer = normalized(a[1])
    let choices = targetChoices(a[0])
    let result = ArrayList<String>()
    for (i in 0..choices.size : 2) {
        if (normalized(choices[i]) == answer) { result.add(choices[i+1]) }
    }
    return result.toArray()
}

func selectSentence(line: String, at: Int64): Array<String> {
    let position = max(0, min(at, units(line)))
    let left = clip(line, position)
    var start: Int64 = 0
    var end = line.size
    for (m in stopMark.findAll(line)) {
        if (m.matchPosition().start < left.size) { start = m.matchPosition().end }
        else { end = m.matchPosition().end; break }
    }
    let first = units(line[0..start])
    let last = units(line[0..end])
    let longLine = last-first > 2000
    let from = if (longLine) { max(first, position-800) } else { first }
    let to = if (longLine) { min(last, from+1998) } else { last }
    let prefix = if (from > first) { "…" } else { "" }
    let suffix = if (to < last) { "…" } else { "" }
    let raw = line[clip(line, from).size..clip(line, to).size]
    let offset = units(prefix) + position - from - (units(raw) - units(trimStart(raw)))
    var token = ""
    if (let Some(m) <- leadingWord.find(line[left.size..])) {
        if (offset >= 0 && position+units(m.matchString()) <= to) { token = m.matchString() }
    }
    return [from.toString(), to.toString(), prefix, suffix, token, if (token.isEmpty()) { "-1" } else { offset.toString() }]
}

// Local civil days are supplied by the device. A DST transition is one day
// even if there are only 23 hours between consecutive midnights.
func sentenceQueue(a: Array<String>): Array<String> {
    let now = num(a[0])
    let today = num(a[1])
    let end = 4 + 5*num(a[3])
    let latest = HashMap<String, Int64>()
    let practiced = HashSet<String>()
    for (i in 4..end : 5) {
        if (num(a[i+1]) > now) { continue }
        let id = a[i]
        if (num(a[i+2]) == today) { practiced.add(id) }
        if (!latest.contains(id) || num(a[latest[id]+1]) < num(a[i+1])) { latest[id] = i }
    }
    let limit = min(5 - practiced.size, num(a[2]))
    if (limit <= 0) { return [] }
    let due = HashMap<Int64, Int64>()
    let result = ArrayList<Int64>()
    for (i in end..a.size : 7) {
        let created = num(a[i+2])
        if (created >= today || a[i+3] != "1") { continue }
        var day = created + 1
        if (let Some(j) <- latest.get(a[i])) {
            day = num(a[j+2]) + (if (a[j+3] != "1") { 1 } else if (a[j+4] == "1") { 3 } else { 7 })
        }
        if (day <= today && validTarget(a[i+4], a[i+5], a[i+6])) {
            due[i] = day
            result.add(i)
        }
    }
    let rows = result.toArray()
    sort(rows, by: { x, y =>
        if (due[x] != due[y]) { due[x].compare(due[y]) }
        else if (a[x+1] != a[y+1]) { num(a[x+1]).compare(num(a[y+1])) }
        else { x.compare(y) }
    })
    return rows[0..min(rows.size,limit)].map({ i => ((i-end)/7).toString() })
}

// The repository may return 300,000 attempts. Reduce each batch to the most
// recent non-future record per sentence before applying the global quota.
func recentRecalls(a: Array<String>): Array<String> {
    let now = num(a[0])
    let latest = HashMap<String,Int64>()
    for (i in 1..a.size : 2) {
        let time = num(a[i+1])
        if (time > now) { continue }
        if (!latest.contains(a[i]) || num(a[latest[a[i]]+1]) < time) { latest[a[i]] = i }
    }
    let result = ArrayList<String>()
    for ((_, index) in latest) { result.add(((index-1)/2).toString()) }
    return result.toArray()
}
