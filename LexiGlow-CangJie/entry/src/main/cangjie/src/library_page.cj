package lexicore

import std.collection.*

// ECMAScript WhiteSpace and LineTerminator, including a pasted BOM.
// Input is valid UTF-8. Inspect only boundary code points, avoiding two
// regex replacements and temporary strings per dictionary word.
private func pageSpace(text: String, i: Int64): Int64 {
    let b = text[i]
    if (b == 32 || (b >= 9 && b <= 13)) { return 1 }
    if (b < 128 || i+1 >= text.size) { return 0 }
    let second = text[i+1]
    if (b == 0xc2 && second == 0xa0) { return 2 }
    if (i+2 >= text.size) { return 0 }
    let third = text[i+2]
    if ((b == 0xe1 && second == 0x9a && third == 0x80) ||
        (b == 0xe2 && second == 0x80 && ((third >= 0x80 && third <= 0x8a) ||
            third == 0xa8 || third == 0xa9 || third == 0xaf)) ||
        (b == 0xe2 && second == 0x81 && third == 0x9f) ||
        (b == 0xe3 && second == 0x80 && third == 0x80) ||
        (b == 0xef && second == 0xbb && third == 0xbf)) { return 3 }
    0
}

func pageTrim(text: String): String {
    var start: Int64 = 0
    var end = text.size
    while (start < end) {
        let width = pageSpace(text,start)
        if (width == 0) { break }
        start += width
    }
    while (end > start) {
        var at = end-1
        while (at > start && text[at] >= 0x80 && text[at] < 0xc0) { at-- }
        if (pageSpace(text,at) == 0) { break }
        end = at
    }
    if (start == 0 && end == text.size) { text } else { text[start..end] }
}

private func learnedDates(a: Array<String>): Array<String> {
    var total: Int64 = 0
    var selected = ""
    var first = ""
    var last = ""
    for (i in 2..a.size : 2) {
        total += num(a[i+1])
        if (a[i] == a[1] && selected.isEmpty()) { selected = a[i+1] }
        if (!a[i].isEmpty()) {
            if (first.isEmpty()) { first = a[i] }
            last = a[i]
        }
    }
    [total.toString(), if (a.size == 2) { "" } else { a[2] }, flag(a.size > 2),
        if (selected.isEmpty()) { "0" } else { selected }, first, last,
        if (a[1].isEmpty()) { first } else { a[1] }]
}

// A normal preview receives meanings. An edit receives the changed index
// and (headword, meaning) pairs so one pass can also reject collisions.
func previewWords(a: Array<String>, edited!: Bool = false, context!: BookContext = BookContext()): Array<String> {
    let edit = if (edited && a.size >= 4 && a.size%2 == 0) { num(a[1]) } else { -1 }
    if (edited && (edit < 0 || edit >= (a.size-2)/2)) {
        throw IllegalArgumentException("词书字段不完整")
    }
    let key = if (edited) { lower(a[2+edit*2]) } else { "" }
    let stride: Int64 = if (edited) { 2 } else { 1 }
    let size = a.size/stride - 1
    let rows = ArrayList<String>(["0"])
    var count: Int64 = 0
    for (i in 0..size) {
        if (i%128 == 0) { context.check() }
        let at = (i+1)*stride
        if (edited && i != edit && lower(a[at]) == key) {
            throw IllegalArgumentException("导入列表已经有这个单词，可以修改原来的词条。")
        }
        if (pageTrim(a[at+stride-1]).isEmpty()) {
            count++
            if (count <= 100) { rows.add(i.toString()) }
        }
    }
    if (count == 0) {
        for (i in 0..min(100,size)) { rows.add(i.toString()) }
    }
    rows[0] = count.toString()
    rows.toArray()
}

func libraryPage(a: Array<String>): Array<String> {
    match (a[0]) {
        case "books" =>
            if (a[1] == "0" || a[2] == "0") { return ["all"] }
            let result = ArrayList<String>(["filtered"])
            for (i in 3..a.size) {
                if ((a[i] == "custom") == (a[2] == "2")) { result.add((i-3).toString()) }
            }
            result.toArray()
        case "preview" => previewWords(a)
        case "dates" => learnedDates(a)
        case _ => throw IllegalArgumentException("词书操作无效")
    }
}
