package lexicore

public enum Budget { | Normal | Busy | Free }

public func reviewQuota(backlog: Int64, budget: Budget): Int64 {
    let cap = match (budget) {
        case Normal => 60
        case Busy => 15
        case Free => 100
    }
    return max(0, min(cap, if (backlog > 100) { (backlog + 4) / 5 } else { backlog }))
}

public struct DailyPlan {
    public let newTarget: Int64
    public let reviewTarget: Int64
    public let newDone: Int64
    public let reviewDone: Int64

    public init(newTarget: Int64, reviewTarget: Int64, newDone: Int64, reviewDone: Int64) {
        this.newTarget = newTarget
        this.reviewTarget = reviewTarget
        this.newDone = newDone
        this.reviewDone = reviewDone
    }

    public func remaining(): (Int64, Int64) {
        return (max(0, newTarget - newDone), max(0, reviewTarget - reviewDone))
    }

    public func minutes(): Int64 {
        let (fresh, due) = remaining()
        return (fresh * 30 + due * 12 + 59) / 60
    }

    public func complete(): Bool {
        return newDone >= newTarget && reviewDone >= reviewTarget
    }

    public func percentage(): Float64 {
        let total = newTarget + reviewTarget
        if (total <= 0) { return 100.0 }
        return max(0.0, min(100.0, Float64(newDone + reviewDone) / Float64(total) * 100.0))
    }
}

// The peak survives a decreasing queue and is reset by the host at local midnight.
public func makePlan(newDone: Int64, reviewDone: Int64, previousPeak: Int64,
    due: Int64, available: Int64, goal: Int64): (DailyPlan, Int64) {
    let peak = max(previousPeak, due + reviewDone)
    let reviews = max(reviewDone, reviewQuota(peak, Normal))
    let fresh = max(newDone, min(newDone + available, goal))
    return (DailyPlan(fresh, reviews, newDone, reviewDone), peak)
}

public enum StudyMode { | Today | Reviews | Quick | Onboarding | Mistakes }

public func sessionLimits(plan: DailyPlan, mode: StudyMode, hasDue: Bool): (Int64, Int64, Int64) {
    let (fresh, due) = plan.remaining()
    match (mode) {
        case Today => (due, fresh, 0)
        case Reviews => (due, 0, 0)
        case Quick => (min(5, due), if (hasDue) { 3 } else { 6 }, 0)
        case Onboarding => (0, 3, 0)
        case Mistakes => (0, 0, 20)
    }
}

// 0 = stable, 1 = accelerated, 2 = sprint. No changes to the user's saved goal.
public func examAdvice(days: Int64, words: Int64, target: Int64): (Int64, Int64) {
    let divisor = max(1, days)
    let needed = (max(0, words) + divisor - 1) / divisor
    let suggested = min(100, needed)
    if (days <= 14 || needed * 2 > target * 3) { return (suggested, 2) }
    if (days <= 45 || needed > target) { return (suggested, 1) }
    return (suggested, 0)
}
