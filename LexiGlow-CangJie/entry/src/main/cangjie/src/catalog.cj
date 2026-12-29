package lexicore

import std.collection.*
import std.unicode.*
import std.sort.*

func wordInitial(s: String): String {
    let word = s.trim()
    if (!word.isEmpty()) {
        let first = word.toRuneArray()[0].toString().toUpper()
        if (first.size == 1 && first[0] >= 65 && first[0] <= 90) { return first }
    }
    return "#"
}

// Rank A..Z before #. A row cannot straddle two letter groups.
func alphabet(a: Array<String>): Array<String> {
    let width = min(3, max(1, num(a[0])))
    let n = (a.size-1)/2
    let initials = Array<String>(n, { i => wordInitial(a[1+2*i]) })
    let texts = Array<String>(n, { i => lower(a[1+2*i].trim()) })
    let ids = Array<Int64>(n, { i => num(a[2+2*i]) })
    let order = Array<Int64>(n, { i => i })
    sort(order, by: { x, y =>
        let left = if (initials[x] == "#") { "[" } else { initials[x] }
        let right = if (initials[y] == "#") { "[" } else { initials[y] }
        if (left != right) { left.compare(right) }
        else if (texts[x] != texts[y]) { texts[x].compare(texts[y]) }
        else if (ids[x] != ids[y]) { ids[x].compare(ids[y]) }
        else { x.compare(y) }
    })
    let result = ArrayList<String>()
    var i: Int64 = 0
    while (i < n) {
        let initial = initials[order[i]]
        let keys = ArrayList<String>()
        let items = ArrayList<String>()
        while (i < n && keys.size < width && initials[order[i]] == initial) {
            keys.add(ids[order[i]].toString())
            items.add(order[i].toString())
            i++
        }
        result.add(initial + ":" + String.join(keys.toArray(), delimiter: "-"))
        result.add(String.join(items.toArray(), delimiter: ","))
    }
    return result.toArray()
}

func nearestRow(a: Array<String>): String {
    let pos = num(a[0])+1
    if (pos < 1 || pos >= a.size) { return "-1" }
    for (i in pos..a.size) { if (a[i] != "") { return a[i] } }
    var i = pos
    while (i > 1) {
        i--
        if (a[i] != "") { return a[i] }
    }
    return "-1"
}

func readingWords(body: String): Array<String> {
    let seen = HashSet<String>()
    let words = ArrayList<String>()
    for (m in englishToken.findAll(body)) {
        let word = normalized(m.matchString())
        if (word.size <= 80 && seen.add(word)) { words.add(word) }
    }
    return words.toArray()
}

func readingSummary(a: Array<String>): Array<String> {
    let n = num(a[0])
    let known = HashSet<String>(a[1+n..])
    let coverage = if (n == 0) { 0 } else { Int64(Float64(a.size-n-1) / Float64(n) * 100.0 + 0.5) }
    let result = ArrayList<String>()
    result.add(coverage.toString())
    for (word in a[1..1+n]) {
        if (word.size > 4 && !known.contains(word)) { result.add(word) }
        if (result.size == 4) { break }
    }
    return result.toArray()
}

func readingReason(a: Array<String>): String {
    if (!a[0].isEmpty()) { return a[0] }
    if (a[1] == "1") { return "这篇已经读完，想再读时随时回来。" }
    if (num(a[2]) > 0) { return "上次还没读完，可以从原来的段落接着读。" }
    if (num(a[3]) > 0) { return "有 " + a[3] + " 个词形已有学习记录，可以在文章里再遇见它们。" }
    return "从一小篇原创短文开始，遇到生词可以点按查义。"
}

func readingFilter(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (i in 2..a.size : 2) {
        if ((a[0] == "全部" || a[0] == a[i]) && (a[1] == "全部" || a[1] == a[i+1])) {
            result.add((i/2-1).toString())
        }
    }
    return result.toArray()
}

// [id, level, topic, completed, paragraph, coverage, updatedAt].
func readingOrder(a: Array<String>): Array<String> {
    var latest = ""
    var timestamp: Int64 = 0
    for (i in 0..a.size : 7) {
        if (a[i+3] == "1" && num(a[i+6]) > timestamp) {
            latest = a[i+2]
            timestamp = num(a[i+6])
        }
    }
    let recent = latest
    let order = Array<Int64>(a.size/7, { j => j })
    let keys = order.map({ j =>
        let i = 7*j
        let done = num(a[i+3])
        let score = num(a[i+5])
        let level = match (a[i+1]) { case "入门" => 0; case "基础" => 1; case "进阶" => 2; case _ => -1 }
        [done, if (done == 0 && num(a[i+4]) > 0) { 0 } else { 1 }, -(score/10),
            if (a[i+2] == recent) { 1 } else { 0 }, level, -score, -num(a[i]), j]
    })
    sort(order, by: { x, y =>
        for (k in 0..8) {
            if (keys[x][k] != keys[y][k]) { return keys[x][k].compare(keys[y][k]) }
        }
        x.compare(y)
    })
    return order.map({ i => i.toString() })
}

// Each spelling may resolve to several aliases, in preference order.
// Zero strength is a match and must not fall through to the next alias.
func paragraphMatches(a: Array<String>): Array<String> {
    let end = 1+num(a[0])
    let matched = HashMap<String,String>()
    for (i in end..a.size : 2) { matched[lower(a[i])] = a[i+1] }
    let result = ArrayList<String>()
    for (i in 1..end) {
        for (word in a[i].split("\n")) {
            if (let Some(value) <- matched.get(word)) {
                result.add((i-1).toString())
                result.add(value)
                break
            }
        }
    }
    return result.toArray()
}
