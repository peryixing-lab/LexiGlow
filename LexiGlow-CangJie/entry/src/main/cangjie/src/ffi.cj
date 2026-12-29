package lexicore

// Only the N-API adapter calls these functions. It checks the arity and integer
// range, owns both buffers for the duration of a synchronous call and checks
// the returned field count. No Cangjie reference escapes into ArkTS.
private func send(dst: CPointer<Float64>, fields: Array<Int64>): Int64 {
    if (fields.size > 12) { return -1 }
    for (i in 0..fields.size) {
        unsafe { (dst + i).write(Float64(fields[i])) }
    }
    return fields.size
}

private func judgment(code: Int64): Judgment {
    match (code) {
        case 0 => Forget
        case 1 => Fuzzy
        case _ => Know
    }
}

@C
public func lg_review(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let before = Memory(p.read(0), p.read(1), p.read(2), p.read(3), p.read(4), p.read(5), p.read(6), p.read(7))
        let code = p.read(8)
        if (code < 0 || code > 2) { return -1 }
        let result = before.review(judgment(code), p.read(9), p.read(10))
        let m = result.memory
        return send(dst, [m.strength, m.level, m.lastReview, m.reviews, m.errors, m.hesitations,
            m.failures, m.successes, result.nextReview, result.responseMs])
    }
}

@C
public func lg_strength(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let code = p.read(1)
        if (code < 0 || code > 2) { return -1 }
        return send(dst, [strengthAfter(p.read(0), judgment(code), false)])
    }
}

@C
public func lg_band(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe { return send(dst, [strengthBand(p.read())]) }
}

@C
public func lg_interval(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe { return send(dst, [baseMinutes(p.read())]) }
}

@C
public func lg_quota(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let budget = match (p.read(1)) {
            case 1 => Busy
            case 2 => Free
            case _ => Normal
        }
        return send(dst, [reviewQuota(p.read(), budget)])
    }
}

@C
public func lg_plan(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let (plan, peak) = makePlan(p.read(0), p.read(1), p.read(2), p.read(3), p.read(4), p.read(5))
        return send(dst, [plan.newTarget, plan.reviewTarget, peak, plan.minutes()])
    }
}

@C
public func lg_progress(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let plan = DailyPlan(p.read(0), p.read(1), p.read(2), p.read(3))
        dst.write(plan.percentage())
        (dst + 1).write(if (plan.complete()) { 1.0 } else { 0.0 })
        return 2
    }
}

@C
public func lg_session(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let plan = DailyPlan(p.read(0), p.read(1), p.read(2), p.read(3))
        let mode: StudyMode = match (p.read(4)) {
            case 0 => Today
            case 1 => Reviews
            case 2 => Quick
            case 3 => Onboarding
            case 4 => Mistakes
            case _ => return -1
        }
        let (due, fresh, mistakes) = sessionLimits(plan, mode, p.read(5) != 0)
        return send(dst, [due, fresh, mistakes])
    }
}

@C
public func lg_exam(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let (goal, mode) = examAdvice(p.read(0), p.read(1), p.read(2))
        return send(dst, [goal, mode])
    }
}

// A single typed-array crossing per refresh. Each row is either a scored
// exercise [id, mode, correct, hinted, ageMs] or a current review
// [id, 4, result, responseMs, 0]. The adapter bounds the batch and result.
@C
public func lg_practice(src: CPointer<Float64>, rows: Int64, dst: CPointer<Float64>): Int64 {
    if (rows < 0 || rows > 4096) { return -1 }
    let history = PracticeHistory()
    unsafe {
        for (i in 0..rows) {
            let row = src + i * 5
            let id = Int64(row.read(0))
            let mode = Int64(row.read(1))
            if (mode == 4) {
                history.observeReview(id, Int64(row.read(2)), Int64(row.read(3)))
            } else if (mode >= 0 && mode < 4) {
                history.skills[mode].observe(id, row.read(2) != 0.0, row.read(3) != 0.0, Int64(row.read(4)))
            } else {
                return -1
            }
        }
        for (i in 0..4) {
            let skill = history.skills[i]
            let data = dst + i * 3
            data.write(Float64(skill.total))
            (data + 1).write(Float64(skill.correct))
            (data + 2).write(Float64(skill.hinted))
        }
        let (mode, ids) = history.recommend()
        (dst + 12).write(Float64(mode))
        for (i in 0..ids.size) { (dst + 13 + i).write(Float64(ids[i])) }
        return 13 + ids.size
    }
}

@C
public func lg_clock(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe { return send(dst, clockState(p.read(0), p.read(1), p.read(2), p.read(3), p.read(4))) }
}

@C
public func lg_answer(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe { return send(dst, answerEffects(p.read(0), p.read(1), p.read(2), p.read(3))) }
}

@C
public func lg_advance(p: CPointer<Int64>, dst: CPointer<Float64>): Int64 {
    unsafe {
        let index = p.read(0)
        if (index < 0 || index >= p.read(1)) { return -1 }
        return send(dst, [index+1, if (p.read(2) == 0) { 1 } else { 0 }, p.read(3)+5])
    }
}
