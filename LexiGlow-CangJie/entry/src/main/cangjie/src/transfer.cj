package lexicore

import std.collection.*
import std.unicode.*

private let bookFields = ["word", "phonetic", "meaning", "example", "translation"]
private let fieldLimits: Array<Int64> = [80, 200, 600, 2000, 2000]
private let phrase = utfRe(#"^[a-z][a-z '\-]*[a-z]$|^[a-z]$"#)
private let textHeader = utfRe(#"(?i)^(单词|英文|word)[\t ]+(释义|中文|meaning)$"#)
private let columnWord = utfRe(#"^[a-zA-Z][a-zA-Z '\-]*$"#)
private let soloWord = utfRe(#"^[a-zA-Z][a-zA-Z'\-]*$"#)
private let colonPair = utfRe(#"^([A-Za-z][A-Za-z '\-]*?)\s*[:：]\s*(.+)$"#)
private let chinesePair = utfRe(#"^([A-Za-z][A-Za-z '\-]*?)\s+(?=(?:(?:n|v|adj|adv|prep|pron|conj|det|aux|num|interj|a)\.\s*)?[㐀-鿿])(.+)$"#)
private let txtBreak = utfRe(#"[\t\r\n]+"#)
private let controlText = utfRe(#"[\x00-\x08\x0b\x0c\x0e-\x1f]"#)

private func headerName(cell: String): String {
    match (lower(cell.trim().removePrefix("\"").removeSuffix("\""))) {
        case "单词" | "英文" | "英语" | "词汇" => "word"
        case "释义" | "中文" | "中文释义" | "含义" => "meaning"
        case "音标" => "phonetic"
        case "例句" | "英文例句" => "example"
        case "译文" | "例句翻译" | "中文例句" => "translation"
        case other => other
    }
}

private func hasColumn(line: String, delimiter: String): Bool {
    if (!line.contains(delimiter)) { return false }
    for (value in line.split(delimiter)) {
        if (headerName(value) == "word") { return true }
    }
    return false
}

private func validHeader(header: Array<String>): Bool {
    header.contains("word") && header.contains("meaning") && HashSet<String>(header).size == header.size
}

private func projectRow(header: Array<String>, fields: Array<String>): Array<String> {
    let result = Array<String>(5, repeat: "")
    for (i in 0..min(header.size, fields.size)) {
        for (j in 0..5) {
            if (header[i] == bookFields[j]) { result[j] = fields[i] }
        }
    }
    return result
}

// CSV control characters are ASCII. Accumulate UTF-8 bytes until the next
// delimiter outside quotes, then validate the decoded cell in UTF-16 units.
private func csvTable(content: String, context: BookContext): Array<Array<String>> {
    let rows = ArrayList<Array<String>>()
    let row = ArrayList<String>()
    let cell = ArrayList<UInt8>()
    var quoted = false
    var closed = false
    var i: Int64 = 0
    func finishCell(): Unit {
        let value = String.fromUtf8(cell.toArray())
        if (units(value) > 2000) { throw IllegalArgumentException("CSV 字段过长或列数过多") }
        row.add(value)
        cell.clear()
        closed = false
    }
    func finishRow(): Unit {
        for (v in row) {
            if (!v.trim().isEmpty()) { rows.add(row.toArray()); break }
        }
        row.clear()
    }
    while (i < content.size) {
        if (i%4096 == 0) { context.check() }
        let b = content[i]
        i++
        if (quoted) {
            if (b != 34) { cell.add(b) }
            else if (i < content.size && content[i] == 34) { cell.add(b); i++ }
            else { quoted = false; closed = true }
        } else if (b == 34) {
            if (!cell.isEmpty() || closed) { throw IllegalArgumentException("CSV 引号位置不正确") }
            quoted = true
        } else if (b == 44 || b == 13 || b == 10) {
            finishCell()
            if (b != 44) {
                if (b == 13 && i < content.size && content[i] == 10) { i++ }
                finishRow()
                if (rows.size > 5001) { throw IllegalArgumentException("每次最多导入 5000 个单词") }
            }
        } else if (!closed) { cell.add(b) }
        else if (b != 32 && b != 9) { throw IllegalArgumentException("CSV 结束引号后应为逗号或换行") }
        if (cell.size > 6000 || row.size > 20) { throw IllegalArgumentException("CSV 字段过长或列数过多") }
    }
    if (quoted) { throw IllegalArgumentException("CSV 引号未闭合") }
    finishCell()
    finishRow()
    if (rows.size < 2) { throw IllegalArgumentException("CSV 需要表头和单词行；必需列为 word, meaning") }
    let header = rows[0].map({ s => headerName(s) })
    if (!validHeader(header)) { throw IllegalArgumentException("CSV 表头需要唯一的 word 和 meaning 列") }
    return Array<Array<String>>(rows.size-1, { k =>
        if (rows[k+1].size > header.size) {
            throw IllegalArgumentException("CSV 第 " + (k+2).toString() + " 行列数超过表头；含逗号的内容请用双引号包住")
        }
        projectRow(header, rows[k+1])
    })
}

private func plainLines(s: String): Array<String> {
    s.replace("\r\n", "\n").replace("\r", "\n").split("\n", removeEmpty: false)
}

func docxLines(s: String, context!: BookContext = BookContext()): String {
    let lines = ArrayList<String>()
    for (raw in plainLines(s)) {
        context.check()
        let text = raw.trim()
        if (text.isEmpty()) { continue }
        if (text.contains("\t")) {
            if (hasColumn(text, "\t") || columnWord.find(text.split("\t")[0].trim()).isSome()) { lines.add(raw) }
        } else if (soloWord.find(text).isSome() || colonPair.find(text).isSome() || chinesePair.find(text).isSome()) {
            lines.add(raw)
        }
    }
    if (lines.isEmpty()) { throw IllegalArgumentException("DOCX 中没有找到单词列表，请用单词表格或每行一个单词") }
    return String.join(lines.toArray(), delimiter: "\n")
}

private func plainTable(content: String, context: BookContext): Array<Array<String>> {
    let lines = plainLines(content)
    let rows = ArrayList<Array<String>>()
    var header = Array<String>()
    for (i in 0..lines.size) {
        if (i%64 == 0) { context.check() }
        let line = lines[i].trim()
        if (line.isEmpty()) { continue }
        let lineNo = "第 " + (i+1).toString() + " 行"
        if (hasColumn(line, "\t")) {
            header = line.split("\t", removeEmpty: false).map({ v => headerName(v) })
            if (!validHeader(header)) { throw IllegalArgumentException(lineNo + "表头需要唯一的单词和释义列") }
        } else if (textHeader.find(line).isSome()) { continue }
        else if (line.contains("\t")) {
            let fields = line.split("\t", removeEmpty: false)
            if (fields.size > 5) { throw IllegalArgumentException(lineNo + "列数过多，最多 5 列") }
            let labels = if (!header.isEmpty()) { header } else if (fields.size <= 2) { ["word", "meaning"] } else { bookFields }
            rows.add(projectRow(labels, fields))
        } else {
            var pair = colonPair.find(line, group: true)
            if (pair.isNone()) { pair = chinesePair.find(line, group: true) }
            if (let Some(m) <- pair) {
                rows.add([m.matchString(1), "", m.matchString(2), "", ""])
            } else {
                if (line.contains(" ")) { throw IllegalArgumentException(lineNo + "需要单个英语词，短语请同时填写释义") }
                rows.add([line, "", "", "", ""])
            }
        }
        if (rows.size > 5000) { throw IllegalArgumentException("每次导入应包含 1 至 5000 个单词") }
    }
    return rows.toArray()
}

// JSON rows carry type tags so missing, non-string and empty values do not
// collapse to the same representation when crossing the native boundary.
func parseBook(a: Array<String>, context!: BookContext = BookContext()): Array<String> {
    let json = a[0] == "json"
    let csv = !json && hasColumn(plainLines(a[2])[0], ",")
    let rows = if (json) {
        Array<Array<String>>((a.size-2)/5, { i => a[(2+i*5)..(7+i*5)] })
    } else if (csv) { csvTable(a[2], context) } else { plainTable(a[2], context) }
    if (rows.isEmpty() || rows.size > 5000) { throw IllegalArgumentException("每次导入应包含 1 至 5000 个单词") }
    let result = ArrayList<String>()
    let name = clip(a[1].trim(), 60)
    result.add(if (name.isEmpty()) { "我的导入词书" } else { name })
    let seen = HashSet<String>()
    for (i in 0..rows.size) {
        if (i%64 == 0) { context.check() }
        let row = rows[i]
        let prefix = "第 " + (i+1).toString() + " 个单词"
        if (json && row[0] == "!") { throw IllegalArgumentException(prefix + "格式有误") }
        for (j in [0, 2, 1, 3, 4]) {
            let key = bookFields[j]
            let required = j == 0 || (j == 2 && (json || csv))
            if (json && row[j] == "") {
                if (required) { throw IllegalArgumentException(prefix + "缺少 " + key) }
                continue
            }
            if (json && !row[j].startsWith(":")) { throw IllegalArgumentException(prefix + "的 " + key + " 应为文本") }
            let text = (if (json) { row[j][1..] } else { row[j] }).trim()
            if ((required && text.isEmpty()) || units(text) > fieldLimits[j] || controlText.find(text).isSome()) {
                throw IllegalArgumentException(prefix + "的 " + key + " 为空、过长或含无效字符")
            }
            row[j] = if (j == 0) { lower(text) } else { text }
        }
        if (phrase.find(row[0]).isNone()) {
            throw IllegalArgumentException("第 " + (i+1).toString() + " 个 word 应为英语单词或短语")
        }
        if (seen.add(row[0])) { result.add(all: row) }
    }
    return result.toArray()
}

func formatBook(a: Array<String>): String {
    let csv = a[0] == "csv"
    if (!csv && a[0] != "txt") { throw IllegalArgumentException("请选择 JSON、CSV 或 TXT 导出格式") }
    let sep = if (csv) { "," } else { "\t" }
    let rows = ArrayList<String>()
    rows.add(String.join(bookFields, delimiter: sep))
    for (i in 1..a.size : 5) {
        let values = a[i..i+5].map({ text =>
            if (csv) { "\"" + text.replace("\"", "\"\"") + "\"" }
            else { txtBreak.replaceAll(text, " ") }
        })
        rows.add(String.join(values, delimiter: sep))
    }
    return "\u{feff}" + String.join(rows.toArray(), delimiter: "\r\n")
}
