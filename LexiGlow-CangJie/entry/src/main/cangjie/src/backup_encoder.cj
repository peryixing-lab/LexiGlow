package lexicore

import std.collection.*
import std.regex.*
import std.runtime.*

private let escapeJson = utfRe(#"[\x00-\x1f"\\]"#)
private let hexDigits = "0123456789abcdef"

private func quoted(value: String): String {
    let text = replaceMatches(escapeJson, value, { m =>
        let c = m.matchString()[0]
        match (c) {
            case 34 => "\\\""
            case 92 => "\\\\"
            case 8 => "\\b"
            case 9 => "\\t"
            case 10 => "\\n"
            case 12 => "\\f"
            case 13 => "\\r"
            case _ =>
                let hi = Int64(c)/16
                let lo = Int64(c)%16
                "\\u00" + hexDigits[hi..hi+1] + hexDigits[lo..lo+1]
        }
    })
    "\"" + text + "\""
}

// Each pair contains a dataset key and a literal preceding that dataset.
// Keep DataExport's v5 property order and two-space JSON indentation. The
// host only needs to append the fragments, including for very large backups.
func backupLayout(a: Array<String>): Array<String> {
    let output = ArrayList<String>()
    var prefix = "{\n  \"format\": " + quoted(a[0]) + ",\n  \"version\": " + num(a[1]).toString() +
        ",\n  \"dictionaryVersion\": " + num(a[2]).toString() + ",\n  \"compact\": " +
        (if (a[3] == "1") { "true" } else { "false" })
    for (name in ["wordIdentities","words","masteredWords","books","progress","records","plans","days",
            "practiceResults","glowRecords","practiceAttempts","sentences","sentenceRecallAttempts",
            "pendingWords","articles","readingProgress"]) {
        if (name == "books") {
            prefix += ",\n  \"exportedAt\": " + num(a[4]).toString() +
                ",\n  \"settings\": " + a[5].replace("\n","\n  ")
        }
        if (name == "practiceResults") { prefix += ",\n  \"session\": " + a[6].replace("\n","\n  ") }
        output.add(name)
        output.add(prefix + ",\n  " + quoted(name) + ": [")
        prefix = "]"
    }
    output.add("end")
    output.add("]\n}")
    output.toArray()
}

private func backupSchema(name: String): (String,String) {
    match (name) {
        case "wordIdentities" => ("id word","is")
        case "words" | "bookWords" => ("id word phonetic meaning example translation sourceBookId","issssss")
        case "masteredWords" => ("wordId firstMasteredAt","ii")
        case "progress" => ("wordId strength level nextReviewAt lastReviewAt reviewCount wrongCount favorite isNewWord hesitationCount lastResponseMs consecutiveFailures consecutiveKnown","iiiiiiibbiiii")
        case "records" => ("id wordId result reviewAt responseMs itemType previousLevel nextLevel previousStrength nextStrength","iiiiisiiii")
        case "plans" => ("date newTarget reviewTarget newDone reviewDone estimatedMinutes budget backlogCount","siiiiisi")
        case "days" => ("date newCount reviewCount knownCount totalCount durationMs glowing","siiiiib")
        case "practiceResults" => ("id mode correct total durationMs completedAt","isiiii")
        case "glowRecords" => ("date earnedOn reason","sss")
        case "practiceAttempts" => ("id wordId mode correct hinted durationMs recordedAt","sisbbii")
        case "sentences" => ("id wordId articleId articleTitle paragraphKey sentence note createdAt targetText targetStart recallEnabled","siissssisib")
        case "sentenceRecallAttempts" => ("id sentenceId correct hinted durationMs recordedAt","ssbbii")
        case "pendingWords" => ("id spelling sentence articleId articleTitle paragraphKey targetText targetStart createdAt","sssisssii")
        case "articles" | "readingProgress" => ("nested","j")
        case _ => throw IllegalArgumentException("备份数据类型无效")
    }
}

func backupBook(a: Array<String>): String {
    (if (a[0] == "0") { "\n" } else { ",\n" }) +
        "    {\n      \"id\": " + quoted(a[1]) + ",\n      \"name\": " + quoted(a[2]) +
        ",\n      \"category\": " + quoted(a[3]) + ",\n      \"description\": " + quoted(a[4]) +
        ",\n      \"words\": ["
}

func backupPage(a: Array<String>): String {
    let (fields,types) = backupSchema(a[0])
    let keys = fields.split(" ")
    let width = keys.size
    if (width != types.size || (a.size-3)%width != 0) { throw IllegalArgumentException("备份数据字段不完整") }
    let pad = if (a[0] == "bookWords") { "        " } else { "    " }
    let names = Array<String>(width, { j =>
        (if (j == 0) { "\n" } else { ",\n" }) + pad + "  \"" + keys[j] + "\": "
    })
    let open = pad + "{"
    let close = "\n" + pad + "}"
    let page = StringBuilder((a.size-3)*28)
    for (i in 3..a.size : width) {
        page.append(if (i == 3 && a[1] == "0") { "\n" } else { ",\n" })
        // Article metadata and answer arrays are nested platform objects.
        if (types == "j") {
            page.append(pad)
            page.append(a[i].replace("\n","\n"+pad))
            continue
        }
        page.append(open)
        for (j in 0..width) {
            page.append(names[j])
            let raw = a[i+j]
            match (types[j]) {
                case 115 =>
                    if (raw == "new") { page.append("\"new\"") }
                    else if (raw == "review") { page.append("\"review\"") }
                    else { page.append(quoted(raw)) }
                case 98 => page.append(if (raw == "1") { "true" } else { "false" })
                case _ => page.append(num(raw))
            }
        }
        page.append(close)
    }
    if (a[2] == "1" && a.size > 3) { page.append(if (a[0] == "bookWords") { "\n      " } else { "\n  " }) }
    page.toString()
}

// Bound temporary native storage across synchronous batches. The GC hint
// leaves the global heap limit available for indexing a full dictionary.
func reclaimBatchMemory(): Unit {
    if (getAllocatedHeapSize() > 12*1024*1024) { gc() }
}

// Count UTF-8 bytes while native storage is already available.
func measuredBackupPage(a: Array<String>): Array<String> {
    let offset = num(a[1])
    if (offset > 0 && offset%1024 == 0) { reclaimBatchMemory() }
    let page = backupPage(a)
    [page, page.size.toString()]
}
