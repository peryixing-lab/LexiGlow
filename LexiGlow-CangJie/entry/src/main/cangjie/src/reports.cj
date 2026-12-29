package lexicore

import std.collection.*
import std.sort.*

// Read all four strength buckets from one scan and use the same snapshot for
// the first-mastery count. Week boundaries come from the local device calendar.
private let progressSummary = "SELECT COUNT(*),COUNT(CASE WHEN strength>=75 THEN 1 END)," +
    "(SELECT COUNT(*) FROM mastered_word WHERE first_mastered_at>=? AND first_mastered_at<=?)," +
    "COUNT(CASE WHEN strength>=0 AND strength<25 THEN 1 END)," +
    "COUNT(CASE WHEN strength>=25 AND strength<50 THEN 1 END)," +
    "COUNT(CASE WHEN strength>=50 AND strength<75 THEN 1 END)," +
    "COUNT(CASE WHEN strength>=75 AND strength<101 THEN 1 END) FROM word_progress WHERE review_count>0"

// A single cursor serves the statistics snapshot. The streak follows only
// consecutive active dates via the primary key. A glow is a display marker,
// never an activity. The calendar always has 28 rows, even on first launch.
private let analyticsSql =
    "WITH RECURSIVE bounds(today,monday) AS (VALUES(?,?)), " +
    "calendar(d,n) AS (SELECT today,1 FROM bounds UNION ALL " +
    "SELECT date(d,'-1 day'),n+1 FROM calendar WHERE n<28), " +
    "chain(d) AS (SELECT CASE WHEN EXISTS(SELECT 1 FROM daily_summary WHERE date=today AND total_count>0) " +
    "THEN today ELSE date(today,'-1 day') END FROM bounds UNION ALL " +
    "SELECT date(c.d,'-1 day') FROM chain c JOIN daily_summary s ON s.date=c.d WHERE s.total_count>0), " +
    "weekly AS (SELECT total(s.known_count) AS k,total(s.review_count) AS r FROM bounds b " +
    "JOIN daily_summary s ON s.date BETWEEN b.monday AND b.today), " +
    "totals AS (" + progressSummary + ") " +
    "SELECT 0 AS section,'' AS stamp,t.*,CASE WHEN w.r>0 THEN CAST(w.k/w.r*100+0.5 AS INTEGER) ELSE 0 END," +
    "(SELECT count(*)-1 FROM chain) FROM totals t CROSS JOIN weekly w " +
    "UNION ALL SELECT 1,c.d,coalesce(s.new_count,0),coalesce(s.review_count,0),coalesce(s.known_count,0)," +
    "coalesce(s.total_count,0),coalesce(s.duration_ms,0),g.date IS NOT NULL,0,0,0 " +
    "FROM calendar c LEFT JOIN daily_summary s ON s.date=c.d LEFT JOIN daily_glow g ON g.date=c.d " +
    "UNION ALL SELECT 2,date,0,0,0,0,0,0,0,0,0 FROM daily_glow ORDER BY section,stamp"

// Project the compact dictionary from persisted references and the in-memory
// session. UNION removes duplicates including words shared by several books.
private func backupDictionary(query: SqlBatch, ids: Array<String>): Unit {
    let session = if (ids.isEmpty()) { "" } else {
        " UNION SELECT id FROM word WHERE id IN (" + String.join(Array<String>(ids.size, repeat: "?"), delimiter: ",") + ")"
    }
    query.write("WITH referenced(id) AS (SELECT word_id FROM word_progress UNION SELECT word_id FROM review_record " +
        "UNION SELECT word_id FROM mastered_word UNION SELECT word_id FROM practice_attempt UNION SELECT word_id FROM sentence_memory " +
        "UNION SELECT i.word_id FROM word_book_item i JOIN word_book b ON b.id=i.book_id WHERE b.category='custom'" +
        session + ") SELECT w.*, w.id NOT IN (SELECT i.word_id FROM word_book_item i JOIN word_book b " +
        "ON i.book_id=b.id WHERE b.category<>'custom') AS include_body FROM referenced r JOIN word w ON r.id=w.id ORDER BY w.id",
        String.join(Array<String>(ids.size, repeat: "i")), ids)
}

// One indexed top-five lookup per requested position, not a window over
// every historical row. CROSS JOIN keeps the tiny VALUES table outermost.
// The position preserves session order and repeated words, even on tied dates.
private func sessionHistory(query: SqlBatch, ids: Array<String>): Unit {
    let slots = Array<String>(ids.size, { i => "(" + i.toString() + ",?)" })
    query.write("WITH requested(pos,wid) AS (VALUES " + String.join(slots, delimiter: ",") +
        ") SELECT r.* FROM requested q CROSS JOIN review_record r WHERE r.id IN " +
        "(SELECT id FROM review_record WHERE word_id=q.wid ORDER BY review_at DESC,id DESC LIMIT 5) " +
        "ORDER BY q.pos,r.review_at DESC,r.id DESC", String.join(Array<String>(ids.size, repeat: "i")), ids)
}

