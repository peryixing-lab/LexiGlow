package lexicore

import std.collection.*
import std.convert.*

func migrationSource(a: Array<String>): Array<String> {
    let adaptive = a[0] == "adaptive"
    let marker = if (adaptive) { "adaptive_metrics_version" } else { "learning_semantics_version" }
    if (a.size == 1) { return ["SELECT value FROM app_meta WHERE key='" + marker + "'"] }
    if (if (adaptive) { a[1] == "1" } else { (Float64.tryParse(a[1]) ?? 0.0) >= 2.0 }) { return [] }
    // Group by word but preserve the original chronological ID order inside each group.
    return ["SELECT r.word_id,r.id,r.result,r.response_ms,r.previous_strength,r.next_strength,r.review_at," +
        "p.review_count,p.strength FROM review_record r JOIN word_progress p ON r.word_id=p.word_id " +
        "ORDER BY r.word_id,r.id"]
}

func finishMigration(mode: String): Array<String> {
    let plan = SqlBatch()
    if (mode == "adaptive") {
        plan.marker("adaptive_metrics_version","1")
    } else {
        plan.write("UPDATE daily_summary SET total_count=new_count+review_count")
        plan.marker("learning_semantics_version","2")
    }
    return plan.result()
}

// Carries at most one unfinished history across cursor pages. Corrections
// remain provisional until the entire chain agrees with saved progress.
private class Replay {
    var word = ""
    var seen: Int64 = 0
    var last: Int64 = 0
    var strength: Int64 = 0
    var mastered = ""
    var valid = true
    var failures: Int64 = 0
    var successes: Int64 = 0
    var response: Int64 = 0
    var hesitations: Int64 = 0
    var expected: Int64 = 0
    var saved: Int64 = 0
    let changes = SqlBatch()

    init() {}
    init(a: Array<String>) {
        word = a[2]
        seen = num(a[3])
        last = num(a[4])
        strength = num(a[5])
        mastered = a[6]
        valid = a[7] == "1"
        failures = num(a[8])
        successes = num(a[9])
        response = num(a[10])
        hesitations = num(a[11])
        expected = num(a[12])
        saved = num(a[13])
    }

    func state(): Array<String> {
        [word,seen.toString(),last.toString(),strength.toString(),mastered,flag(valid),failures.toString(),
            successes.toString(),response.toString(),hesitations.toString(),expected.toString(),saved.toString()]
    }

    func observe(row: Array<String>, adaptive: Bool): Unit {
        word = row[0]
        let result = num(row[2])
        response = max(0,num(row[3]))
        if (adaptive) {
            if (result == 2) { successes++; failures = 0 } else { successes = 0; failures++ }
            if (response > 3500 || failures >= 2) { hesitations++ }
            return
        }
        if (!valid) { return }
        let before = num(row[4])
        let after = num(row[5])
        expected = num(row[7])
        saved = num(row[8])
        seen++
        if (before != last || result < 0 || result > 2 || after < 0 || after > 100) {
            valid = false
            return
        }
        let choice = match (result) { case 0 => Forget; case 1 => Fuzzy; case _ => Know }
        let planned = strengthAfter(before,choice,false)
        let legacy = match (choice) {
            case Know => max(50,planned)
            case Fuzzy => max(25,planned)
            case Forget => planned
        }
        // A slow +8 response belongs to the new scheduler. Do not rewrite it as +12.
        if ((after != planned && after != legacy) ||
            (result == 2 && response > 4000 && after == min(100,before+8))) {
            valid = false
            return
        }
        last = after
        let next = strengthAfter(strength,choice,false)
        if (strength != before || next != after) {
            changes.write("UPDATE review_record SET previous_strength=?,next_strength=? WHERE id=?",
                "iii", [strength.toString(), next.toString(), row[1]])
        }
        strength = next
        if (next >= 75 && mastered.isEmpty()) { mastered = row[6] }
    }

    func emit(out: ArrayList<String>, adaptive: Bool, complete: Bool): Unit {
        if (word.isEmpty()) { return }
        if (!adaptive && (!valid || (complete && (seen != expected || last != saved)))) {
            out.add("drop"); out.add("0")
            return
        }
        if (complete && adaptive) {
            changes.write("UPDATE word_progress SET hesitation_count=?,last_response_ms=?,consecutive_failures=?,consecutive_known=? WHERE word_id=?",
                "iiiii",[hesitations.toString(),response.toString(),failures.toString(),successes.toString(),word])
        } else if (complete) {
            if (strength != saved) {
                changes.write("UPDATE word_progress SET strength=? WHERE word_id=?", "ii", [strength.toString(),word])
            }
            if (mastered.isEmpty()) {
                changes.write("DELETE FROM mastered_word WHERE word_id=?","i",[word])
            } else {
                changes.write("INSERT INTO mastered_word(word_id,first_mastered_at) VALUES(?,?) ON CONFLICT(word_id) DO UPDATE SET first_mastered_at=excluded.first_mastered_at",
                    "ii",[word,mastered])
            }
        }
        let batch = changes.result()
        out.add(if (complete) { "accept" } else { "hold" })
        out.add(batch.size.toString())
        out.add(all: batch)
    }
}

func replayHistory(a: Array<String>): Array<String> {
    let adaptive = a[0] == "adaptive"
    let finish = a[1] == "finish"
    var replay = if (a[2].isEmpty()) { Replay() } else { Replay(a) }
    let output = ArrayList<String>()
    for (i in 14..a.size : 9) {
        if (replay.word != a[i]) {
            replay.emit(output,adaptive,true)
            replay = Replay()
        }
        replay.observe(a[i..i+9],adaptive)
    }
    replay.emit(output,adaptive,finish)
    let result = ArrayList<String>(replay.state())
    result.add(all: output.toArray())
    return result.toArray()
}
