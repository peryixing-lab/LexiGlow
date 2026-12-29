package lexicore

// Keep review and undo column order paired with progressFields in LearningRows.
private let progressColumns = "(word_id,strength,level,next_review_at,last_review_at,review_count,wrong_count," +
    "favorite,is_new_word,hesitation_count,last_response_ms,consecutive_failures,consecutive_known) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)"
private let planColumns = "(date,new_target,review_target,new_done,review_done,estimated_minutes,budget,backlog_count) VALUES(?,?,?,?,?,?,?,?)"

func saveLearningPlan(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    plan.write("INSERT INTO daily_plan" + planColumns +
        " ON CONFLICT(date) DO UPDATE SET new_target=excluded.new_target,review_target=excluded.review_target," +
        "estimated_minutes=excluded.estimated_minutes,budget=excluded.budget,backlog_count=excluded.backlog_count",
        "siiiiisi",a)
    return plan.result()
}

func flagWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    plan.write("INSERT OR IGNORE INTO word_progress(word_id) VALUES(?)","i",[a[0]])
    let column = if (a[1] == "favorite") { "favorite" } else { "is_new_word" }
    plan.write("UPDATE word_progress SET " + column + "=? WHERE word_id=?", "ii",[a[2],a[0]])
    return plan.result()
}

func sessionWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    if (a.size == 1) { plan.write("DELETE FROM review_undo") }
    plan.saveSession(a[0])
    if (a.size == 2) { plan.write("INSERT OR REPLACE INTO review_undo(id,payload) VALUES(1,?)","s",[a[1]]) }
    return plan.result()
}

// Insert the review last so the same connection can read its generated ID.
// ON CONFLICT deliberately preserves the user's independently edited flags.
func recordWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    plan.write("INSERT INTO word_progress" + progressColumns +
        " ON CONFLICT(word_id) DO UPDATE SET strength=excluded.strength,level=excluded.level,next_review_at=excluded.next_review_at," +
        "last_review_at=excluded.last_review_at,review_count=excluded.review_count,wrong_count=excluded.wrong_count," +
        "hesitation_count=excluded.hesitation_count,last_response_ms=excluded.last_response_ms," +
        "consecutive_failures=excluded.consecutive_failures,consecutive_known=excluded.consecutive_known",
        "iiiiiiiiiiiii", a[0..13])
    let effect = answerEffects(num(a[13]),num(a[1]),num(a[16]),num(a[17]))
    plan.write("INSERT INTO review_record(word_id,result,review_at,response_ms,previous_level,next_level,previous_strength,next_strength,item_type) VALUES(?,?,?,?,?,?,?,?,?)",
        "iiiiiiiis", [a[0],a[16],a[18],effect[3].toString(),a[14],a[2],a[15],a[1],if (effect[0] == 1) { "new" } else { "review" }])
    return plan.result()
}

func summaryWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    let effect = answerEffects(num(a[13]),num(a[1]),num(a[16]),num(a[17]))
    if (effect[4] == 1) {
        plan.write("INSERT OR IGNORE INTO mastered_word(word_id,first_mastered_at) VALUES(?,?)","ii",[a[0],a[18]])
    }
    let counter = if (effect[0] == 1) { "new_done" } else { "review_done" }
    plan.write("UPDATE daily_plan SET " + counter + "=" + counter + "+1 WHERE date=?", "s",[a[19]])
    plan.write("INSERT INTO daily_summary(date,new_count,review_count,known_count,total_count,duration_ms) VALUES(?,?,?,?,1,?) " +
        "ON CONFLICT(date) DO UPDATE SET new_count=new_count+excluded.new_count,review_count=review_count+excluded.review_count," +
        "known_count=known_count+excluded.known_count,total_count=total_count+1,duration_ms=duration_ms+excluded.duration_ms",
        "siiii",[a[19],effect[0].toString(),effect[1].toString(),effect[2].toString(),effect[3].toString()])
    // Read the updated counts directly in the answer transaction. An
    // existing award keeps its original reason, and a review win takes
    // priority if both thresholds are reached by the same answer.
    plan.write("INSERT OR IGNORE INTO daily_glow(date,earned_on,reason) " +
        "SELECT ?,s.date,CASE WHEN p.review_target>0 AND p.review_done>=p.review_target " +
        "THEN 'review_complete' ELSE 'extra_five_new' END " +
        "FROM daily_summary s JOIN daily_plan p ON p.date=s.date WHERE s.date=? " +
        "AND NOT EXISTS(SELECT 1 FROM daily_summary WHERE date=? AND total_count>0) " +
        "AND ((p.review_target>0 AND p.review_done>=p.review_target) OR s.new_count>=?)",
        "sssi",[a[20],a[19],a[20],a[21]])
    return plan.result()
}

