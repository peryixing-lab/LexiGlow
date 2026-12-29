package lexicore

import std.unicode.*

func initializeSteps(): Array<String> {
    ["database","settings","catalog","dictionary","learning","adaptive","enrichment","selection","clearUndo","services","session","plan"]
}

func selectBook(a: Array<String>): String {
    for (i in 2..a.size) { if (a[i] == a[1]) { return a[1] } }
    if (a[0] == "save") { throw IllegalArgumentException("请选择一个已有词书") }
    if (a.size == 2) { throw IllegalArgumentException("没有可学习的词书") }
    a[2]
}

func snapshotQueries(): Array<String> {
    ["SELECT COUNT(*) FROM word_progress WHERE wrong_count>0 AND strength<75",
     "SELECT COUNT(*) FROM word_progress WHERE favorite=1",
     "SELECT COUNT(*) FROM word_progress WHERE is_new_word=1"]
}

func dailyOffset(a: Array<String>): String {
    let count = num(a[1])
    if (count <= 0) { return "" }
    let start = num(a[0])
    let day = start / 86400000 - (if (start%86400000 < 0) { 1 } else { 0 })
    (day%count).toString()
}

func startStudy(a: Array<String>): Array<String> {
    let mode = match (a[0]) {
        case "today" => "0"
        case "review" => "1"
        case "quick" => "2"
        case "onboarding" => "3"
        case "mistake" => "4"
        case _ => throw IllegalArgumentException("未知学习模式")
    }
    let resume = a[0] == a[1] && num(a[2]) < num(a[3])
    [mode, flag(resume), flag(a[0] == "quick")]
}

// Session quotas and the selection priority share the same plan. A large
// backlog uses the buffered ordering even when the exam preference is set.
func studySources(a: Array<String>): Array<String> {
    let mistakes = num(a[2]) > 0
    [if (mistakes) { "mistakes" } else { "due" }, if (mistakes) { a[2] } else { a[0] },
        flag(num(a[1]) > 0), flag(a[3] == "exam"), flag(num(a[4]) > 100)]
}

func saveArticle(a: Array<String>): Array<String> {
    if (num(a[3]) >= 20) { throw IllegalArgumentException("最多保存 20 篇文章，请先删除一篇再导入") }
    let title = clip(a[0].trim(),80)
    let plan = SqlBatch()
    plan.write("INSERT INTO article(title,body,created_at) VALUES(?,?,?)","ssi",
        [if (title.isEmpty()) { "未命名文章" } else { title },a[1],a[2]])
    plan.result()
}

func settingsWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    plan.write("INSERT OR REPLACE INTO app_meta(key,value) VALUES('user_settings',?)","s",a)
    plan.result()
}

func enrichmentWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    let version = "1_"+a[0]
    if (version == a[1]) { return [] }
    if (a.size == 2) { return [version] }
    let end = 3+num(a[2])*8
    for (i in 3..end : 8) {
        if (a[i].isEmpty()) { continue }
        plan.write("INSERT OR REPLACE INTO word_enrichment(word_id,core_meanings,collocations) VALUES(?,?,?)","iss",a[i..i+3])
        if (!a[i+6].isEmpty()) {
            plan.write("INSERT OR REPLACE INTO word_etymology(word_id,root,prefix,suffix,analysis,family_words) VALUES(?,?,?,?,?,?)",
                "isssss",[a[i],a[i+3],a[i+4],a[i+5],a[i+6],a[i+7]])
        }
    }
    let sql = "INSERT OR REPLACE INTO confusing_words(word_id,paired_word_id,distinction_note) VALUES(?,?,?)"
    for (i in end..a.size : 3) {
        if (a[i].isEmpty() || a[i+1].isEmpty()) { continue }
        plan.write(sql,"iis",a[i..i+3])
        plan.write(sql,"iis",[a[i+1],a[i],a[i+2]])
    }
    plan.marker("lexical_enrichment_version",version)
    plan.result()
}

func restoreBook(a: Array<String>): Array<String> {
    if (!a[0].startsWith("custom_")) { throw IllegalArgumentException("自定义词书编号有误") }
    let plan = SqlBatch()
    plan.write("INSERT INTO word_book(id,name,category,description) VALUES(?,?,?,?)","ssss",a)
    plan.result()
}

// Each row has its origin plus spelling, phonetic, meaning, example and translation.
func restoreDefinitions(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    for (i in 0..a.size : 6) {
        if (a[i] == "builtin" || (a[i] != "custom" && a[i+3].isEmpty())) { continue }
        plan.write("INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,?,?,?,?)",
            "sssss",[lower(a[i+1].trim()),a[i+2],a[i+3],a[i+4],a[i+5]])
    }
    plan.result()
}
