package lexicore

import std.collection.*

// All books are checked before any catalog transaction is started. The five
// JSON columns are type-tagged, so null and a missing optional-looking field
// remain distinguishable from an intentionally empty string.
func checkBookPage(fields: Array<String>): Array<String> {
    for (i in 0..fields.size : 5) {
        for (j in i..i+5) {
            if (!fields[j].startsWith("s")) { throw IllegalArgumentException("请检查单词和释义，例句等字段需要是文本") }
        }
        validateDefinition(fields[i][1..],fields[i+2][1..],fields[i+3][1..],fields[i+4][1..])
    }
    []
}

// Compare only bundled books, leaving unrelated custom books out of the
// repair decision. A duplicate spelling counts once just as it does on import.
func catalogRepair(a: Array<String>): Array<String> {
    let saved = HashMap<String,String>()
    let start = 1+2*num(a[0])
    for (i in 1..start : 2) { saved[a[i]] = a[i+1] }
    for (i in start..a.size : 2) {
        if ((saved.get(a[i]) ?? "-1") != a[i+1]) { return ["import"] }
    }
    ["skip"]
}

// New identities are auto-incremented inside the same transaction. Refresh
// only the newly inserted suffix after the first scan, never assume that IDs
// are contiguous or that a batch insert returned them in a particular order.
func dictionaryRead(a: Array<String>): Array<String> {
    let sql = SqlBatch()
    match (a[0]) {
        case "import" => sql.write("SELECT id,word,phonetic,meaning,example,translation," +
            "(SELECT COUNT(*) FROM word) AS dictionary_size FROM word ORDER BY id")
        case "all" => sql.write("SELECT id,word FROM word")
        case "added" => sql.write("SELECT id,word FROM word WHERE id>? ORDER BY id","i",[a[1]])
        case "members" => sql.write("SELECT word_id FROM word_book_item WHERE book_id=?","s",[a[1]])
        case "count" => sql.write("SELECT COUNT(*) FROM word_book_item WHERE book_id=?","s",[a[1]])
        case _ => throw IllegalArgumentException("未知词典查询")
    }
    sql.result()
}

func prepareBookMembers(a: Array<String>): Array<String> {
    let used = HashSet<String>()
    let start = 2+num(a[1])
    for (i in 2..start) { used.add(a[i]) }
    let result = ArrayList<String>()
    let custom = a[0] == "custom"
    result.add(if (custom) { "override" } else { "member" })
    for (i in start..a.size : 3) {
        if (a[i].isEmpty() || !used.add(a[i])) { continue }
        result.add(a[i])
        result.add(a[i+1])
        result.add(if (custom) { a[i+2] } else { "" })
    }
    result.toArray()
}
