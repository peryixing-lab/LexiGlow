package lexicore

import std.collection.*
import std.unicode.*
import std.regex.*

private let forbiddenDeclaration = utfRe(#"(?i)<!\s*(DOCTYPE|ENTITY)\b"#)
private let wordNamespaces = ["http://schemas.openxmlformats.org/wordprocessingml/2006/main",
    "http://purl.oclc.org/ooxml/wordprocessingml/main"]

func checkDocument(a: Array<String>): Array<String> {
    if (forbiddenDeclaration.find(a[0]).isSome()) {
        throw IllegalArgumentException("DOCX 正文不允许 DTD 或外部实体")
    }
    ["0","0","0","0","","","","0"]
}

// Carry only unfinished paragraph, cell and row data across XML event pages.
// Row contents and cell count are separate because an empty cell is significant.
func documentText(a: Array<String>): Array<String> {
    var document = a[1] == "1"
    var inCell = a[2] == "1"
    var inText = a[3] == "1"
    let previous = num(a[4])
    let paragraph = ArrayList<String>()
    let cell = ArrayList<String>()
    let row = ArrayList<String>()
    if (!a[5].isEmpty()) { paragraph.add(a[5]) }
    if (!a[6].isEmpty()) { cell.add(a[6]) }
    if (a[8] == "1") { row.add(a[7]) }
    let lines = ArrayList<String>()
    for (i in 9..a.size : 4) {
        if (num(a[i]) > 100 || previous+lines.size > 10000) {
            throw IllegalArgumentException("DOCX 正文层级过深或格式不支持")
        }
        let event = a[i+1]
        let value = a[i+3]
        if (event == "text") {
            if (inText) { paragraph.add(value) }
            continue
        }
        if (!wordNamespaces.contains(a[i+2])) { continue }
        let parts = value.split(":", removeEmpty: false)
        let name = parts[parts.size-1]
        if (event == "start") {
            match (name) {
                case "document" => document = true
                case "tr" => row.clear()
                case "tc" => inCell = true; cell.clear()
                case "p" => paragraph.clear()
                case "t" => inText = true
                case "tab" => paragraph.add("\t")
                case "br" | "cr" => paragraph.add("\n")
                case _ => ()
            }
        } else if (event == "end") {
            match (name) {
                case "t" => inText = false
                case "p" =>
                    let line = String.join(paragraph.toArray())
                    if (inCell) {
                        if (cell.size > 0) { cell.add(" ") }
                        if (!line.isEmpty()) { cell.add(line) }
                    } else if (!line.trim().isEmpty()) { lines.add(line) }
                    paragraph.clear()
                case "tc" =>
                    row.add(String.join(cell.toArray()).trim())
                    inCell = false
                    cell.clear()
                case "tr" =>
                    if (row.size > 0) { lines.add(String.join(row.toArray(), delimiter: "\t")); row.clear() }
                case _ => ()
            }
        }
    }
    if (a[0] == "finish" && !document) { throw IllegalArgumentException("DOCX 正文层级过深或格式不支持") }
    let result = ArrayList<String>([flag(document),flag(inCell),flag(inText),(previous+lines.size).toString(),
        String.join(paragraph.toArray()),String.join(cell.toArray()),String.join(row.toArray(),delimiter: "\t"),flag(row.size > 0)])
    result.add(all: lines.toArray())
    result.toArray()
}
