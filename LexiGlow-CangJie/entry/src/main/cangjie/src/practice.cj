package lexicore

import std.collection.{ArrayList, HashMap}

// Input is newest first, matching ExperienceRepository. Keep insertion order
// explicitly so equally weak words always surface in their original order.
class SkillHistory {
    var total: Int64 = 0
    var correct: Int64 = 0
    var hinted: Int64 = 0
    private let unresolved = ArrayList<Int64>()
    private let errors = HashMap<Int64, Int64>()

    func observe(id: Int64, right: Bool, usedHint: Bool, ageMs: Int64): Unit {
        if (total < 10) {
            total += 1
            if (right) { correct += 1 }
            if (usedHint) { hinted += 1 }
        }
        if (ageMs > 7 * 86400000) { return }
        // The latest independent success resolves this word, even if older
        // mistakes are still in the seven-day window.
        if (!errors.contains(id) && (!right || usedHint)) { unresolved.add(id) }
        errors[id] = (errors.get(id) ?? 0) + (if (right) { 0 } else { 1 })
    }

    func weakWords(): ArrayList<Int64> {
        let ids = ArrayList<Int64>()
        for (id in unresolved) {
            if (errors[id] >= 2) { ids.add(id) }
            if (ids.size == 5) { break }
        }
        return ids
    }
}

class PracticeHistory {
    let skills = Array<SkillHistory>(4, { _ => SkillHistory() })
    private let hesitant = ArrayList<Int64>()

    func observeReview(id: Int64, result: Int64, responseMs: Int64): Unit {
        if (hesitant.size < 5 && (result < 2 || responseMs > 3500) && !hesitant.contains(id)) {
            hesitant.add(id)
        }
    }

    func recommend(): (Int64, ArrayList<Int64>) {
        if (hesitant.size > 0) { return (4, hesitant) }
        // Dictation, spelling, cloze, then meaning.
        for (i in 0..4) {
            let ids = skills[i].weakWords()
            if (ids.size > 0) { return (i, ids) }
        }
        return (-1, hesitant)
    }
}
