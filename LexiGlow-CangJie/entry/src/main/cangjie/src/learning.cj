package lexicore

import std.collection.*
import std.convert.*
import std.unicode.*

private let calendarKey = utfRe(#"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#)
private let monthLengths: Array<Int64> = [31,28,31,30,31,30,31,31,30,31,30,31]
private func monthLength(y: Int64, m: Int64): Int64 {
    if (m == 2 && y%4 == 0 && (y%100 != 0 || y%400 == 0)) { return 29 }
    return monthLengths[m-1]
}

func validateDate(date: String): String {
    if (calendarKey.find(date).isSome()) {
        let month = num(date[5..7])
        let day = num(date[8..])
        if (month >= 1 && month <= 12 && day >= 1 && day <= monthLength(num(date[0..4]), month)) { return date }
    }
    throw IllegalArgumentException("备份日期格式不正确")
}

private func previousDay(s: String): String {
    var year = num(s[0..4])
    var month = num(s[5..7])
    var day = num(s[8..])-1
    if (day == 0) {
        month--
        if (month == 0) { year--; month = 12 }
        day = monthLength(year, month)
    }
    let pad = { n: Int64 => if (n < 10) { "0" + n.toString() } else { n.toString() } }
    return year.toString() + "-" + pad(month) + "-" + pad(day)
}

// The host supplies local day keys. Streaks use calendar days, never a fixed
// 24-hour subtraction, and glow markers alone do not count as reviews.
func statistics(a: Array<String>): Array<String> {
    let today = validateDate(a[0])
    let start = 3 + num(a[2])
    let glowing = HashSet<String>(a[3..start])
    let saved = HashMap<String, Int64>()
    let active = HashSet<String>()
    var known: Int64 = 0
    var reviews: Int64 = 0
    for (i in start..a.size : 4) {
        saved[a[i]] = (i-start)/4
        if (num(a[i+3]) > 0) { active.add(a[i]) }
        if (a[i] >= a[1] && a[i] <= today) {
            known += num(a[i+1])
            reviews += num(a[i+2])
        }
    }
    let rate = if (reviews > 0) { Int64(Float64(known)/Float64(reviews)*100.0+0.5) } else { 0 }
    var day = if (active.contains(today)) { today } else { previousDay(today) }
    var streak: Int64 = 0
    while (active.contains(day)) { streak++; day = previousDay(day) }
    let result = Array<String>(2+28*3, repeat: "")
    result[0] = rate.toString()
    result[1] = streak.toString()
    day = today
    for (i in 0..28) {
        let k = 2+(27-i)*3
        result[k] = day
        result[k+1] = (saved.get(day) ?? -1).toString()
        result[k+2] = flag(glowing.contains(day))
        day = previousDay(day)
    }
    return result
}

func glowReason(a: Array<String>): String {
    if (num(a[2]) > 0 && num(a[1]) >= num(a[2])) { return "review_complete" }
    if (num(a[0]) >= num(a[3])) { return "extra_five_new" }
    return ""
}

func masteredBeforeV3(a: Array<String>): Array<String> {
    let seen = HashSet<String>()
    let result = ArrayList<String>()
    for (i in 0..a.size : 3) {
        if (num(a[i+1]) >= 75 && seen.add(a[i])) { result.add(a[i]); result.add(a[i+2]) }
    }
    return result.toArray()
}

func practiceDuration(a: Array<String>): String {
    let correct = Int64.tryParse(a[1]) ?? -1
    let total = Int64.tryParse(a[2]) ?? -1
    let duration = Float64.parse(a[3])
    if (!["spelling","meaning","recall","dictation","cloze","mistake"].contains(a[0]) ||
        total < 1 || total > 50 || correct < 0 || correct > total || duration < 0.0) {
        throw IllegalArgumentException("练习结果格式不正确")
    }
    return Int64(min(3600000.0, duration)).toString()
}

func settingsValues(a: Array<String>): Array<String> {
    let goal = Float64.parse(a[1])
    let hour = Float64.parse(a[2])
    let minute = Float64.parse(a[3])
    if (a[0].isEmpty() || goal < 1.0 || goal > 100.0 || hour < 0.0 || hour > 23.0 ||
        minute < 0.0 || minute > 59.0 || !["system","light","dark"].contains(a[4]) ||
        !["normal","exam"].contains(a[5])) { throw IllegalArgumentException("学习偏好格式不正确") }
    return [Int64(goal).toString(), Int64(hour).toString(), Int64(minute).toString()]
}

func validateReminder(a: Array<String>): Array<String> {
    let hour = Int64.tryParse(a[0]) ?? -1
    let minute = Int64.tryParse(a[1]) ?? -1
    let count = Int64.tryParse(a[2]) ?? -1
    let goal = Int64.tryParse(a[3]) ?? -1
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) { throw IllegalArgumentException("请选择有效的提醒时间") }
    if (count < 0 || goal < 1 || goal > 100) { throw IllegalArgumentException("学习进度或每日目标无效") }
    return []
}

