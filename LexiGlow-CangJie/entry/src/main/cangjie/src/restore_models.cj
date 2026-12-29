package lexicore

import std.collection.*
import std.convert.*

// The validation cursor checks types before it emits a key. Each key set
// lives for one collection only, including across page boundaries.
func backupUnique(a: Array<String>): Array<String> {
    backupUniqueRows(a.size, { i => a[i] })
}

func backupUniqueRows(count: Int64, field: (Int64) -> String): Array<String> {
    if (count < 1 || count > 300001) { throw IllegalArgumentException("业务数据字段不完整") }
    let label = field(0)
    if (label == "词书单词") {
        // The field validator already checked these numeric IDs. Keep only
        // their integers instead of retaining every bridge string.
        let seen = HashSet<Int64>(count-1)
        for (i in 1..count) {
            if (i%8192 == 0) { reclaimBatchMemory() }
            if (!seen.add(Int64.parse(field(i)))) { throw IllegalArgumentException("词书中含重复单词编号") }
        }
    } else {
        let seen = HashSet<String>()
        for (i in 1..count) {
            if (!seen.add(field(i))) { throw IllegalArgumentException(label + "有重复项") }
        }
    }
    []
}

func restoreSettings(a: Array<String>): Array<String> {
    // Missing optional fields use the defaults of the original version.
    // Ignore autoPronounce unless the user explicitly configured it.
    let fields = a.clone()
    if (fields[4] == "-") { fields[4] = "F" }
    if (fields[4] != "T") { fields[5] = "F" }
    if (fields[13] == "-") { fields[13] = "F" }
    if (fields[14] == "-") { fields[14] = "T" }
    checkBackupFields(fields)
    [flag(fields[1]=="T"),fields[2][1..],fields[3],flag(fields[4]=="T"),flag(fields[5]=="T"),
     flag(fields[6]=="T"),fields[7],fields[8],fields[9][1..],fields[10][1..],fields[11][1..],fields[12][1..],
     flag(fields[13]=="T"),flag(fields[14]=="T")]
}

// The first mastery per page has already been selected in chronological
// order. Retain the first occurrence across pages, then consider progress.
func masteryIndices(ids: Array<String>): Array<String> {
    distinctCandidates(ids)
}

// Return one origin per dictionary entry followed by the indices of custom
// books, preserving source order. A word in both kinds of book is built-in.
func restoreInventory(a: Array<String>): Array<String> {
    let count = num(a[0])
    let builtin = HashSet<String>()
    let custom = ArrayList<String>()
    var book: Int64 = 0
    var pos = count + 1
    while (pos < a.size) {
        if (pos+1 >= a.size || book >= 1000) { throw IllegalArgumentException("词书缺失或数量过多") }
        let size = num(a[pos+1])
        if (size < 0 || size > 50000 || size > a.size-pos-2) { throw IllegalArgumentException("词书单词缺失或数量过多") }
        if (a[pos] == "custom") {
            custom.add(book.toString())
        } else {
            for (i in pos+2..pos+2+size) { builtin.add(a[i]) }
        }
        pos += 2+size
        book++
    }
    let result = ArrayList<String>()
    for (i in 1..count+1) { result.add(if (builtin.contains(a[i])) { "builtin" } else { "extra" }) }
    result.add(all: custom.toArray())
    result.toArray()
}
