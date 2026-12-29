package lexicore

import std.collection.*
import std.unicode.*

// A running interval is only committed on pause. Reading the clock leaves
// the start instant unchanged, including after repeated resume events.
func clockState(action: Int64, elapsed: Int64, start: Int64, now: Int64, seconds: Int64): Array<Int64> {
    let running = start >= 0
    let duration = elapsed + (if (running) { max(0, now-start) } else { 0 })
    let remaining = max(0, seconds - duration/1000)
    if (action == 1 && !running) { return [elapsed, now, duration, remaining] }
    if (action == 2) { return [duration, -1, duration, remaining] }
    return [elapsed, start, duration, remaining]
}

func answerEffects(reviews: Int64, strength: Int64, result: Int64, response: Int64): Array<Int64> {
    let fresh = reviews == 0
    return [if (fresh) { 1 } else { 0 }, if (fresh) { 0 } else { 1 },
        if (!fresh && result == 2) { 1 } else { 0 }, min(300000,max(0,response)),
        if (strength >= 75) { 1 } else { 0 }]
}

func validateDefinition(word: String, meaning: String, example: String, translation: String): Unit {
    if (word.trim().isEmpty() || units(word) > 120 || meaning.trim().isEmpty() ||
        units(meaning) > 4000 || units(example) > 8000 || units(translation) > 8000) {
        throw IllegalArgumentException("请检查单词和释义，例句等字段需要是文本")
    }
}

func validateWords(a: Array<String>): Array<String> {
    for (i in 0..a.size : 4) { validateDefinition(a[i],a[i+1],a[i+2],a[i+3]) }
    []
}

func bookName(s: String): String {
    let name = s.trim()
    if (name.isEmpty() || units(s) > 80) { throw IllegalArgumentException("词书名称需要为 1～80 个字") }
    return name
}

func targetedIds(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (id in a) {
        if (!result.contains(id)) { result.add(id) }
        if (result.size == 10) { break }
    }
    return result.toArray()
}

// Keep entries from the current book in sync only after the saved cursor.
func editableSlots(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (i in 4..a.size : 2) {
        let slot = (i-4)/2
        if (slot >= num(a[0]) && a[i] == a[1] && (a[i+1] == a[2] || (a[i+1].isEmpty() && a[3] == a[2]))) {
            result.add(slot.toString())
        }
    }
    return result.toArray()
}

// The local dictionary fills missing meanings only. An explicitly supplied
// example, translation or pronunciation always takes priority.
func fillDefinitions(a: Array<String>, context!: BookContext = BookContext()): Array<String> {
    let result = ArrayList<String>()
    for (i in 0..a.size : 9) {
        if (i%576 == 0) { context.check() }
        let meaning = pageTrim(a[i+1])
        result.add(pageTrim(a[i]))
        result.add(if (meaning.isEmpty()) { a[i+5] } else { meaning })
        for (j in 2..5) {
            result.add(if (meaning.isEmpty() && a[i+j].isEmpty()) { a[i+j+4] } else { a[i+j] })
        }
    }
    return result.toArray()
}

func searchMatches(a: Array<String>): Array<String> {
    let surface = normalized(a[0].trim())
    let excluded = HashSet<String>(a[2].split(","))
    let result = ArrayList<String>()
    for (i in 3..a.size : 2) {
        if (!excluded.contains(a[i]) && (a[1] == "1" || lower(a[i+1].trim()) != surface)) {
            result.add(((i-3)/2).toString())
        }
    }
    return result.toArray()
}

private let wordUri = utfRe(#"^lexiglow://word\?id=([1-9][0-9]{0,9})\z"#)
private let spellingUri = utfRe(#"^lexiglow://word\?spelling=([A-Za-z0-9%'’-]{1,128})\z"#)
private let articleUri = utfRe(#"^lexiglow://article\?id=(-?[1-9][0-9]{0,9})\z"#)
private let linkWord = utfRe(#"^[a-z][a-z'-]{0,63}\z"#)

func launchTarget(uri: String): Array<String> {
    match (uri) {
        case "lexiglow://study/plan" => return ["todayPlan", "0", "0", ""]
        case "lexiglow://study/mistakes" => return ["mistakes", "0", "0", ""]
        case "lexiglow://study/sentences" => return ["sentences", "0", "0", ""]
        case _ => ()
    }
    if (let Some(m) <- wordUri.find(uri, group: true)) { return ["word", m.matchString(1), "0", ""] }
    if (let Some(m) <- articleUri.find(uri, group: true)) { return ["article", "0", m.matchString(1), ""] }
    if (let Some(m) <- spellingUri.find(uri, group: true)) { return ["decode", "0", "0", m.matchString(1)] }
    return ["", "0", "0", ""]
}

func decodedTarget(s: String): Array<String> {
    let word = normalized(s.trim())
    if (linkWord.find(word).isSome()) { return ["lookupWord", "0", "0", word] }
    return ["", "0", "0", ""]
}