func reminderDecision(a: Array<String>): Array<String> {
    let current = if (a[2] == "1") { num(a[0]) } else { 0 }
    let complete = current >= num(a[1])
    let passed = num(a[3]) <= num(a[4])
    return [current.toString(), flag(complete), flag(complete || (passed && a[5] == "1")), flag(complete || passed)]
}

private let exactTarget = utfRe(#"^[A-Za-z]+(?:['’][A-Za-z]+)*$"#)
private let previousLetter = utfRe(#"[A-Za-z'’]$"#)
private let followingLetter = utfRe(#"^[A-Za-z'’]"#)

// Saved targets reject stray apostrophes next to the selection as well.
func storedTarget(sentence: String, target: String, position: String): Bool {
    let start = Int64.tryParse(position) ?? -1
    if (start < 0 || units(target) > 80 || exactTarget.find(target).isNone()) { return false }
    let prefix = clip(sentence, start)
    if (units(prefix) != start || previousLetter.find(prefix).isSome()) { return false }
    let rest = sentence[prefix.size..]
    return rest.startsWith(target) && followingLetter.find(rest[target.size..]).isNone()
}

func draftSpelling(a: Array<String>): String {
    if (a[0].isEmpty() || units(a[0]) > 140 || exactTarget.find(a[1]).isNone() || units(a[1]) > 80 ||
        a[2].trim().isEmpty() || units(a[2]) > 2000 || normalized(a[1]) != normalized(a[3]) ||
        !storedTarget(a[2], a[3], a[4]) || Int64.tryParse(a[5]).isNone() || a[6].trim().isEmpty() ||
        units(a[6]) > 80 || a[7].isEmpty() || units(a[7]) > 80 || (Int64.tryParse(a[8]) ?? -1) < 0) {
        throw IllegalArgumentException("待补充词或原句位置不完整，请重新点词")
    }
    return lower(a[1])
}

func draftMeaning(s: String): String {
    let text = s.trim()
    if (text.isEmpty() || units(text) > 4000) { throw IllegalArgumentException("请填写不超过 4000 字的释义") }
    return text
}

func storedDraft(a: Array<String>): Bool {
    exactTarget.find(a[3]).isSome() && normalized(a[3]) == normalized(a[1]) && storedTarget(a[0], a[1], a[2])
}

func attemptDuration(a: Array<String>): String {
    let duration = Float64.tryParse(a[3]) ?? -1.0
    if (a[0] == "recall") {
        if (a[1].isEmpty() || a[2].isEmpty() || duration < 0.0 || (Float64.tryParse(a[4]) ?? 0.0) <= 0.0) {
            throw IllegalArgumentException("原句回忆记录不完整")
        }
    } else if (a[1].isEmpty() || (Int64.tryParse(a[2]) ?? 0) <= 0 || duration < 0.0 ||
        !["meaning","dictation","spelling","cloze"].contains(a[4])) {
        throw IllegalArgumentException("练习记录不完整")
    }
    return Int64(min(3600000.0, duration)).toString()
}

func sentenceNoteText(a: Array<String>): String {
    if (a[0].isEmpty() || (Int64.tryParse(a[1]) ?? 0) <= 0 ||
        a[2].trim().isEmpty() || units(a[2]) > 2000 || units(a[3]) > 500) {
        throw IllegalArgumentException("原句不能为空，备注最多 500 字")
    }
    if ((!a[4].isEmpty() || a[5] != "-1") && !validTarget(a[2],a[4],a[5])) {
        throw IllegalArgumentException("请重新确认原句中要回忆的词")
    }
    return a[3].trim()
}

func readingProgress(a: Array<String>): Array<String> {
    if ((Int64.tryParse(a[0]) ?? 0) == 0 || (Int64.tryParse(a[1]) ?? -1) < 0 || num(a[2]) > 10) {
        throw IllegalArgumentException("阅读位置无效")
    }
    return []
}