// [recordId, wordId, date, glowDate, mastered, savedSession, progress(13),
// plan(8), day(6), glow(3)]. Empty sections represent absent original rows.
func undoWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    plan.write("DELETE FROM review_record WHERE id=? AND word_id=?","ii",a[0..2])
    if (!a[6].isEmpty()) {
        plan.write("INSERT OR REPLACE INTO word_progress" + progressColumns, "iiiiiiiiiiiii",a[6..19])
    } else { plan.write("DELETE FROM word_progress WHERE word_id=?","i",[a[1]]) }
    plan.write("DELETE FROM daily_plan WHERE date=?","s",[a[2]])
    if (!a[19].isEmpty()) { plan.write("INSERT INTO daily_plan" + planColumns, "siiiiisi",a[19..27]) }
    plan.write("DELETE FROM daily_summary WHERE date=?","s",[a[2]])
    if (!a[27].isEmpty()) {
        plan.write("INSERT INTO daily_summary(date,new_count,review_count,known_count,total_count,duration_ms) VALUES(?,?,?,?,?,?)",
            "siiiii", a[27..33])
    }
    if (a[4] == "0") { plan.write("DELETE FROM mastered_word WHERE word_id=?","i",[a[1]]) }
    plan.write("DELETE FROM daily_glow WHERE date=?","s",[a[3]])
    if (!a[33].isEmpty()) {
        plan.write("INSERT INTO daily_glow(date,earned_on,reason) VALUES(?,?,?)","sss",a[33..36])
    }
    if (a[5].isEmpty()) { plan.write("DELETE FROM study_session") } else { plan.saveSession(a[5]) }
    plan.write("DELETE FROM review_undo")
    return plan.result()
}

func restoreWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    if (a.isEmpty()) {
        for (table in ["review_undo","study_session","review_record","word_progress","mastered_word",
                "daily_plan","daily_summary","practice_result","daily_glow"]) {
            plan.write("DELETE FROM " + table)
        }
        plan.write("DELETE FROM word_book_item WHERE book_id IN(SELECT id FROM word_book WHERE category='custom')")
        plan.write("DELETE FROM word_book WHERE category='custom'")
    } else {
        plan.saveSession(a[0])
        plan.write("INSERT OR REPLACE INTO app_meta(key,value) VALUES('user_settings',?)","s",[a[1]])
        plan.write("INSERT OR REPLACE INTO app_meta(key,value) VALUES('learning_semantics_version','2')")
        plan.write("INSERT OR REPLACE INTO app_meta(key,value) VALUES('adaptive_metrics_version','1')")
    }
    return plan.result()
}

func removeArticle(a: Array<String>): Array<String> {
    if (num(a[0]) <= 0) { throw IllegalArgumentException("文章编号无效") }
    let plan = SqlBatch()
    for (table in ["sentence_memory","pending_word"]) {
        plan.write("UPDATE " + table + " SET article_id=0, paragraph_key=paragraph_key || ? WHERE article_id=?",
            "si",["@deleted:"+a[0],a[0]])
    }
    plan.write("DELETE FROM reading_progress WHERE article_id=?","i",a)
    plan.write("DELETE FROM article WHERE id=?","i",a)
    return plan.result()
}
