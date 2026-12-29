package lexicore

import std.collection.*

private let dailyContent = "今天的任务还没完成哦，赶紧来学习吧"
private let dailyGroup = "lexiglow_daily"
private let legacyGroup = "lexiglow_test"

func reminderKind(a: Array<String>): String {
    let id = a[1]
    let group = a[2]
    if (a[0] == "notification") {
        if (id == "1025" && (a[3] == "词萤 · 提醒测试" || group == legacyGroup)) { return "legacy" }
    } else if (a[0] == "timer") {
        if (id != "1024" && group != dailyGroup && (id == "1025" || group == legacyGroup)) { return "legacy" }
    } else if ((a[0] == "calendar" || a[0] == "alarm") && id == "1024" && group != legacyGroup) {
        return "daily"
    }
    "other"
}

func calendarMatches(a: Array<String>): Bool {
    if (a.size != 13 || a[0] != a[2] || a[1] != a[3] || a[4] != dailyContent || a[5] != dailyContent) {
        return false
    }
    let days = HashSet<String>(a[6..])
    for (day in 1..8) { if (!days.contains(day.toString())) { return false } }
    true
}

func selectedDaily(a: Array<String>): String {
    for (i in 1..a.size) {
        if (a[i] == a[0]) { return (i-1).toString() }
    }
    if (a.size == 1) { "-1" } else { "0" }
}

func excludePlan(a: Array<String>): Array<String> {
    let skip = a[0] == "1"
    if (!skip) { return if (a.size == 1) { [] } else { ["clear"] } }
    if (a.size == 1) { return ["today"] }
    if (a.size == 2 && a[1] == "1") { return [] }
    ["clear","today"]
}

// Persist a replacement before retiring its predecessor. On any subsequent
// error cancel only the new instance, then restore the old schedule and dates.
func reminderPlan(a: Array<String>): Array<String> {
    match (a[0]) {
        case "authorize" =>
            if (a[1] == "0") { return [if (a[2] == "1") { "disable" } else { "ignore" }] }
            [if (a[2] == "1") { "request" } else { "check" }]
        case "disable" => ["cancelDaily","clear","save"]
        case "rollback" => if (num(a[1]) >= 0) { ["cancelCreated","restore"] } else { ["restore"] }
        case "update" =>
            let plan = ArrayList<String>()
            let reuse = a[1] == "1"
            if (reuse) { plan.add("exclude") }
            else { plan.add(all: ["publish","exclude","save","retire"]) }
            if (a[2] == "1") { plan.add("clear") }
            if (reuse) { plan.add("repairId") }
            plan.toArray()
        case _ => throw IllegalArgumentException("提醒操作无效")
    }
}
