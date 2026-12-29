package lexicore

import std.collection.*
import std.unicode.*

private let validHead = utfRe(#"^[a-z][a-z'-]{1,29}$"#)
private let lexicalRun = utfRe(#"[A-Za-z'-]+"#)
private let consonantY = utfRe("[^aeiou]y$")
private let pluralEs = utfRe("(?:s|x|z|ch|sh)$")
private let doubled = utfRe("[^aeiou][aeiou][^aeiouwxy]$")
private let nounVerb = utfRe(#"\b(?:adj|adv|vt|vi|v|n|a)\."#)

private func inflect(w: String, kind: Int64): String {
    if (kind == 0) { return w }
    let n = w.size
    if (kind == 1) {
        if (consonantY.find(w).isSome()) { return w[0..n-1] + "ies" }
        return w + (if (pluralEs.find(w).isSome()) { "es" } else { "s" })
    }
    let extra = if (n <= 4 && doubled.find(w).isSome()) { w[n-1..] } else { "" }
    if (kind == 2) {
        if (w.endsWith("e")) { return w + "d" }
        if (consonantY.find(w).isSome()) { return w[0..n-1] + "ied" }
        return w + extra + "ed"
    }
    if (w.endsWith("ie")) { return w[0..n-2] + "ying" }
    if (w.endsWith("e") && !w.endsWith("ee")) { return w[0..n-1] + "ing" }
    return w + extra + "ing"
}

// -1 means absent, -2 means the sentence requires two different answer forms.
private func clozeForm(head: String, sentence: String): (Int64, String, String) {
    let w = head.trim().toAsciiLower()
    if (validHead.find(w).isNone()) { return (-1, "", "") }
    let forms = Array<String>(4, { i => inflect(w, i) })
    var kind: Int64 = -1
    var answer = ""
    for (m in lexicalRun.findAll(sentence)) {
        let token = m.matchString().toAsciiLower()
        for (i in 0..4) {
            if (token != forms[i]) { continue }
            if (kind == -1) { kind = i; answer = token }
            if (answer != token) { return (-2, "", "") }
            break
        }
    }
    let picked = answer
    let masked = replaceMatches(lexicalRun, sentence, { m =>
        if (m.matchString().toAsciiLower() == picked) { "_____" } else { m.matchString() }
    })
    return (kind, answer, masked)
}

func containsCloze(a: Array<String>): Array<String> {
    let (kind, _, _) = clozeForm(a[0], a[1])
    return [flag(kind != -1)]
}

private func parts(meaning: String): Array<String> {
    let result = ArrayList<String>()
    for (m in nounVerb.findAll(meaning.toAsciiLower())) {
        result.add(match (m.matchString()) {
            case "a." => "adj."
            case "vi." | "vt." => "v."
            case other => other
        })
    }
    return result.toArray()
}

// Each word row is [id, headword, meaning, example, translation]. Keep the
// source index so the ArkUI page gets the exact Word object it supplied.
func clozeRound(a: Array<String>): Array<String> {
    let count = (a.size - 2) / 5
    let limit = num(a[0])
    let single = limit == -1
    let preferred = HashSet<String>(a[1].split(","))
    let order = Array<Int64>(count, { i => 2 + 5*i })
    let targets = if (single) { [2] } else { shuffled(order.clone()) }
    let ids = HashSet<String>()
    let heads = HashSet<String>()
    let out = ArrayList<String>()
    let priorities = HashMap<Int64, Array<String>>()
    for (i in targets) {
        let id = a[i]
        let w = a[i+1].trim().toAsciiLower()
        if (id.isEmpty() || ids.contains(id) || heads.contains(w) || a[i+4].trim().isEmpty() ||
            (!a[1].isEmpty() && !preferred.contains(id))) { continue }
        let (kind, answer, masked) = clozeForm(w, a[i+3])
        if (kind < 0) { continue }
        let targetParts = parts(a[i+2])
        let buckets = Array<ArrayList<Int64>>(4, { _ => ArrayList<Int64>() })
        let options = ArrayList<(String, String)>()
        options.add((id, answer))
        let used = HashSet<String>([id])
        let spellings = HashSet<String>([answer])
        func offer(j: Int64): Unit {
            if (used.contains(a[j])) { return }
            let text = inflect(a[j+1].trim().toAsciiLower(), kind)
            if (!spellings.add(text)) { return }
            used.add(a[j])
            options.add((a[j], text))
        }
        // Once three top-priority distractors have been found, later
        // candidates cannot change the result of a stable priority sort.
        let top = if (targetParts.isEmpty()) { 2 } else { 0 }
        let length = units(a[i+1])
        for (j in shuffled(order)) {
            if (a[j].isEmpty() || id == a[j] || a[i+1].toAsciiLower() == a[j+1].toAsciiLower() ||
                validHead.find(a[j+1].trim().toAsciiLower()).isNone()) { continue }
            var same = false
            if (!targetParts.isEmpty()) {
                if (!priorities.contains(j)) { priorities[j] = parts(a[j+2]) }
                for (part in priorities[j]) {
                    if (targetParts.contains(part)) { same = true; break }
                }
            }
            let delta = length - units(a[j+1])
            let close = delta >= -3 && delta <= 3
            let rank: Int64 = (if (same) { 0 } else { 2 }) + (if (close) { 0 } else { 1 })
            if (rank == top) { offer(j) } else { buckets[rank].add(j) }
            if (options.size == 4) { break }
        }
        for (bucket in buckets) {
            if (options.size == 4) { break }
            for (j in bucket) {
                offer(j)
                if (options.size == 4) { break }
            }
        }
        if (options.size < 4) { continue }
        out.add(((i-2)/5).toString())
        out.add(masked)
        for ((optionId, text) in shuffled(options.toArray())) { out.add(optionId); out.add(text) }
        ids.add(id)
        heads.add(w)
        if (single || ids.size >= limit) { break }
    }
    return out.toArray()
}

// Pack entries must have a usable translation and contain the headword.
// For imported words, only request a supplement when their own pair fails.
func exampleKeys(a: Array<String>, pack: Bool): Array<String> {
    let out = ArrayList<String>()
    for (i in 0..a.size : 3) {
        let (kind, _, _) = clozeForm(a[i], a[i+1])
        let usable = kind != -1 && !a[i+2].trim().isEmpty()
        if (pack == usable) {
            out.add((i/3).toString())
            out.add(lower(if (pack) { a[i] } else { a[i].trim() }))
        }
    }
    return out.toArray()
}
