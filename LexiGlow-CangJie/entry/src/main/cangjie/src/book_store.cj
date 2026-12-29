package lexicore

import std.collection.*
import std.unicode.*

// Staging, updating bundled meanings, populating new identities and stamping
// the version must use one connection. Do not touch custom-only definitions.
func lookupImport(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    let marker = a[1] + "_" + a[2]
    match (a[0]) {
        case "check" => return ["SELECT value FROM app_meta WHERE key='lookup_dictionary_version'", marker]
        case "stage" =>
            plan.write("DROP TABLE IF EXISTS temp.lookup_import_stage")
            plan.write("CREATE TEMP TABLE lookup_import_stage(word TEXT PRIMARY KEY COLLATE NOCASE,phonetic TEXT NOT NULL,meaning TEXT NOT NULL)")
        case "update" =>
            plan.write("UPDATE word SET meaning=(SELECT s.meaning FROM lookup_import_stage s WHERE s.word=word.word COLLATE NOCASE) WHERE EXISTS(SELECT 1 FROM lookup_import_stage s WHERE s.word=word.word COLLATE NOCASE) AND id IN(SELECT i.word_id FROM word_book_item i JOIN word_book b ON i.book_id=b.id WHERE b.category<>'custom')")
        case "finish" =>
            plan.write("INSERT INTO word(word,phonetic,meaning,example,translation) SELECT s.word,s.phonetic,s.meaning,'','' FROM lookup_import_stage s WHERE NOT EXISTS(SELECT 1 FROM word w WHERE w.word=s.word COLLATE NOCASE) ORDER BY s.word")
            plan.write("DROP TABLE lookup_import_stage")
            plan.marker("lookup_dictionary_version",marker)
        case _ => throw IllegalArgumentException("词典导入步骤无效")
    }
    plan.result()
}

func catalogAction(a: Array<String>): Array<String> {
    let saved = num(a[0])
    let incoming = num(a[1])
    if (saved > incoming) { return ["skip"] }
    if (saved < incoming) { return ["import"] }
    if (a.size == 2) { return ["check"] }
    [if (bookIdentityCount(a[3..]) != num(a[2])) { "import" } else { "skip" }]
}

func bookIdentityCount(a: Array<String>): Int64 {
    let unique = HashSet<String>()
    for (word in a) { unique.add(lower(word.trim())) }
    unique.size
}

// Retain the original order index and spelling of the first occurrence.
// Identity matching intentionally does not fold typographic apostrophes.
func bookHeads(a: Array<String>): Array<String> {
    let seen = HashSet<String>()
    let result = ArrayList<String>()
    for (i in 0..a.size) {
        let display = a[i].trim()
        let key = lower(display)
        if (!seen.contains(key)) {
            seen.add(key)
            result.add(i.toString())
            result.add(key)
            result.add(display)
        }
    }
    result.toArray()
}

func bookWrites(a: Array<String>): Array<String> {
    let plan = SqlBatch()
    match (a[0]) {
        case "version" => plan.marker("dictionary_version",a[1])
        case "book" =>
            plan.write("INSERT INTO word_book(id,name,category,description) VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, category=excluded.category, description=excluded.description",
                "ssss", a[1..5])
        case "rename" => plan.write("UPDATE word_book SET name=? WHERE id=?", "ss", a[1..3])
        case "identity" =>
            let key = lower(a[1].trim())
            plan.write("INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,?,?,?,?)",
                "sssss", [key,a[2],a[3],a[4],a[5]])
        case "edit" =>
            if (a[2] != a[3]) {
                if (a[5] == "1") { throw IllegalArgumentException("这本词书已经有这个单词，请编辑原有词条或使用其他词头") }
                plan.write("DELETE FROM word_book_item WHERE book_id=? AND word_id=?", "si", a[1..3])
            }
            plan.write("INSERT INTO word_book_item(book_id,word_id,order_index,override_word,override_phonetic,override_meaning,override_example,override_translation) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(book_id,word_id) DO UPDATE SET override_word=excluded.override_word,override_phonetic=excluded.override_phonetic,override_meaning=excluded.override_meaning,override_example=excluded.override_example,override_translation=excluded.override_translation",
                "siisssss", [a[1],a[3],a[4],a[6].trim(),a[7],a[8],a[9],a[10]])
        case _ => throw IllegalArgumentException("词书写入操作无效")
    }
    plan.result()
}
