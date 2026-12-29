package lexicore

import std.regex.*
import std.unicode.*

private let articleExtension = utfRe(#"(?i)\.(txt|docx)\z"#)
private let wordExtension = utfRe(#"(?i)\.(json|csv|txt|docx)\z"#)

func readPolicy(a: Array<String>): Array<String> {
    let size = num(a[1])
    match (a[0]) {
        case "backup" =>
            if (size <= 0 || size > 20971520) { throw IllegalArgumentException("请选择不超过 20 MB 的词萤学习备份") }
            ["1048576","备份未能完整读取，请重新选择"]
        case "article" =>
            if (size <= 0 || size > 5242880) { throw IllegalArgumentException("请选择不超过 5 MB 的 TXT 或 DOCX 文章") }
            ["65536","文章未能完整读取，请重新选择"]
        case "book" =>
            if (size <= 0 || size > 5242880) { throw IllegalArgumentException("请选择不超过 5 MB 的词书文件") }
            ["5242880","文件未能完整读取，请重新选择"]
        case _ => throw IllegalArgumentException("文件类型不支持")
    }
}

func inputDocument(a: Array<String>): Array<String> {
    let name = lower(a[1])
    let archive = a[2] == "80" && a[3] == "75"
    if (a[0] == "article") {
        let docx = archive || name.endsWith(".docx")
        if (!docx && !name.isEmpty() && !name.endsWith(".txt")) { throw IllegalArgumentException("请选择 TXT 或 DOCX 文章") }
        let title = clip(articleExtension.replaceAll(a[1],""),80)
        return [if (docx) { "docx" } else { "text" }, if (title.isEmpty()) { "我的文章" } else { title }]
    }
    let title = if (name.isEmpty()) { "我的导入词书" } else { clip(wordExtension.replaceAll(a[1],""),60) }
    [if (archive || name.endsWith(".docx") || name == "docx") { "docx" } else { "text" },title]
}

func importKind(a: Array<String>): String {
    if (num(a[0]) <= 0 || num(a[0]) > 5242880) { throw IllegalArgumentException("词书内容为空或超过 5 MB") }
    match (a[1]) {
        case "[" => "array"
        case "{" => "object"
        case _ => "text"
    }
}

func importedBookName(a: Array<String>): String {
    if (a[0] == "ciying-learning-backup") {
        throw IllegalArgumentException("这是学习备份，请到「我的 → 从备份恢复进度」恢复，不能作为词书导入")
    }
    let count = num(a[1])
    if (count < 0 || count > 5000) { throw IllegalArgumentException("每次导入应包含 1 至 5000 个单词") }
    let title = a[2].trim()
    if (title.isEmpty()) { a[3] } else { title }
}
