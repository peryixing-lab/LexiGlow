package lexicore

// Numeric values are part of the v5 backup and review_record contracts.
public enum Judgment {
    | Forget | Fuzzy | Know
}

public func baseMinutes(level: Int64): Int64 {
    if (level <= 0) { return 10 }
    match (level) {
        case 1 => 1440
        case 2 => 4320
        case 3 => 10080
        case 4 => 20160
        case 5 => 43200
        case _ => 86400
    }
}

public func strengthAfter(strength: Int64, judgment: Judgment, slow: Bool): Int64 {
    match (judgment) {
        case Forget => max(0, strength - 20)
        case Fuzzy => min(100, strength + 5)
        case Know => min(100, strength + (if (slow) { 8 } else { 12 }))
    }
}

public func strengthBand(value: Int64): Int64 {
    if (value >= 75) { return 3 }
    if (value >= 50) { return 2 }
    if (value >= 25) { return 1 }
    return 0
}

// Identity, favorite and wordbook membership are independent of scheduling.
public struct Memory {
    public let strength: Int64
    public let level: Int64
    public let lastReview: Int64
    public let reviews: Int64
    public let errors: Int64
    public let hesitations: Int64
    public let failures: Int64
    public let successes: Int64

    public init(strength: Int64, level: Int64, lastReview: Int64, reviews: Int64,
        errors: Int64, hesitations: Int64, failures: Int64, successes: Int64) {
        this.strength = strength
        this.level = level
        this.lastReview = lastReview
        this.reviews = reviews
        this.errors = errors
        this.hesitations = hesitations
        this.failures = failures
        this.successes = successes
    }

    public func review(judgment: Judgment, now: Int64, elapsed: Int64): Review {
        let ms = max(0, min(300000, elapsed))
        let slow = ms > 4000
        let (wins, misses) = match (judgment) {
            case Know => (successes + 1, 0)
            case _ => (0, failures + 1)
        }
        let hesitation = if (ms > 3500 || misses >= 2) { 1 } else { 0 }
        var nextLevel = level
        var wrong = errors
        var minutes: Int64 = 0
        match (judgment) {
            case Forget =>
                nextLevel = max(0, level - 1)
                wrong += 1
                minutes = if (nextLevel == 0) { 10 } else { 720 }
            case Fuzzy =>
                minutes = (baseMinutes(level) * 3 + 2) / 5
            case Know =>
                nextLevel += 1
                minutes = baseMinutes(nextLevel)
                if (slow) {
                    minutes = (minutes * 4 + 2) / 5
                } else if (wins >= 3 && lastReview > 0 && now - lastReview >= 14 * 86400000) {
                    minutes = (minutes * 6 + 2) / 5
                }
        }
        let updated = Memory(strengthAfter(strength, judgment, slow), nextLevel, now,
            reviews + 1, wrong, hesitations + hesitation, misses, wins)
        return Review(updated, now + minutes * 60000, ms)
    }
}

public struct Review {
    public let memory: Memory
    public let nextReview: Int64
    public let responseMs: Int64

    public init(memory: Memory, nextReview: Int64, responseMs: Int64) {
        this.memory = memory
        this.nextReview = nextReview
        this.responseMs = responseMs
    }
}
