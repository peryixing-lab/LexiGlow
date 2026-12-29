package lexicore

import std.collection.*
import std.regex.*
import std.unicode.*

private let noteExtension = utfRe(#"(?i)\.(md|markdown|txt)$"#)
private let unsafeFile = utfRe(#"[/\\:*?"<>|\x00-\x1f]+"#)
private let titleEdges = utfRe(#"^[.\s_]+|[.\s_]+$"#)
private let titleField = utfRe(#"(?i)^title:\s*(.+)$"#)
private let titleQuotes = utfRe(#"^["']|["']$"#)
private let heading = utfRe(#"^(#{1,6})\s+(.+)$"#)
private let separatorLine = utfRe(#"^\|(?:\s*:?-{2,}:?\s*\|)+$"#)
private let wiki = utfRe(#"\[\[([^\]|]+)(?:\|[^\]]+)?\]\]"#)
private let quotation = utfRe(#"(?i)^\s*>\s?(?:\[![A-Z]+\]\s*)?"#)
private let taskLine = utfRe(#"^\s*[-*+]\s+\[[ xX]\]\s+"#)
private let styledText = utfRe(#"(\*\*|__|==|~~|\*|_)`?([^`*_~=\n]+)`?\1"#)
private let inlineCode = utfRe(#"`([^`\n]+)`"#)
private let blankLines = utfRe(#"\n{3,}"#)
private let controls = utfRe(#"[\x00-\x1f]+"#)
private let lineBreak = utfRe(#"\r?\n"#)

private func fallback(s: String, other: String): String { if (s.isEmpty()) { other } else { s } }

func noteName(a: Array<String>): String {
    let title = unsafeFile.replaceAll(noteExtension.replaceAll(a[0], ""), "_")
    return fallback(clip(titleEdges.replaceAll(title, ""),80),a[1]) + ".md"
}

private func wikiText(text: String): String {
    replaceMatches(wiki, text, { m =>
        let raw = m.matchString()
        let key = m.matchString(1)
        if (raw.size > key.size+4) { raw[key.size+3..raw.size-2] } else { key }
    })
}

func parseNote(a: Array<String>, titleOnly: Bool): Array<String> {
    let text = a[0].removePrefix("\u{feff}").replace("\r\n","\n").replace("\r","\n")
    let lines = text.split("\n", removeEmpty: false)
    var start: Int64 = 0
    var title = ""
    if (text.startsWith("---\n")) {
        for (i in 1..lines.size) {
            let line = lines[i].trim()
            if (line == "---" || line == "...") { start = i+1; break }
            if (let Some(m) <- titleField.find(line, group: true)) {
                let raw = m.matchString(1)
                let cleaned = titleQuotes.replaceAll(raw,"").trim()
                if (titleOnly) { return [raw.trim(), cleaned] }
                if (title.isEmpty()) { title = cleaned }
            }
        }
    }
    let name = noteExtension.replaceAll(a[1],"").trim()
    if (titleOnly) { return ["", fallback(name,"词萤学习笔记")] }
    var first = ""
    var fenced = false
    let body = ArrayList<String>()
    let label = { m: MatchData => m.matchString(1) }
    for (i in start..lines.size) {
        let line = lines[i].trim()
        if (line.startsWith("```") || line.startsWith("~~~")) { fenced = !fenced; continue }
        if (fenced) { continue }
        if (let Some(m) <- heading.find(line, group: true)) {
            if (m.matchString(1) == "#" && first.isEmpty()) { first = wikiText(m.matchString(2)).trim() }
            else { body.add(m.matchString(2).trim()) }
            continue
        }
        if (separatorLine.find(line).isSome()) { continue }
        let links = replaceMatches(markdownUrl, replaceMatches(imageUrl, lines[i], label), label)
        let content = taskLine.replaceAll(quotation.replaceAll(wikiText(links), ""), "")
        let plain = replaceMatches(styledText, content, { m => m.matchString(2) })
        body.add(replaceMatches(inlineCode, plain, label))
    }
    let result = fallback(title,fallback(first,fallback(name,"知萤联动文章")))
    return [clip(result,80), articleBody(blankLines.replaceAll(String.join(body.toArray(), delimiter: "\n"), "\n\n"))]
}

private func yaml(s: String): String {
    let value = controls.replaceAll(s," ").trim().replace("\\","\\\\").replace("\"","\\\"")
    return "\"" + value + "\""
}

private func focusWord(sentence: String, explicitWord: String): String {
    if (!explicitWord.trim().isEmpty()) { return normalized(explicitWord.trim()) }
    var best = ""
    for (matchWord in sharedWord.findAll(sentence)) {
        let word = normalized(matchWord.matchString())
        if (word.size > best.size && word.size <= 40) { best = word }
    }
    return best
}

private func highlight(sentence: String, focus: String): String {
    let text = sentence.trim()
    if (focus.isEmpty()) { return text }
    let escaped = focus.replace("\\E", "\\E\\\\E\\Q")
    let pattern = utfRe("(?i)\\b\\Q" + escaped + "\\E\\b")
    if (let Some(m) <- pattern.find(text)) {
        return text[0..m.matchPosition().start] + "[[" + m.matchString() + "]]" + text[m.matchPosition().end..]
    }
    return text
}

private func header(title: String, tags: String, uri: String, mistakes!: Bool = false): ArrayList<String> {
    let section = if (mistakes) { "英语复盘" } else { "英语精读" }
    return ArrayList<String>(["---", "title: " + yaml(title), "notebook: " + yaml(section), "tags: " + tags,
        "source_app: \"LexiGlow\"", "source_uri: " + yaml(uri)])
}

private func finishNote(lines: ArrayList<String>): String {
    String.join(lines.toArray(), delimiter: "\n") + "\n"
}

func wordNote(a: Array<String>): String {
    let spelling = a[0].trim()
    let uri = "lexiglow://word?spelling=" + a[1]
    let lines = header(spelling, #"["词萤词卡", "词汇积累"]"#, uri)
    lines.add(all: ["word: " + yaml(spelling), "strength: " + yaml(a[4]), "captured_date: " + yaml(a[6]), "---",
        "- **音标**：" + fallback(a[2],"—"), "- **核心释义**：" + lineBreak.replaceAll(a[3],"；"),
        "- **记忆状态**：强度 " + a[4] + " / 100（已复习 " + a[5] + " 次）",
        "- **词萤联动**：[在词萤中打开词卡](" + uri + ") · [打开今日计划](lexiglow://study/plan)"])
    if (!a[7].trim().isEmpty()) {
        lines.add(all: ["", "## 例句与语境", "", "> " + a[7].trim()])
        if (!a[8].trim().isEmpty()) { lines.add("> " + a[8].trim()) }
    }
    if (a.size == 9) { return finishNote(lines) }
    let notes = ArrayList<String>()
    let parts = ArrayList<String>()
    let labels = ["前缀 ", "词根 ", "后缀 ", ""]
    for (i in 0..4) {
        let part = a[9+i].trim()
        if (!part.isEmpty()) { parts.add(labels[i] + part) }
    }
    if (!parts.isEmpty()) { notes.add("- **词根词缀**：" + String.join(parts.toArray(),delimiter:" · ")) }
    let end = 15 + num(a[13])
    let last = end + num(a[14])
    if (end > 15) { notes.add("- **常见搭配**：" + String.join(a[15..end], delimiter:" · ")) }
    let links = ArrayList<String>()
    for (word in a[end..last]) {
        if (!word.isEmpty()) { links.add("[[" + word.trim() + "]]") }
    }
    if (!links.isEmpty()) { notes.add("- **同族派生**：" + String.join(links.toArray(), delimiter:" · ")) }
    links.clear()
    for (i in last..a.size : 3) {
        let head = a[i].trim()
        let note = fallback(a[i+1],a[i+2]).trim()
        if (head.isEmpty()) {
            if (!note.isEmpty()) { links.add(note) }
        } else {
            links.add("[[" + head + "]]" + (if (note.isEmpty()) { "" } else { "（" + note + "）" }))
        }
    }
    if (!links.isEmpty()) { notes.add("- **易混辨析**：" + String.join(links.toArray(), delimiter:"；")) }
    if (!notes.isEmpty()) { lines.add(all: ["","## 词汇拓展与双链",""]); lines.add(all: notes.toArray()) }
    return finishNote(lines)
}

func sentenceNote(a: Array<String>): String {
    let title = fallback(a[1],"英语伴读").trim()
    let focus = focusWord(a[0],a[4])
    let uri = if (a[2] == "0") { "lexiglow://study/sentences" } else { "lexiglow://article?id=" + a[2] }
    let lines = header("原句摘录 · " + fallback(focus,clip(title,24)), #"["词萤原句", "英语精读"]"#, uri)
    lines.add(all: ["article_title: " + yaml(title), "captured_date: " + yaml(a[5]), "---",
        "> " + highlight(a[0],focus), "", "- **来源文章**：《" + title + "》"])
    if (!focus.isEmpty()) {
        let encoded = if (a[4].trim().isEmpty()) { focus } else { a[6] }
        lines.add("- **核心词汇**：[[" + focus + "]]（[在词萤中查词](lexiglow://word?spelling=" + encoded + ")）")
    }
    if (!a[3].trim().isEmpty()) { lines.add("- **精读笔记**：" + a[3].trim()) }
    let back = if (a[2] == "0") { "" } else { "[回到词萤原文伴读](" + uri + ") · " }
    lines.add("- **词萤联动**：" + back + "[打开词萤原句本](lexiglow://study/sentences)")
    return finishNote(lines)
}

func sentenceCollection(a: Array<String>): String {
    let count = min(50,(a.size-1)/4)
    let lines = header("词萤原句摘录合集 · " + a[0], #"["词萤原句", "原句合集"]"#, "lexiglow://study/sentences")
    lines.add(all: ["captured_date: " + yaml(a[0]), "---", "共收录 " + count.toString() +
        " 条原句摘录，点击 `[[单词]]` 可在知萤中建立双向链接，或点击 [回到词萤原句本](lexiglow://study/sentences)。"])
    for (j in 0..count) {
        let i = j*4+1
        let sentence = highlight(a[i],focusWord(a[i],""))
        let title = fallback(a[i+1],"英语伴读").trim()
        lines.add(all: ["", "## " + (j+1).toString() + ". 来自《" + title + "》", "", "> " + sentence])
        if (!a[i+3].trim().isEmpty()) { lines.add(all: ["", "- **备注**：" + a[i+3].trim()]) }
        if (a[i+2] != "0") { lines.add("- **原文直达**：[在词萤中打开《" + title + "》](lexiglow://article?id=" + a[i+2] + ")") }
    }
    return finishNote(lines)
}

func mistakesNote(a: Array<String>): String {
    let count = min(50,(a.size-1)/8)
    let lines = header("词萤错题复盘 · " + a[0], #"["词萤错题本", "词汇复盘"]"#, "lexiglow://study/mistakes", mistakes: true)
    lines.add(all: ["review_date: " + yaml(a[0]), "---", "共整理 " + count.toString() +
        " 个易错词，点击 `[[单词]]` 可在知萤中关联过往阅读笔记，或点击 [回到词萤错题本练习](lexiglow://study/mistakes)。",
        "", "| 单词 | 音标 | 核心释义 | 错误次数 | 强度 | 词萤直达 |", "| :--- | :--- | :--- | :---: | :---: | :--- |"])
    let examples = ArrayList<String>()
    for (j in 0..count) {
        let i = 8*j+1
        let phonetic = fallback(a[i+1],"—").replace("|","/")
        let meaning = clip(lineBreak.replaceAll(a[i+2],"；").replace("|","｜"),60)
        lines.add("| [[" + a[i].trim() + "]] | " + phonetic + " | " + meaning + " | " + a[i+3] +
            " 次 | " + a[i+4] + " | [词卡](lexiglow://word?spelling=" + a[i+5] + ") |")
        if (examples.size < 15 && !a[i+6].trim().isEmpty()) {
            let extra = if (a[i+7].isEmpty()) { "" } else { "（" + a[i+7].trim() + "）" }
            examples.add("- **[[" + a[i] + "]]**：" + a[i+6].trim() + extra)
        }
    }
    if (!examples.isEmpty()) { lines.add(all: ["", "## 重点易错词例句", ""]); lines.add(all: examples.toArray()) }
    return finishNote(lines)
}
