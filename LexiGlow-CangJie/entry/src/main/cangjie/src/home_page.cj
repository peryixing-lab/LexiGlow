package lexicore

import std.collection.*

// Keep history requests in session order, including a repeated word. Only the
// evidence filter uses a set, and only records within the active day qualify.
func currentReviews(a: Array<String>): Array<String> {
    let day = num(a[0])
    let start = num(a[1])
    let now = num(a[2])
    let first = 4+num(a[3])
    let ids = HashSet<String>()
    for (i in 4..first) { ids.add(a[i]) }
    let rows = ArrayList<String>()
    for (i in first..a.size : 2) {
        let time = num(a[i+1])
        if (time >= day && time >= start && time <= now && ids.contains(a[i])) {
            rows.add(((i-first)/2).toString())
        }
    }
    rows.toArray()
}
