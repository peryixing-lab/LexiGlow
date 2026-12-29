package lexicore

import std.convert.*
import std.collection.*
import std.unicode.*

private let scoped = "w.id,COALESCE(i.override_word,w.word) AS word,COALESCE(i.override_phonetic,w.phonetic) AS phonetic," +
    "COALESCE(i.override_meaning,w.meaning) AS meaning,COALESCE(i.override_example,w.example) AS example," +
    "COALESCE(i.override_translation,w.translation) AS translation,COALESCE(i.book_id,'') AS source_book_id"
private let bookFrom = " FROM word w JOIN word_book_item i ON w.id=i.word_id"
private let progressFrom = " FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=?"
private let unseenFrom = " FROM word w LEFT JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=?" +
    " WHERE COALESCE(p.review_count,0)=0 AND (p.is_new_word=1 OR i.word_id IS NOT NULL)"
private let firstLearning = " LEFT JOIN (SELECT word_id,MIN(review_at) AS first_learned_at FROM review_record WHERE item_type='new' GROUP BY word_id) f ON w.id=f.word_id"
private let progressWords = "SELECT " + scoped + progressFrom
private let learnedWords = progressWords + " WHERE p.review_count>0"
private let bookWords = "SELECT " + scoped + bookFrom + " WHERE i.book_id=?"

func pageLimit(value: String, low: Int64, high: Int64, fallback: Int64): String {
    if (value == "NaN" || value == "Infinity" || value == "-Infinity") { return fallback.toString() }
    Int64(max(Float64(low), min(Float64(high), Float64.parse(value)))).toString()
}

// Word prefix and meaning substring. Bind the literal query after escaping
// LIKE metacharacters, including a literal escape character itself.
private func searchWords(a: Array<String>): Array<String> {
    let learned = a[0] == "learned"
    let inBook = !a[1].isEmpty()
    let args = ArrayList<String>()
    var types = ""
    var sql = ""
    if (learned) {
        sql = "SELECT " + scoped + ",CASE WHEN f.first_learned_at>0 AND f.first_learned_at<=8640000000000000 THEN f.first_learned_at ELSE 0 END AS first_learned_at,p.strength" +
            progressFrom + firstLearning + " WHERE p.review_count>0"
        args.add(a[1])
        types = "s"
        if (a[5].isEmpty()) {
            sql += " AND (f.first_learned_at IS NULL OR f.first_learned_at<=0 OR f.first_learned_at>8640000000000000)"
        } else {
            if (a.size != 8) { throw IllegalArgumentException("请选择有效的学习日期") }
            sql += " AND f.first_learned_at>0 AND f.first_learned_at<=8640000000000000 AND f.first_learned_at>=? AND f.first_learned_at<?"
            types += "ii"
            args.add(all: a[6..8])
        }
    } else {
        if (inBook) {
            sql = "SELECT " + scoped + bookFrom + " LEFT JOIN word_progress p ON w.id=p.word_id WHERE i.book_id=?"
            types = "s"
            args.add(a[1])
        } else {
            sql = "SELECT w.* FROM word w LEFT JOIN word_progress p ON w.id=p.word_id WHERE 1=1"
        }
        if (a[4] == "favorites") { sql += " AND p.favorite=1" }
        if (a[4] == "new") { sql += " AND p.is_new_word=1" }
    }
    let query = a[2].trim()
    if (!query.isEmpty()) {
        let key = query.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
        sql += if (inBook || learned) {
            " AND (COALESCE(i.override_word,w.word) LIKE ? ESCAPE '\\' OR COALESCE(i.override_meaning,w.meaning) LIKE ? ESCAPE '\\')"
        } else { " AND (w.word LIKE ? ESCAPE '\\' OR w.meaning LIKE ? ESCAPE '\\')" }
        args.add(key + "%")
        args.add("%" + key + "%")
        types += "ss"
    }
    if (learned) {
        sql += " ORDER BY first_learned_at DESC,w.id DESC LIMIT ? OFFSET ?"
        args.add(pageLimit(a[3],1,100,50))
        args.add(pageLimit(a[4],0,9007199254740991,0))
        types += "ii"
    } else {
        sql += " ORDER BY w.word COLLATE NOCASE,w.id LIMIT ?"
        args.add(pageLimit(a[3],1,50000,50000))
        types += "i"
    }
    let plan = SqlBatch()
    plan.write(sql,types,args.toArray())
    plan.result()
}

func wordQuery(a: Array<String>): Array<String> {
    let book = a[1]
    let plan = SqlBatch()
    match (a[0]) {
        case "search" | "learned" => return searchWords(a)
        case "dates" => plan.write("SELECT COALESCE(f.first_learned_at,0) AS first_learned_at FROM word w JOIN word_progress p ON w.id=p.word_id" +
            firstLearning + " WHERE p.review_count>0")
        case "available" => plan.write("SELECT COUNT(*)" + unseenFrom,"s",[book])
        case "unlearned" =>
            if (num(a[2]) <= 0) { return [] }
            plan.write("SELECT " + scoped + unseenFrom + " ORDER BY COALESCE(p.is_new_word,0) DESC,COALESCE(i.order_index,0) ASC,w.id LIMIT ?", "si",[book,a[2]])
        case "due" =>
            if (num(a[2]) <= 0) { return [] }
            let order = if (a[5] == "1") { "p.strength ASC,p.consecutive_failures DESC,p.next_review_at ASC" }
                else if (a[4] == "1") { "p.wrong_count DESC,p.strength ASC,p.next_review_at ASC" }
                else { "p.consecutive_failures DESC,p.next_review_at ASC,p.strength ASC" }
            plan.write(learnedWords + " AND p.next_review_at<=? ORDER BY " + order + " LIMIT ?", "sii",[book,a[3],a[2]])
        case "daily" => plan.write(bookWords + " ORDER BY i.order_index LIMIT 1 OFFSET ?", "si", [book,a[2]])
        case "single" => plan.write(bookWords + " AND i.word_id=?", "si",[book,a[2]])
        case "backup" => plan.write(bookWords + " ORDER BY i.order_index,w.id", "s",[book])
        case "challenge" => plan.write(learnedWords + " AND LENGTH(TRIM(COALESCE(i.override_meaning,w.meaning)))>0 ORDER BY RANDOM() LIMIT ?",
            "si",[book,pageLimit(a[2],1,1000,10)])
        case "night" => plan.write(progressWords + " JOIN (SELECT word_id,COUNT(*) AS misses FROM review_record WHERE review_at>=? AND review_at<? AND result IN(0,1) GROUP BY word_id) r ON w.id=r.word_id WHERE p.review_count>0 ORDER BY r.misses DESC,p.strength ASC,p.last_review_at DESC LIMIT ?",
            "siii",[book,a[3],a[4],pageLimit(a[2],1,5,5)])
        case "audio" => plan.write(learnedWords + " ORDER BY CASE WHEN p.next_review_at<=? THEN 0 ELSE 1 END,p.consecutive_failures DESC,p.strength ASC,p.next_review_at ASC LIMIT ?",
            "sii",[book,a[3],pageLimit(a[2],1,120,30)])
        case "spelling" => plan.write(learnedWords + " AND LENGTH(w.word) BETWEEN 3 AND 24 AND w.word NOT GLOB '*[^a-zA-Z]*' ORDER BY CASE WHEN p.strength>=75 THEN 0 ELSE 1 END,RANDOM() LIMIT ?",
            "si",[book,pageLimit(a[2],1,20,5)])
        case _ => throw IllegalArgumentException("查询词条的方式无效")
    }
    plan.result()
}
