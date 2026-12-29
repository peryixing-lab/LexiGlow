package lexicore

import std.collection.*

private let memoryInsert = "INSERT INTO sentence_memory(id,word_id,article_id,article_title,paragraph_key,sentence,note,created_at,target_text,target_start,recall_enabled)"
private let recallColumns = "sentence_recall_attempt(id,sentence_id,correct,hinted,duration_ms,recorded_at) VALUES(?,?,?,?,?,?)"
private let draftInsert = "INSERT INTO pending_word VALUES(?,?,?,?,?,?,?,?,?)"

func detachedSource(a: Array<String>): Array<String> {
    if (num(a[0]) > 0 && a[2] == "0") { return ["0",a[1]+"@deleted:"+a[0]] }
    [a[0],a[1]]
}

func experienceWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    let args = a[1..]
    match (a[0]) {
        case "attempt" =>
            plan.write("INSERT OR IGNORE INTO practice_attempt(id,word_id,mode,correct,hinted,duration_ms,recorded_at) VALUES(?,?,?,?,?,?,?)","sisiiii",args)
        case "memory" =>
            if (num(a[12]) >= 100) { throw IllegalArgumentException("这个词已收藏 100 条原句，请先整理后再保存") }
            if (num(a[13]) >= 5000) { throw IllegalArgumentException("已收藏 5000 条原句，请先整理后再保存") }
            plan.write(memoryInsert + " VALUES(?,?,?,?,?,?,?,?,?,?,?)", "siissssisii", a[1..12])
        case "updateMemory" =>
            plan.write("UPDATE sentence_memory SET note=?,target_text=?,target_start=?,recall_enabled=? WHERE id=?",
                "ssiis", a[1..6])
            if (a[2] != a[6] || a[3] != a[7]) {
                plan.write("DELETE FROM sentence_recall_attempt WHERE sentence_id=?", "s", [a[5]])
            }
        case "removeMemory" => plan.write("DELETE FROM sentence_memory WHERE id=?", "s",args)
        case "recall" =>
            if (!validTarget(a[7],a[8],a[9])) {
                throw IllegalArgumentException("原句已删除或目标词已改变，请返回后重新选择")
            }
            if (!a[10].isEmpty() && (a[10] != a[8] || a[11] != a[9])) {
                throw IllegalArgumentException("回忆目标已改变，请返回后重新选择原句")
            }
            plan.write("INSERT OR IGNORE INTO " + recallColumns, "ssiiii", a[1..7])
        case "position" =>
            plan.write("INSERT INTO reading_progress VALUES(?,?,0,'[]',?) ON CONFLICT(article_id) DO UPDATE SET paragraph_index=excluded.paragraph_index,updated_at=excluded.updated_at", "iii",args)
        case "reading" =>
            plan.write("INSERT INTO reading_progress(article_id,paragraph_index,completed,answers,updated_at) VALUES(?,?,?,?,?) ON CONFLICT(article_id) DO UPDATE SET completed=excluded.completed,answers=excluded.answers,updated_at=excluded.updated_at", "iiisi",args)
        case "draft" =>
            if (num(a[10]) >= 500) { throw IllegalArgumentException("待补充词已达 500 条，请先在我的原句中整理") }
            plan.write(draftInsert, "sssisssii", a[1..10])
        case "removeDraft" => plan.write("DELETE FROM pending_word WHERE id=?", "s",args)
        case "define" =>
            plan.write("INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,'',?,'','')","ss",args)
        case "complete" =>
            if (num(a[10]) <= 0) { throw IllegalArgumentException("单词未能保存，请重试") }
            if (num(a[11]) >= 5000 || num(a[12]) >= 100) { throw IllegalArgumentException("原句收藏已达上限，请先整理后再补充") }
            plan.write(memoryInsert + " VALUES(?,?,?,?,?,?,?,?,?,?,1) ON CONFLICT(word_id,article_id,paragraph_key,sentence) DO UPDATE SET target_text=excluded.target_text,target_start=excluded.target_start",
                "siissssisi", ["pending_"+a[1],a[10],a[4],a[5],a[6],a[3],"",a[9],a[7],a[8]])
            plan.write("DELETE FROM pending_word WHERE id=?", "s",[a[1]])
        case "practice" =>
            plan.write("INSERT INTO practice_result(mode,correct_count,total_count,duration_ms,practiced_at) VALUES(?,?,?,?,?)","siiii",args)
        case "glow" =>
            if (!a[3].isEmpty()) { plan.write("INSERT OR IGNORE INTO daily_glow(date,earned_on,reason) VALUES(?,?,?)","sss",args) }
        case "clearUndo" => plan.write("DELETE FROM review_undo")
        case _ => throw IllegalArgumentException("学习记录操作无效")
    }
    plan.result()
}

// Backups before v4 do not own the local reading tables. V4 replaces
// articles but must keep local drafts detached from any reused article IDs.
func restoreSteps(version: Int64): Array<String> {
    let steps = ArrayList<String>(["clearAttempts","attempt"])
    if (version >= 4) {
        steps.add(all: ["clearReading","article","memory","reading"])
        if (version >= 5) { steps.add("recall") }
        steps.add("pending")
    }
    steps.toArray()
}

func experienceRestore(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    func rows(sql: String, signature: String): Unit {
        if ((a.size-1)%signature.size != 0) { throw IllegalArgumentException("恢复记录字段不完整") }
        for (i in 1..a.size : signature.size) {
            if ((a[0] == "attempt" || a[0] == "memory") && a[i+1].isEmpty()) { continue }
            plan.write(sql,signature,a[i..i+signature.size])
        }
    }
    match (a[0]) {
        case "clearAttempts" =>
            plan.write("DELETE FROM sentence_recall_attempt")
            plan.write("DELETE FROM practice_attempt")
        case "clearReading" =>
            plan.write("DELETE FROM sentence_memory")
            plan.write("DELETE FROM reading_progress")
            plan.write("DELETE FROM article")
        case "attempt" => rows("INSERT INTO practice_attempt VALUES(?,?,?,?,?,?,?)","sisiiii")
        case "article" => rows("INSERT INTO article(id,title,body,created_at) VALUES(?,?,?,?)","issi")
        case "memory" => rows(memoryInsert + " VALUES(?,?,?,?,?,?,?,?,?,?,?)","siissssisii")
        case "reading" => rows("INSERT INTO reading_progress VALUES(?,?,?,?,?)","iiisi")
        case "recall" => rows("INSERT INTO " + recallColumns,"ssiiii")
        case "pending" =>
            if (a.size < 2) { throw IllegalArgumentException("备份版本无效") }
            let version = num(a[1])
            if (version >= 5) {
                plan.write("DELETE FROM pending_word")
                rowsForDrafts(plan,a[2..])
            } else if (version >= 4) {
                plan.write("UPDATE pending_word SET paragraph_key=paragraph_key || '@restored:' || article_id,article_id=0 WHERE article_id>0")
            }
        case _ => throw IllegalArgumentException("恢复步骤无效")
    }
    plan.result()
}

private func rowsForDrafts(plan: SqlBatch, drafts: Array<String>): Unit {
    if (drafts.size%9 != 0) { throw IllegalArgumentException("待补充词字段无效") }
    for (i in 0..drafts.size : 9) { plan.write(draftInsert,"sssisssii",drafts[i..i+9]) }
}
