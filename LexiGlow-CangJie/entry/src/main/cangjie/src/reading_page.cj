package lexicore

import std.collection.*

private func noteRows(a: Array<String>): Array<String> {
    let query = lower(a[1])
    let result = ArrayList<String>()
    for (i in 3..a.size : 5) {
        let title = a[i]
        if (!a[2].isEmpty() && title != a[2]) { continue }
        if (!query.isEmpty() && !lower(a[i+1]+"\n"+a[i+2]+"\n"+title+"\n"+a[i+3]).contains(query)) { continue }
        if (a[0] == "practice" && !validTarget(a[i+1],a[i+3],a[i+4])) { continue }
        result.add(((i-3)/5).toString())
        if (a[0] == "practice" && result.size == 5) { break }
    }
    result.toArray()
}

func readingPage(a: Array<String>): Array<String> {
    match (a[0]) {
        case "initial" =>
            for (i in 3..a.size) {
                if (a[i] == a[1]) { return [(i-3).toString()] }
            }
            let last = if (a.size > 3) { a.size-4 } else { 0 }
            [if (num(a[2]) < last) { a[2] } else { last.toString() }]
        case "person" =>
            let name = lower(a[1])
            let stem = if (name.endsWith("'s")) { name.removeSuffix("'s") } else { name.removeSuffix("’s") }
            for (i in 2..a.size) {
                if (lower(a[i]) == stem) { return [a[i]] }
            }
            [""]
        case "link" =>
            // The repository has already restricted the list to one word. A
            // different occurrence in this sentence reuses the saved note.
            for (i in 4..a.size : 3) {
                if (a[i] == a[1] && a[i+1] == a[2] && a[i+2] == a[3]) {
                    return [((i-4)/3).toString()]
                }
            }
            ["-1"]
        case "filter" | "practice" => noteRows(a)
        case "sources" =>
            let seen = HashSet<String>()
            let titles = ArrayList<String>(["全部来源"])
            for (i in 1..a.size) {
                if (seen.add(a[i])) { titles.add(a[i]) }
            }
            titles.toArray()
        case "choices" =>
            let query = lower(a[2])
            let choices = targetChoices(a[1])
            let rows = ArrayList<String>()
            for (i in 0..choices.size : 2) {
                if (query.isEmpty() || lower(choices[i]).contains(query)) {
                    rows.add(choices[i])
                    rows.add(choices[i+1])
                    if (rows.size == 80) { break }
                }
            }
            rows.toArray()
        case _ => throw IllegalArgumentException("阅读页面操作无效")
    }
}
