package lexicore

import std.unicode.*
import std.regex.*
import std.collection.*

func voiceProbe(a: Array<String>): Array<String> {
    if (a[0] != a[1]) { throw IllegalArgumentException("语音检查已取消") }
    let downloadable = a[2] == "GA"
    match (a[3]) {
        case "initial" => [if (a[2] == "missing" || downloadable) { "zh-CN" } else { "en-US" }]
        case "english" => ["installed"]
        case "fallback" => ["zh-CN"]
        case "compatible" => [if (downloadable) { "compatible" } else { "compatibleOnly" }]
        case "failed" => [if (downloadable) { "downloadable" } else { "unavailable" }]
        case _ => throw IllegalArgumentException("语音检查已取消")
    }
}

func playbackPolicy(a: Array<String>): String {
    match (a[0]) {
        case "retry" => if (a[1] == "en-US" && a[2] == a[3]) { "zh-CN" } else { "" }
        case "pause" => max(5000,num(a[1])-num(a[2])).toString()
        case "resume" => if (a[1] == "0") { "30000" } else { a[1] }
        case "timer" => max(5000,num(a[1])).toString()
        case "complete" => flag(a[1] == a[2] && a[3] == "1")
        case _ => throw IllegalArgumentException("语音播放操作无效")
    }
}

func liveCommand(a: Array<String>): String {
    let active = a[1] == "1"
    match (a[0]) {
        case "start" => if (active || num(a[2]) <= 0) { "ignore" } else { "start" }
        case "update" | "stop" => if (active) { a[0] } else { "ignore" }
        case _ => "ignore"
    }
}

func liveResult(a: Array<String>): Array<String> {
    let success = a[1] == "0"
    [flag(success),flag(a[0] == "update" || (a[0] == "start" && success)),flag(success && a[0] != "stop")]
}

func captureCommand(a: Array<String>): String {
    let busy = a[2] == "1" || a[3] == "1" || a[4] == "1"
    match (a[0]) {
        case "start" => if (busy || a[1] == "1") { "ignore" } else { "starting" }
        case "play" => if (busy || a[1] == "1" || a[5] != "1") { "ignore" } else { "play" }
        case "stop" =>
            if (a[4] == "1") { return "join" }
            if (a[3] == "0" && a[6] == "0") { return "ignore" }
            "stopping"
        case "playbackEnded" =>
            if (a[1] == "1" || (a[7] != "original" && a[7] != "playing")) { return "ignore" }
            if (a[5] == "1") { "ready" } else { "idle" }
        case _ => "ignore"
    }
}

func captureResult(a: Array<String>): Array<String> {
    if (a[0] == "1" && a[1] == "0" && a[2] == "1" && num(a[3]) >= recordingMinimum) {
        return ["save","ready",""]
    }
    ["discard","idle","按住片刻再松开，即可回放跟读"]
}

func playbackSequence(word: String): Array<String> {
    if (word.trim().isEmpty()) { ["playing"] } else { ["original","playing"] }
}

private let recordingName = utfRe(#"^lexiglow_follow_[0-9]+\.wav\z"#)
func recordingCache(names: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (name in names) {
        if (recordingName.find(name).isSome()) { result.add(name) }
    }
    result.toArray()
}
