package lexicore

import std.collection.ArrayList

// The source dictionary stores lower-case ASCII lemmas. Preserve the original
// word and candidate order because lookup stops after the first 8 matches.
public func candidates(word: String): Array<String> {
    let n = word.size
    if (n == 0 || n > 80) { return [] }
    var letter = false
    for (b in word.toArray()) {
        if (b >= 97 && b <= 122) {
            letter = true
        } else if (letter && b == 39) {
            letter = false
        } else {
            return []
        }
    }
    if (!letter) { return [] }
    let result = ArrayList<String>()
    result.add(word)
    func add(s: String): Unit {
        if (s.size >= 2 && !result.contains(s)) { result.add(s) }
    }
    if (word.endsWith("'s")) { add(word[0..n-2]) }
    if (n > 4 && word.endsWith("ies")) { add(word[0..n-3] + "y") }
    if (n > 3 && word.endsWith("s")) { add(word[0..n-1]) }
    if (n > 4 && word.endsWith("es")) { add(word[0..n-2]) }
    if (n > 4 && word.endsWith("ied")) { add(word[0..n-3] + "y") }
    if ((n > 4 && word.endsWith("ed")) || (n > 5 && word.endsWith("ing"))) {
        let end = n - (if (word.endsWith("ed")) { 2 } else { 3 })
        let stem = word[0..end]
        add(stem)
        add(stem + "e")
        if (stem[end - 1] == stem[end - 2] && !"aeiou'".contains(stem[end-1..end])) {
            add(stem[0..end-1])
        }
    }
    if (n > 4 && word.endsWith("ly")) {
        let stem = word[0..n-2]
        add(stem)
        if (stem.endsWith("i")) { add(word[0..n-3] + "y") }
    }
    return result.toArray()
}

// Transport stays ASCII after normalization. A candidate cannot contain a newline.
@C
public func lg_candidates(source: CString, dst: CPointer<UInt8>, capacity: Int64): Int64 {
    let words = candidates(source.toString())
    let bytes = String.join(words, delimiter: "\n").toArray()
    if (bytes.size > capacity) { return -1 }
    for (i in 0..bytes.size) {
        unsafe { (dst + i).write(bytes[i]) }
    }
    return bytes.size
}
