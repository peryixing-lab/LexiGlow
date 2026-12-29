package lexicore

import std.collection.*
import std.convert.*
import std.unicode.*

// ArkData owns its ValuesBucket instances. Keep the column vocabulary, value
// types and differences between source objects and persisted rows here.
private func storageSchema(key: String): (String,String,String) {
    match (key) {
        case "lookup" => ("lookup_import_stage","sss","word phonetic meaning")
        case "word" => ("word","sssss","word phonetic meaning example translation")
        case "member" => ("word_book_item","sii","book_id word_id order_index")
        case "override" => ("word_book_item","siisssss","book_id word_id order_index override_word override_phonetic override_meaning override_example override_translation")
        case "progress" => ("word_progress","iiiiiiiiiiiii","word_id strength level next_review_at last_review_at review_count wrong_count favorite is_new_word hesitation_count last_response_ms consecutive_failures consecutive_known")
        case "records" => ("review_record","iiiiisiiii","id word_id result review_at response_ms item_type previous_level next_level previous_strength next_strength")
        case "mastered" => ("mastered_word","ii","word_id first_mastered_at")
        case "plans" => ("daily_plan","siiiiisi","date new_target review_target new_done review_done estimated_minutes budget backlog_count")
        case "days" => ("daily_summary","siiiii","date new_count review_count known_count total_count duration_ms")
        case "practice" => ("practice_result","isiiii","id mode correct_count total_count duration_ms practiced_at")
        case "glow" => ("daily_glow","sss","date earned_on reason")
        case _ => throw IllegalArgumentException("批量数据类型无效")
    }
}

func storageRows(a: Array<String>): Array<String> {
    if (a.size >= 256) { reclaimBatchMemory() }
    let key = a[0]
    let (table,types,names) = storageSchema(key)
    let member = key == "member" || key == "override"
    let stride = types.size - (if (member) { 1 } else { 0 })
    if ((a.size-2)%stride != 0 || (a.size-2)/stride > 500) { throw IllegalArgumentException("批量数据字段不完整") }
    let result = ArrayList<String>()
    result.add(table)
    result.add(types)
    result.add(all: names.split(" "))
    for (i in 2..a.size : stride) {
        if (member) {
            result.add(a[1])
            result.add(all: a[i..i+stride])
        } else if (key == "word" || key == "lookup") {
            // Source objects use word, meaning, phonetic like the lookup index.
            // Only book identity keys are folded. Overrides retain their spelling.
            result.add(if (key == "word") { lower(a[i].trim()) } else { a[i] })
            result.add(a[i+2])
            result.add(a[i+1])
            result.add(all: a[i+3..i+stride])
        } else {
            result.add(all: a[i..i+stride])
        }
    }
    result.toArray()
}

func dictionaryHeader(a: Array<String>): Array<String> {
    let count = num(a[2])
    match (a[0]) {
        case "lookup" =>
            if (a[1] != "1" || count < 1 || count > 50000) { throw IllegalArgumentException("离线查询词典格式不正确") }
        case "catalog" =>
            if ((Int64.tryParse(a[1]) ?? 0) < 1 || count < 1) { throw IllegalArgumentException("内置词书格式不正确") }
        case "book" =>
            if (count < 1 || count > 50000) { throw IllegalArgumentException("词书需要包含 1～50000 个单词") }
        case _ => throw IllegalArgumentException("未知词典类型")
    }
    []
}

func distinctCandidates(ids: Array<String>): Array<String> {
    let seen = HashSet<String>()
    let indices = ArrayList<String>()
    for (i in 0..ids.size) {
        if (seen.add(ids[i])) { indices.add(i.toString()) }
    }
    indices.toArray()
}

func identityKeys(words: Array<String>): Array<String> {
    Array<String>(words.size, { i => lower(words[i].trim()) })
}

// Review timestamps, counters and scores already have the correct runtime
// types. Only the local foreign key and the selection of rows need rebuilding.
// Return a sparse projection: schema, then (source offset, local ID) pairs.
func mappedStorage(a: Array<String>): Array<String> {
    if (!["records","progress","mastered"].contains(a[0])) {
        throw IllegalArgumentException("不支持的恢复数据")
    }
    let (table,types,names) = storageSchema(a[0])
    let fields = ArrayList<String>()
    fields.add(table)
    fields.add(types)
    fields.add(all: names.split(" "))
    for (i in 1..a.size) {
        if (a[i].isEmpty()) { continue }
        let local = num(a[i])
        if (local < 1 || local > 9007199254740991) { throw IllegalArgumentException("恢复单词编号无效") }
        fields.add((i-1).toString())
        fields.add(a[i])
    }
    fields.toArray()
}
