package lexicore

import std.collection.*
import std.unicode.*
import std.convert.*

// Most dictionary headwords already use lower-case ASCII. Reuse the input
// in that case, retaining Unicode trimming and case folding for other words.
private func backupSpelling(s: String): String {
    for (i in 0..s.size) {
        let b = s[i]
        if (b >= 128 || b <= 32 || (b >= 65 && b <= 90)) { return lower(s.trim()) }
    }
    s
}

// One row contains an origin tag followed by the original ID, then the
// spelling. Retain the original insertion order when a real definition
// replaces an identity-only entry in a compact backup.
func backupWords(a: Array<String>): Array<String> {
    backupWordRows(a.size, { i => a[i] })
}

// Read pairs on demand so only the selected spellings, IDs and positions
// survive a batch. A negative position marks an identity without a body.
func backupWordRows(count: Int64, field: (Int64) -> String): Array<String> {
    if (count%2 != 0) { throw IllegalArgumentException("业务数据字段不完整") }
    let positions = selectBackupWords(count/2, { i =>
        let row = field(i*2)
        if (row.size < 2) { throw IllegalArgumentException("单词编号数值不正确") }
        (row[0..1], Int64.parse(row[1..]), field(i*2+1))
    })
    positions.map({ i => i.toString() })
}

func selectBackupWords(count: Int64, wordAt: (Int64) -> (String,Int64,String)): Array<Int64> {
    let expected = min(100000, count/2)
    // Sequential IDs dominate exported dictionaries. Bound the direct table
    // by row count, never by an untrusted ID. Preserve sparse 53-bit IDs.
    let slots = Array<Int64>(min(100000,count)+1, { _ => -1 })
    let sparse = HashMap<Int64,Int64>()
    let spellings = HashMap<String,Int64>(expected)
    let extras = HashSet<Int64>()
    let selected = ArrayList<Int64>(expected)
    for (i in 0..count) {
        if (i%4096 == 0 && count >= 4096) { reclaimBatchMemory() }
        let (kind,id,spelling) = wordAt(i)
        let key = backupSpelling(spelling)
        let dense = id >= 0 && id < slots.size
        let slot = if (dense) { slots[id] } else { sparse.get(id) ?? -1 }
        let exists = slot >= 0
        let owner = spellings.get(key)
        let same = owner.isSome() && owner.getOrThrow() == id
        match (kind) {
            case "I" => if (exists) { throw IllegalArgumentException("单词身份含重复编号") }
            case "F" => if (exists) { throw IllegalArgumentException("完整词典含重复编号") }
            case "X" | "E" =>
                if (!same) { throw IllegalArgumentException("自定义单词与单词身份不一致") }
                if (!extras.add(id)) { throw IllegalArgumentException("自定义单词有重复项") }
                if (kind == "E") { continue }
            case "B" => if (!exists) { throw IllegalArgumentException("词书引用的单词不存在") }
            case "S" =>
                if (!exists) { throw IllegalArgumentException("备份缺少学习记录对应的单词，无法完整恢复；请在原设备重新导出") }
                if (!same) { throw IllegalArgumentException("学习会话单词与词典不一致") }
                continue
            case "L" => () // v1 and v2 reconstruct the dictionary from books and the session.
            case _ => throw IllegalArgumentException("单词来源不正确")
        }
        if (!same && (exists || owner.isSome())) { throw IllegalArgumentException("备份的单词编号存在冲突") }
        if (!exists) {
            if (dense) { slots[id] = selected.size } else { sparse[id] = selected.size }
            spellings[key] = id
            selected.add(if (kind == "I") { -1-i } else { i })
            if (selected.size > 100000) { throw IllegalArgumentException("备份词典超过 100000 个单词") }
        } else if (selected[slot] < 0) {
            selected[slot] = i
        }
    }
    return Array<Int64>(selected.size, { slot =>
        let i = selected[slot]
        if (i < 0) { -1-i } else { i }
    })
}

// The database assigns IDs locally. Only map an old ID if the normalized
// spelling exists after importing custom definitions inside the transaction.
func restoreIds(a: Array<String>): Array<String> {
    let start = 1+num(a[0])*2
    let local = HashMap<String,String>()
    for (i in 1..start : 2) { local[a[i]] = a[i+1] }
    let result = ArrayList<String>()
    result.add("0")
    var skipped: Int64 = 0
    for (i in start..a.size : 2) {
        if (let Some(id) <- local.get(lower(a[i+1].trim()))) {
            result.add(a[i])
            result.add(id)
        } else { skipped++ }
    }
    result[0] = skipped.toString()
    return result.toArray()
}

// Removed items before the cursor no longer count as completed. An item
// after the cursor must never advance the learner's restored position.
func restoreCursor(a: Array<String>): Array<String> {
    let index = num(a[0])
    if (index != num(a[1]) || index < 0 || index > a.size-2) {
        throw IllegalArgumentException("备份中的学习位置有误")
    }
    let result = ArrayList<String>()
    result.add("0")
    var completed: Int64 = 0
    for (i in 2..a.size) {
        if (a[i].isEmpty()) { continue }
        if (i-2 < index) { completed++ }
        result.add((i-2).toString())
        result.add(a[i])
    }
    result[0] = completed.toString()
    return result.toArray()
}
