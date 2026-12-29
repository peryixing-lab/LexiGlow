package lexicore

import std.unicode.*

// Keep the first voice in device order for ties. Never fabricate a person ID.
func voiceIndex(a: Array<String>): Int64 {
    let preferred = if (a[0] == "en-US") { "8" } else { "13" }
    var best = 6
    var chosen: Int64 = -1
    for (i in 1..a.size : 3) {
        if (a[i].replace("_", "-") != a[0]) { continue }
        let rank = match (a[i+1]) {
            case "INSTALLED" => 0
            case "" => 2
            case "GA" => 4
            case _ => 6
        }
        let score = rank + (if (a[i+2] == preferred) { 0 } else { 1 })
        if (score < best) {
            best = score
            chosen = (i-1)/3
        }
    }
    chosen
}

func speechError(a: Array<String>): String {
    let advice = match (a[1]) {
        case "1002300002" => "设备语音服务不支持该语言，请检查系统语音服务。"
        case "1002300003" => "设备不支持该音色，请在「我的 → 单词朗读」下载英语音色后重试。"
        case "1002300005" => "系统语音服务或资源初始化失败，请重试或重启设备。"
        case "1002300008" => "语音包下载失败，请检查网络或系统语音下载服务后重试。"
        case _ => "请重试，并确认设备的媒体音量已开启。"
    }
    let code = if (a[1] == "0") { "" } else { "（" + a[1] + "）" }
    let detail = a[2].trim()
    a[0] + code + "。" + advice + (if (detail.isEmpty()) { "" } else { "\n" + detail })
}

func speechRequest(a: Array<String>): Array<String> {
    let text = a[0].trim()
    let length = units(text)
    if (length < 1 || length > 500) { throw IllegalArgumentException("发音内容为空或过长") }
    if (a[1] != "en-US" && a[1] != "zh-CN") { throw IllegalArgumentException("当前仅支持英文与中文离线发音") }
    [text, max(30000, min(120000, length*250)).toString(), if (a[2] == "1") { "3" } else { "12" }]
}
