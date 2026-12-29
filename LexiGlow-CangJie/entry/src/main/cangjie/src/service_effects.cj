package lexicore

import std.collection.*

// Pass just the type identifiers. ShareKit records can contain large binary
// attachments, which the word picker must never read or copy.
func sharedRecords(types: Array<String>): Array<String> {
    let result = ArrayList<String>()
    for (i in 0..types.size) {
        match (types[i]) {
            case "general.plain-text" | "general.text" | "general.markdown" => result.add(i.toString())
            case _ => ()
        }
    }
    result.toArray()
}

// The local selection extension takes precedence over external ShareKit data.
// The host slices the original UTF-16 string so that the exact limit is kept.
func shareSource(a: Array<String>): Array<String> {
    let source = if (a[0] == "1") { "selection" }
        else if (a[1] == "ohos.want.action.sendData") { "share" } else { "ignore" }
    [source, "4096"]
}

// Each pair gives the offset and duration of one vibration, in milliseconds.
func hapticPattern(a: Array<String>): Array<String> {
    if (a[0] != "1") { return [] }
    match (a[1]) {
        case "complete" => ["0","20","110","15"]
        case "pulse" => ["0",a[2]]
        case _ => []
    }
}
