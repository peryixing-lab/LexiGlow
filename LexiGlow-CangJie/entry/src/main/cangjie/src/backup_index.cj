package lexicore

import std.collection.*

// Input belongs to the caller. An operation can compact its result into
// the same view only after the corresponding input has been consumed.
private func indexInteger(x: Float64, limit: Int64): Int64 {
    if (!(x >= 0.0 && x <= Float64(limit)) || Float64(Int64(x)) != x) {
        throw IllegalArgumentException("备份索引数值不正确")
    }
    Int64(x)
}

private func indexWordId(x: Float64): Int64 {
    let id = indexInteger(x,9007199254740991)
    if (id == 0) { throw IllegalArgumentException("单词编号数值不正确") }
    id
}

private func validateIndex(ok: Bool): Unit {
    if (!ok) { throw IllegalArgumentException("备份索引字段不完整") }
}

private let origins = ["I","E","X","F","B","L","S"]

// Word rows carry a source tag and an ID. Only spelling travels as UTF-8.
// Output is a dense prefix of zero-based positions into the original rows.
private func wordIndex(n: Int64, read: (Int64) -> Float64,
    name: (Int64) -> String, put: (Int64,Int64) -> Unit): Int64 {
    let selected = selectBackupWords(n, { i =>
        let tag = indexInteger(read(2*i),origins.size-1)
        let value = read(2*i+1)
        if ((tag == 1 || tag == 2) && value <= 0.0) {
            throw IllegalArgumentException("自定义单词与单词身份不一致")
        }
        (origins[tag], indexWordId(value), name(i))
    })
    for (i in 0..selected.size) { put(i,selected[i]) }
    selected.size
}

private func checkWordReferences(size: Int64, read: (Int64) -> Float64): Unit {
    validateIndex(size > 0)
    let count = indexInteger(read(0),100000)
    validateIndex(count < size)
    let owners = HashSet<Int64>(count)
    for (i in 1..count+1) { owners.add(indexWordId(read(i))) }
    for (i in count+1..size) {
        if (!owners.contains(indexWordId(read(i)))) {
            throw IllegalArgumentException("备份缺少学习记录对应的单词，无法完整恢复；请在原设备重新导出")
        }
    }
}

// Input pairs are source ID and the result of lookup by normalized spelling
// (zero for a missing local entry). Compact only the matching pairs.
private func mapLocalIds(size: Int64, read: (Int64) -> Float64, put: (Int64,Int64) -> Unit): Int64 {
    validateIndex(size%2 == 0 && size <= 4096)
    var used: Int64 = 0
    for (i in 0..size : 2) {
        let old = indexWordId(read(i))
        let local = indexInteger(read(i+1),9007199254740991)
        if (local != 0) {
            put(used,old)
            put(used+1,local)
            used += 2
        }
    }
    used
}

// Input: dictionary size, IDs, then one length-prefixed ID list per book.
// Output: built-in flags in dictionary order and custom book indices.
private func classifyInventory(size: Int64, books: Int64, read: (Int64) -> Float64,
    name: (Int64) -> String, put: (Int64,Int64) -> Unit): Int64 {
    validateIndex(size > 0 && books <= 1000)
    let count = indexInteger(read(0),100000)
    validateIndex(count < size)
    var pos = count+1
    let builtin = HashSet<Int64>()
    let custom = ArrayList<Int64>()
    for (b in 0..books) {
        validateIndex(pos < size)
        let n = indexInteger(read(pos),50000)
        pos++
        validateIndex(n <= size-pos)
        let own = name(b) == "custom"
        if (own) { custom.add(b) }
        for (j in pos..pos+n) {
            let id = indexWordId(read(j))
            if (!own) { builtin.add(id) }
        }
        pos += n
    }
    validateIndex(pos == size)
    for (i in 0..count) { put(i, if (builtin.contains(indexWordId(read(i+1)))) { 1 } else { 0 }) }
    for (i in 0..custom.size) { put(count+i,custom[i]) }
    count+custom.size
}

// Built-in articles use negative IDs. They must not collide with imported
// articles or the zero used for a note detached from its article.
private func articleIndex(v: Float64): Int64 {
    if (v < 0.0) { return -indexInteger(-v,1000000) }
    indexInteger(v,9007199254740991)
}

// Header: count and article IDs. Sentence rows contain article ID, position
// and word ID. Drafts carry a literal spelling instead of a word ID.
private func checkArticleSources(draft: Bool, size: Int64, labels: Int64,
    read: (Int64) -> Float64, name: (Int64) -> String): Unit {
    validateIndex(size > 0)
    let first = 1+indexInteger(read(0),100000)
    let width: Int64 = if (draft) { 2 } else { 3 }
    let stride: Int64 = if (draft) { 5 } else { 4 }
    let count = labels/stride
    validateIndex(labels%stride == 0 && size == first+count*width)
    let articles = HashSet<Int64>()
    for (i in 1..first) { articles.add(articleIndex(read(i))) }
    func field(i: Int64): String {
        let row = i/7
        let pos = first+row*width
        let text = row*stride
        match (i%7) {
            case 0 => name(text)
            case 1 => if (draft) { name(text+1) } else { indexWordId(read(pos+2)).toString() }
            case 2 => articleIndex(read(pos)).toString()
            case 6 =>
                let at = read(pos+1)
                if (!draft && at == -1.0) { "-1" } else { indexInteger(at,9007199254740991).toString() }
            case col => name(text+stride-6+col)
        }
    }
    checkSourceRows(draft,count,field,{ i => articles.contains(articleIndex(read(first+(i/7)*width))) })
}

@C
public func lg_backup_index(action: CString, rows: CPointer<Float64>, size: Int64,
    labels: CPointer<TextField>, count: Int64, err: CPointer<CPointer<TextField>>): Int64 {
    try {
        validateIndex(size >= 0 && size <= 1200000 && count >= 0 && count <= 300000)
        func read(i: Int64): Float64 {
            validateIndex(i >= 0 && i < size)
            unsafe { rows.read(i) }
        }
        func put(i: Int64, v: Int64): Unit {
            validateIndex(i >= 0 && i < size)
            unsafe { (rows+i).write(Float64(v)) }
        }
        func name(i: Int64): String {
            validateIndex(i >= 0 && i < count)
            let item = unsafe { labels.read(i) }
            let bytes = item.data.getChars()
            String.fromUtf8(Array<UInt8>(item.bytes,{ j => unsafe { bytes.read(j) } }))
        }
        let op = action.toString()
        match (op) {
            case "sentences" | "drafts" => checkArticleSources(op == "drafts",size,count,read,name)
            case "words" =>
                validateIndex(size == 2*count)
                return wordIndex(count,read,name,put)
            case "inventory" => return classifyInventory(size,count,read,name,put)
            case "map" =>
                validateIndex(count == 0)
                return mapLocalIds(size,read,put)
            case "links" =>
                validateIndex(count == 0)
                checkWordReferences(size,read)
            case "unique" =>
                validateIndex(count == 1 && size <= 100000)
                let label = name(0)
                let seen = HashSet<Int64>(size)
                for (i in 0..size) {
                    let id = if (label == "阅读进度") { articleIndex(read(i)) } else { indexWordId(read(i)) }
                    if (!seen.add(id)) {
                        throw IllegalArgumentException(if (label == "词书单词") { "词书中含重复单词编号" } else { label+"有重复项" })
                    }
                }
            case _ => throw IllegalArgumentException("未知备份索引操作")
        }
        return 0
    } catch (e: Exception) {
        try { writeFields([e.message],err) } catch (_: Exception) { return -1 }
        return -1
    }
}
