package lexicore

import std.collection.*
import std.unicode.*
import std.regex.*

private let frontMatter = utfRe(#"\n(?:---|\.\.\.)\n"#)
let imageUrl = utfRe(#"!\[([^\]]*)\]\([^)]+\)"#)
let markdownUrl = utfRe(#"\[([^\]]+)\]\([^)]+\)"#)
private let webUrl = utfRe(#"(?i)\b(?:https?|lexiglow|lexinote|lumikit)://[^\s)]+"#)
let sharedWord = utfRe(#"[A-Za-z]+(?:['’-][A-Za-z]+)*"#)

func cleanShared(text: String): String {
    var s = text.removePrefix("\u{feff}").replace("\r\n", "\n").replace("\r", "\n")
    if (s.startsWith("---\n")) {
        if (let Some(m) <- frontMatter.find(s[3..])) { s = s[3+m.matchPosition().end..] }
    }
    let label = { m: MatchData => m.matchString(1) }
    return webUrl.replaceAll(replaceMatches(markdownUrl, replaceMatches(imageUrl, s, label), label), " ")
}

func sharedWords(text: String): Array<String> {
    let result = ArrayList<String>()
    for (m in sharedWord.findAll(clip(cleanShared(text), 4096))) {
        let word = normalized(m.matchString())
        if (["lexiglow", "lexinote", "lumikit"].contains(word)) { continue }
        if (word.size <= 64 && !result.contains(word)) { result.add(word) }
        if (result.size == 20) { break }
    }
    return result.toArray()
}

private let senseEnd = utfRe(#"[；;\n]"#)
private let abbreviations = utfRe(#"^(?:[a-zA-Z]+\.\s*)+"#)
private let comma = utfRe("[，,]")
private let hasLetter = utfRe("[a-zA-Z]")

func audioMeaning(text: String): String {
    let first = senseEnd.split(text)[0].trim()
    return clip(comma.split(abbreviations.replaceAll(first, ""))[0].trim(), 120)
}

func audioExample(text: String): String {
    let value = text.trim()
    if (units(value) <= 500 && hasLetter.find(value).isSome() && han.find(value).isNone()) { return value }
    return ""
}

func audioScript(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    let stride: Int64 = 3
    for (i in 0..a.size : stride) {
        if (units(a[i].trim()) > 120 || !hasLetter.find(a[i]).isSome()) { continue }
        let meaning = audioMeaning(a[i+1])
        if (meaning.isEmpty()) { continue }
        result.add((i/stride).toString())
        result.add(meaning)
        result.add(audioExample(a[i+2]))
    }
    return result.toArray()
}
