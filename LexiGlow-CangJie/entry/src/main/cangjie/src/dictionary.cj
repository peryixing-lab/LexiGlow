package lexicore

import std.collection.*
import std.unicode.*

private let validLookup = utfRe(#"^[a-z]+(?:[-' ][a-z]+)*$"#)
private let independentHead = utfRe(#"(?i)(^|\n)(?:n|v|vi|vt|a|adj|ad|adv|prep|pron|conj|aux|interj)\."#)
private let inflectionLabel = utfRe("过去式|过去分词|现在分词|复数|比较级|最高级|第三人称")
private let inflectionKinds = ["p", "d", "i", "3", "r", "t", "s"]

private class Lexeme {
    let roots = ArrayList<String>()
    let aliases = ArrayList<String>()
    var independent = false
    func alias(head: String): Unit {
        if (!aliases.contains(head)) { aliases.add(head) }
    }
}

private func validForm(s: String): Bool { s.size <= 80 && validLookup.find(s).isSome() }

func dictionaryIndex(a: Array<String>, build: Bool): Array<String> {
    if (a.isEmpty() || a.size > 200000 || a.size % 4 != 0) {
        throw IllegalArgumentException("离线查询词典格式不正确")
    }
    let entries = HashMap<String, Lexeme>(a.size)
    let heads = HashSet<String>(a.size / 4)
    for (i in 0..a.size : 4) {
        if (!validForm(a[i]) || !heads.add(a[i]) || a[i+1].trim().isEmpty() ||
            units(a[i+1]) > 4000 || units(a[i+2]) > 200 || units(a[i+3]) > 4000) {
            throw IllegalArgumentException("离线查询词条格式不正确")
        }
        if (build) { entries[a[i]] = Lexeme() }
    }
    if (!build) { return [] }
    for (i in 0..a.size : 4) {
        let head = a[i]
        let entry = entries[head]
        entry.independent = independentHead.find(a[i+1]).isSome()
        for (part in a[i+3].split("/")) {
            let pair = part.split(":", removeEmpty: false)
            if (pair.size < 2) { continue }
            for (raw in part[pair[0].size+1..].split(",")) {
                let form = lower(raw.trim())
                if (pair[0] == "0" && heads.contains(form) && form != head) {
                    if (!entry.roots.contains(form)) { entry.roots.add(form) }
                    entry.alias(form)
                } else if (inflectionKinds.contains(pair[0]) && validForm(form)) {
                    if (!entries.contains(form)) { entries[form] = Lexeme() }
                    entries[form].alias(head)
                }
            }
        }
    }
    for (i in 0..a.size : 4) {
        let entry = entries[a[i]]
        if (entry.roots.isEmpty() && !entry.independent && inflectionLabel.find(a[i+1]).isSome()) {
            entry.roots.add(all: entry.aliases.toArray())
        }
    }
    // Headwords cannot contain newlines. Store only exceptions to the default
    // [spelling] result, in the caller's per-dictionary cache.
    let out = ArrayList<String>(entries.size * 3)
    for ((form, entry) in entries) {
        if (entry.roots.isEmpty() && entry.aliases.isEmpty()) { continue }
        let direct = ArrayList<String>()
        if (entry.independent || entry.roots.isEmpty()) { direct.add(form) }
        direct.add(all: entry.roots.toArray())
        for (alias in entry.aliases) {
            if (!direct.contains(alias)) { direct.add(alias) }
        }
        out.add(form)
        out.add(String.join(direct.toArray(), delimiter: "\n"))
        out.add(String.join(entry.roots.toArray(), delimiter: "\n"))
    }
    return out.toArray()
}

func lookupKeys(text: String): Array<String> {
    let word = normalized(text.trim())
    if (!validForm(word)) { return [] }
    let forms = candidates(word)
    return if (forms.isEmpty()) { [word] } else { forms }
}

func lookupResults(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (i in 0..a.size : 2) {
        let resolved = if (a[i+1].isEmpty()) { [a[i]] } else { a[i+1].split("\n") }
        for (head in resolved) {
            if (!result.contains(head)) { result.add(head) }
            if (result.size == 8) { return result.toArray() }
        }
    }
    return result.toArray()
}
