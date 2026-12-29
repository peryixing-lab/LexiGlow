package lexicore

import std.collection.*

private let microWord = utfRe(#"^[A-Za-z]{3,30}\z"#)

func practicePage(a: Array<String>): Array<String> {
    let result = ArrayList<String>()
    let limit: Int64 = if (a[0] == "meanings") { 10 } else { 5 }
    for (i in 2..a.size) {
        let accepted = match (a[0]) {
            case "meanings" => !meaningAnswers(a[i]).isEmpty()
            case "spellingWords" => microWord.find(a[i]).isSome()
            case _ => a[i] == a[1]
        }
        if (accepted) { result.add((i-2).toString()) }
        if (result.size == limit) { break }
    }
    result.toArray()
}
