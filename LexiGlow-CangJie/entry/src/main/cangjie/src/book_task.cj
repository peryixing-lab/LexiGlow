package lexicore

import std.collection.*
import std.sync.*

// A ticket belongs to one page operation or standalone lookup. Closing it
// removes the registry entry immediately. Workers retain only a managed
// reference and poll the atomic flag without taking the registry lock.
private let ticketLock = Mutex()
private let tickets = HashMap<String,BookContext>()
private var sequence: Int64 = 0

func openBookTask(): String {
    synchronized(ticketLock) {
        sequence++
        let id = sequence.toString()
        tickets[id] = BookContext()
        return id
    }
}

func closeBookTask(id: String): Array<String> {
    synchronized(ticketLock) {
        if (let Some(context) <- tickets.get(id)) {
            context.stopped.store(true)
            tickets.remove(id)
        }
    }
    []
}

func findBookTask(id: String): BookContext {
    synchronized(ticketLock) {
        if (let Some(context) <- tickets.get(id)) { return context }
        throw IllegalArgumentException("已取消导入")
    }
}

private func bookKey(text: String): String {
    let trimmed = pageTrim(text)
    for (i in 0..trimmed.size) {
        let b = trimmed[i]
        if (b >= 128 || (b >= 65 && b <= 90)) { return lower(trimmed) }
    }
    trimmed
}

class BookContext {
    let stopped = AtomicBool(false)
    private let lock = Mutex()
    private let heads = HashMap<String,Int64>()
    private var previous = Array<Int64>()

    func check(): Unit {
        if (stopped.load()) { throw IllegalArgumentException("已取消导入") }
    }

    // Build the index once, including repeated input spellings. A page then
    // transmits only dictionary heads and gets back only matched positions.
    func index(a: Array<String>): Array<String> {
        if (a.size < 2 || a.size > 50001) { throw IllegalArgumentException("词书需要包含 1～50000 个单词") }
        synchronized(lock) {
            heads.clear()
            previous = Array<Int64>(a.size-1, { _ => -1 })
            for (i in 1..a.size) {
                if (i%128 == 1) { check() }
                let key = bookKey(a[i])
                previous[i-1] = heads.get(key) ?? -1
                heads[key] = i-1
            }
        }
        []
    }

    func matchPage(a: Array<String>): Array<String> {
        if (a.size > 4097) { throw IllegalArgumentException("词典分页过大") }
        let result = ArrayList<String>()
        synchronized(lock) {
            if (previous.isEmpty()) { throw IllegalArgumentException("词书字段不完整") }
            let latest = HashMap<Int64,Int64>()
            for (i in 1..a.size) {
                if (i%128 == 1) { check() }
                if (let Some(at) <- heads.get(bookKey(a[i]))) { latest[at] = i-1 }
            }
            for ((head,local) in latest) {
                var at = head
                let slot = local.toString()
                while (at >= 0) {
                    if (result.size%256 == 0) { check() }
                    result.add(at.toString())
                    result.add(slot)
                    at = previous[at]
                }
            }
        }
        result.toArray()
    }
}

private func runBookTask(a: Array<String>, context: BookContext): Array<String> {
    context.check()
    // Reuse the existing batch heap watermark. Never hold the ticket
    // registry or a dictionary lock during a collection.
    if (a.size >= 2048 || a[0] == "parseBook" || a[0] == "docxLines") { reclaimBatchMemory() }
    match (a[0]) {
        case "heads" => context.index(a)
        case "lookupPage" => context.matchPage(a)
        case "preview" => previewWords(a, context: context)
        case "editPreview" => previewWords(a, edited: true, context: context)
        case "parseBook" | "docxLines" | "fillDefinitions" =>
            let payload = a[1..]
            validateFields(a[0],payload)
            if (a[0] == "parseBook") { return parseBook(payload, context: context) }
            if (a[0] == "docxLines") { return [docxLines(payload[0], context: context)] }
            fillDefinitions(payload, context: context)
        case "bookPage" => dispatch(a[0],a[1..])
        case _ => throw IllegalArgumentException("未知词书任务")
    }
}

// The native worker waits for this Cangjie task. Only owned Cangjie data
// crosses the scheduler boundary, never a N-API object or file descriptor.
func prepareBookTask(a: Array<String>, context!: BookContext = BookContext()): Array<String> {
    let job = spawn {
        try { (runBookTask(a,context), "") }
        catch (e: Exception) { (Array<String>(), e.message) }
    }
    let (rows,error) = job.get()
    context.check()
    if (!error.isEmpty()) { throw IllegalArgumentException(error) }
    rows
}
