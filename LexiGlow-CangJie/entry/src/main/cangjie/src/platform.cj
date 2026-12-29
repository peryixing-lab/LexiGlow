package lexicore

import std.collection.*
import std.convert.*
import std.regex.*

private let validFormId = utfRe(#"^[0-9]+\z"#)

// Read saved registrations defensively. System IDs remain opaque strings:
// converting 64-bit form IDs to JS numbers can silently merge two cards.
func formIds(a: Array<String>): Array<String> {
    let ids = ArrayList<String>()
    let seen = HashSet<String>()
    var removed = false
    let action = a[0]
    let adding = action == "add"
    if (adding && !validFormId.find(a[1]).isSome()) { return [] }
    let count = if (action == "merge") { num(a[1]) } else { a.size-2 }
    if (count < 0 || count > a.size-2) { throw IllegalArgumentException("卡片数量无效") }
    for (i in 2..a.size) {
        let id = a[i]
        if (i-2 < count) {
            if (!validFormId.find(id).isSome()) { continue }
            if (action == "remove" && id == a[1] && !removed) { removed = true; continue }
        } else if (seen.contains(id)) { continue }
        seen.add(id)
        ids.add(id)
    }
    if (adding && !seen.contains(a[1])) { ids.add(a[1]) }
    ids.toArray()
}

func dailyForm(a: Array<String>): Array<String> {
    [if (a[0].isEmpty()) { "每天一点光" } else { a[0] },
     if (a[1].isEmpty()) { "打开词萤，点亮第一个单词" } else { a[1] },
     a[2] + " / " + a[3]]
}

func liveStudy(a: Array<String>): Array<String> {
    let duration = max(15000, min(28800000, num(a[0])))
    let left = max(0, duration - max(0, num(a[1])-num(a[2])))
    let total = Int64(max(0.0, Float64.parse(a[3])))
    let completed = Int64(max(0.0, min(Float64(total), Float64.parse(a[4]))))
    let ended = a[6] == "1"
    [left.toString(), min(28800, (duration+999)/1000+30).toString(),
     flag(ended || a[5] == "1"), if (ended) { "-1" } else { "1" },
     if (ended) { "这束微光已点亮" } else { "词萤 · 3 分钟专注" },
     completed.toString() + "/" + total.toString() + " 词",
     if (ended) { "学习已结束" } else { "$" + "{placeholder.timer}" }]
}

// Mono PCM16, ten seconds. Only the header crosses the string bridge.
// The original audio buffers stay on the capture side.
private let sampleRate: Int64 = 44100
private let limitMs: Int64 = 10000
let recordingMinimum = sampleRate/5
private let maxBytes = sampleRate * 2 * limitMs / 1000

func recordingLimits(): Array<String> {
    [sampleRate.toString(), limitMs.toString(), maxBytes.toString(), recordingMinimum.toString()]
}

func wavHeader(length: Int64): Array<String> {
    let size = min(maxBytes, max(0, length)) / 2 * 2
    let bytes = ArrayList<String>()
    func little(value: Int64, count: Int64): Unit {
        var x = value
        for (_ in 0..count) { bytes.add((x%256).toString()); x /= 256 }
    }
    func ascii(label: String): Unit {
        for (ch in label.toArray()) { bytes.add(ch.toString()) }
    }
    ascii("RIFF")
    little(36+size, 4)
    ascii("WAVEfmt ")
    little(16, 4)
    little(1, 2)
    little(1, 2)
    little(sampleRate, 4)
    little(sampleRate*2, 4)
    little(2, 2)
    little(16, 2)
    ascii("data")
    little(size, 4)
    bytes.add(size.toString())
    bytes.toArray()
}
