package lexicore

import std.collection.*

// Independent cursors for the outer collection and the arrays immediately
// inside its rows (notably books[].words). A negative count means inactive.
// String state 0 is outside a string, 1 is inside and 2 follows a backslash.
func backupScan(a: Array<String>, size: Int64, byteAt: (Int64) -> UInt8): Array<String> {
    var depth = num(a[0])
    var stringState = num(a[1])
    var rows = num(a[2])
    var inner = num(a[3])
    let out = ArrayList<String>(["", "", "", ""])
    var pos: Int64 = 0
    for (i in 0..size) {
        let b = byteAt(i)
        if (stringState == 2) {
            stringState = 1
        } else if (b == 34) {
            stringState = 1 - stringState
        } else if (stringState == 1) {
            if (b == 92) { stringState = 2 }
        } else if (b == 91 || b == 123) {
            if (depth == 1 && b == 91) {
                rows = 0
                out.add("open")
                out.add(pos.toString())
            } else if (depth == 3 && rows >= 0 && b == 91) {
                inner = 0
                out.add("innerOpen")
                out.add(pos.toString())
            }
            depth++
        } else if (b == 93 || b == 125) {
            if (depth == 4 && inner >= 0) {
                if (b != 93) { throw IllegalArgumentException("备份数组未闭合") }
                inner = -1
                out.add("innerClose")
                out.add(pos.toString())
            } else if (depth == 2 && rows >= 0) {
                if (b != 93) { throw IllegalArgumentException("备份数组未闭合") }
                rows = -1
                out.add("close")
                out.add(pos.toString())
            }
            depth--
            if (depth < 0) { throw IllegalArgumentException("备份层级错误") }
        } else if (b == 44 && depth == 4 && inner >= 0) {
            inner++
            if (inner == 256) {
                inner = 0
                out.add("innerPage")
                out.add(pos.toString())
            }
        } else if (b == 44 && depth == 2 && rows >= 0) {
            rows++
            if (rows == 256) {
                rows = 0
                out.add("page")
                out.add(pos.toString())
            }
        }
        // N-API receives UTF-8, but the consumer slices UTF-16 code units.
        if (b >= 240) { pos += 2 } else if (b < 128 || b >= 192) { pos++ }
    }
    out[0] = depth.toString()
    out[1] = stringState.toString()
    out[2] = rows.toString()
    out[3] = inner.toString()
    out.toArray()
}