func reportQuery(a: Array<String>): Array<String> {
    let query = SqlBatch()
    match (a[0]) {
        case "analytics" =>
            query.write(analyticsSql,"ssii",[validateDate(a[1]),validateDate(a[2]),a[3],a[4]])
        case "summary" => query.write(progressSummary, "ii", a[1..])
        case "books" => query.write("SELECT b.*, COUNT(i.word_id) AS total_count, SUM(CASE WHEN p.review_count>0 THEN 1 ELSE 0 END) AS learned_count FROM word_book b LEFT JOIN word_book_item i ON b.id=i.book_id LEFT JOIN word_progress p ON i.word_id=p.word_id GROUP BY b.id ORDER BY b.rowid")
        case "due" => query.write("SELECT COUNT(*) FROM word_progress WHERE review_count>0 AND next_review_at<=?", "i", a[1..])
        case "days" => query.write("SELECT * FROM daily_summary WHERE date>=? ORDER BY date ASC", "s", a[1..])
        case "glow" => query.write("SELECT * FROM daily_glow ORDER BY date")
        case "sessionHistory" => sessionHistory(query,a[1..])
        case "history" => query.write("SELECT * FROM review_record WHERE word_id=? ORDER BY review_at DESC,id DESC LIMIT 5", "i", a[1..])
        case "mistakes" => query.write("SELECT w.*,p.wrong_count,p.last_review_at,p.strength FROM word w JOIN word_progress p ON w.id=p.word_id WHERE p.wrong_count>0 AND p.strength<75 ORDER BY p.wrong_count DESC,p.last_review_at DESC,w.id LIMIT ? OFFSET ?",
            "ii",[pageLimit(a[1],1,50,50),pageLimit(a[2],0,9007199254740991,0)])
        case "constellation" => query.write("SELECT w.*,p.strength,p.next_review_at,COALESCE(e.root,'') AS family_key,COALESCE(f.first_learned_at,0) AS first_learned_at FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_etymology e ON w.id=e.word_id LEFT JOIN (SELECT word_id,MIN(review_at) AS first_learned_at FROM review_record GROUP BY word_id) f ON w.id=f.word_id WHERE p.review_count>0 ORDER BY p.last_review_at DESC,w.id LIMIT ?",
            "i",[pageLimit(a[1],1,120,120)])
        case "practice" => query.write("SELECT * FROM practice_result ORDER BY practiced_at DESC,id DESC LIMIT ?",
            "i",[pageLimit(a[1],1,100000,10)])
        case "yesterday" => query.write("SELECT total_count FROM daily_summary WHERE date=?", "s", a[1..])
        case "today" => query.write("SELECT s.new_count,p.review_done,p.review_target FROM daily_summary s JOIN daily_plan p ON s.date=p.date WHERE s.date=?", "s", a[1..])
        case "mastered" => query.write("SELECT word_id,first_mastered_at FROM mastered_word ORDER BY word_id")
        case "words" => query.write("SELECT * FROM word ORDER BY id")
        case "extraWords" => query.write("SELECT w.* FROM word w WHERE w.id NOT IN(SELECT i.word_id FROM word_book_item i JOIN word_book b ON i.book_id=b.id WHERE b.category<>'custom') ORDER BY w.id")
        case "progress" => query.write("SELECT * FROM word_progress ORDER BY word_id")
        case "backupDictionary" => backupDictionary(query,a[1..])
        case "records" => query.write("SELECT * FROM review_record ORDER BY id")
        case "plans" => query.write("SELECT * FROM daily_plan ORDER BY date")
        case _ => throw IllegalArgumentException("统计项目无效")
    }
    query.result()
}

// Merge per-page counts. Empty keys represent words without a valid first
// learning time, and sort after every dated group.
func learnedGroups(a: Array<String>): Array<String> {
    let totals = HashMap<String,Int64>()
    let end = 1 + 2*num(a[0])
    for (i in 1..end : 2) { totals[a[i]] = num(a[i+1]) }
    for (i in end..a.size) { totals[a[i]] = (totals.get(a[i]) ?? 0) + 1 }
    let dates = totals.keys().toArray()
    sort(dates, by: { x,y => y.compare(x) })
    let result = ArrayList<String>()
    for (date in dates) {
        result.add(date)
        result.add(totals[date].toString())
    }
    result.toArray()
}
