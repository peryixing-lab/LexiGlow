package lexicore

import std.unittest.*
import std.unittest.testmacro.*

@Test
func stableAndSlow() {
    let memory = Memory(50, 4, 1, 9, 2, 3, 0, 2)
    let now = 14 * 86400000 + 1
    let fast = memory.review(Know, now, 3500)
    let slow = memory.review(Know, now, 4001)
    @Expect(fast.memory.strength, 62)
    @Expect(fast.nextReview - now, 51840 * 60000)
    @Expect(slow.memory.hesitations, 4)
    @Expect(slow.memory.strength, 58)
    @Expect(slow.nextReview - now, 34560 * 60000)
    @Expect(memory.reviews, 9)
}

@Test
func lapsesAndRecovery() {
    let initial = Memory(10, 1, 0, 0, 0, 0, 0, 0)
    let first = initial.review(Forget, 1, -20)
    let second = first.memory.review(Fuzzy, 2, 1000)
    let third = second.memory.review(Know, 3, 1000000)
    @Expect(first.memory.strength, 0)
    @Expect(first.nextReview, 600001)
    @Expect(first.responseMs, 0)
    @Expect(second.nextReview, 360002)
    @Expect(second.memory.hesitations, 1)
    @Expect(third.memory.failures, 0)
    @Expect(third.responseMs, 300000)
}

@Test
func quotaAndSession() {
    let (today, peak) = makePlan(7, 12, 120, 85, 3, 20)
    @Expect(peak, 120)
    @Expect(today.reviewTarget, 24)
    @Expect(today.newTarget, 10)
    @Expect(today.minutes(), 4)
    let (quickDue, quickNew, _) = sessionLimits(today, Quick, true)
    let (due, fresh, _) = sessionLimits(today, Today, true)
    let (_, _, mistakes) = sessionLimits(today, Mistakes, true)
    @Expect(quickDue, 5)
    @Expect(quickNew, 3)
    @Expect(due, 12)
    @Expect(fresh, 3)
    @Expect(mistakes, 20)
    let surplus = DailyPlan(2, 3, 5, 0)
    @Expect(surplus.percentage(), 100.0)
    @Expect(!surplus.complete())
}

@Test
func suffixOrder() {
    @Expect(candidates("running"), ["running", "runn", "runne", "run"])
    @Expect(candidates("studies"), ["studies", "study", "studie", "studi"])
    @Expect(candidates("it's"), ["it's", "it", "it'"])
    @Expect(candidates("a''b").size, 0)
    @Expect(candidates("中文").size, 0)
}

@Test
func weakWordPriorities() {
    let history = PracticeHistory()
    history.skills[1].observe(19, false, false, 1)
    history.skills[1].observe(19, false, false, 2)
    history.skills[0].observe(23, true, false, 0)
    history.skills[0].observe(23, false, false, 1)
    history.skills[0].observe(23, false, false, 2)
    let (mode, weak) = history.recommend()
    @Expect(mode, 1)
    @Expect(weak[0], 19)
    history.observeReview(22, 2, 3501)
    history.observeReview(22, 0, 1000)
    let (current, ids) = history.recommend()
    @Expect(current, 4)
    @Expect(ids.size, 1)
    @Expect(ids[0], 22)
}

@Test
func chineseSenses() {
    @Expect(meaningAnswers("1. n. 州；2. vt. 声明\n① adj. 严肃的、认真的"), ["州","声明","严肃的","认真的"])
    @Expect(matchesMeaning("严肃","adj. 严肃的；认真的"))
    @Expect(!matchesMeaning("目","n. 目的"))
    @Expect(!matchesMeaning("态","n. 状态；州"))
    @Expect(containsCloze(["fly","It flies."]), ["1"])
    @Expect(containsCloze(["art","A cartoon."]), ["0"])
}

@Test
func sentenceSpansAndDueDays() {
    let text = "🚀词萤 he’s here. He’s back!"
    @Expect(targetChoices(text), ["he’s","5","here","10","He’s","16","back","21"])
    @Expect(maskSpans([text,"he’s","5"]), ["5","16"])
    @Expect(!storedTarget("she's","he","1"))
    @Expect(storedTarget("🚀 glow!","glow","3"))
    let rows = ["10000","100","5","2","A","9800","97","1","1","B","9900","97","1","0",
        "A","5000","94","1","a word","word","2","B","6000","94","1","a word","word","2"]
    @Expect(sentenceQueue(rows), ["0"])
}

@Test
func lexicalPriority() {
    @Expect(lookupResults(["found","found\nfind","find",""]), ["found","find"])
    @Expect(lookupResults(["went","go"]), ["go"])
    @Expect(paragraphMatches(["2","found\nfind","went\ngo","found","0","find","80","go","75"]),
        ["0","0","1","75"])
    @Expect(readingSummary(["3","world","word","glow","glow"]), ["33","world"])
    let articles = ["-1","基础","校园","1","2","100","100","-2","进阶","生活","0","1","10","0",
        "-3","入门","校园","0","0","90","0","-4","基础","工作","0","0","92","0"]
    @Expect(readingOrder(articles), ["1","3","2","0"])
}

@Test
func transferRoundTrip() {
    let csv = formatBook(["csv","spring","", "春天,泉水","She said \"spring\".\nAgain.","春天"])
    let rows = parseBook(["text","新词",csv.removePrefix("\u{feff}")])
    @Expect(rows, ["新词","spring","","春天,泉水","She said \"spring\".\nAgain.","春天"])
    @Expect(parseBook(["text","","单词\t释义\nGo\t去\ngo\t走\nLight"]), ["我的导入词书","go","","去","","","light","","","",""])
    @Expect(docxLines("中文说明\nlook up: 查阅\nblue"), "look up: 查阅\nblue")
}

@Test
func calendarAndReminder() {
    let stats = statistics(["2024-03-01","2024-02-26","1","2024-02-28","2024-02-29","1","3","3",
        "2024-02-28","1","1","1","2024-02-25","0","10","10"])
    @Expect(stats[0], "50")
    @Expect(stats[1], "2")
    @Expect(stats[80..86], ["2024-02-29","0","0","2024-03-01","-1","0"])
    @Expect(reminderDecision(["20","20","0","300","200","0"]), ["0","0","0","0"])
    @Expect(reminderDecision(["12","20","1","300","301","1"]), ["12","0","1","1"])
    @Expect(masteredBeforeV3(["2","74","10","2","75","20","2","90","30"]), ["2","20"])
    @Expect(answerEffects(0, 75, 2, 333333), [1,0,0,300000,1])
}

@Test
func markdownAndSharing() {
    @Expect(sharedWords("---\ntitle: secret\n---\n![Grow](https://site) and Grow!"), ["grow","and"])
    @Expect(parseNote(["# [[Title|标题]]\n> [!TIP] **Read** [[Word|this]].","fallback"], false),
        ["标题","Read this."])
    @Expect(launchTarget("lexiglow://article?id=-18"), ["article","0","-18",""])
    @Expect(launchTarget("lexiglow://word?id=123\n")[0], "")
}

@Test
func backupIdentitiesAndPosition() {
    let graph = ["I5","Word","I8","glow","X8","Glow","B5","word","S8","glow"]
    @Expect(backupWords(graph), ["3","2"])
    @Expect(restoreIds(["1","glow","55","5","Word","8","Glow"]), ["1","8","55"])
    @Expect(restoreCursor(["3","3","","55","","63"]), ["1","1","55","3","63"])
}

@Test
func databasePlans() {
    @Expect(upgradeStore(6).size, 0)
    @Expect(transactionPlan("1")[5], "restore")
    @Expect(transactionPlan("0")[3], "rollback")
    let edits = bookWrites(["edit","my","5","6","0","0"," Hello ","","' OR 1=1 --","",""])
    @Expect(edits[0].startsWith("DELETE FROM word_book_item"))
    @Expect(edits[9], "Hello")
    @Expect(edits[11], "' OR 1=1 --")
    @Expect(!edits[4].contains("OR 1=1"))
}

@Test
func systemControl() {
    @Expect(voiceIndex(["en-US","en_US","GA","8","en-US","INSTALLED","7","en-US","EOM","8"]), 1)
    @Expect(wavHeader(3)[44], "2")
    @Expect(wavHeader(900000)[44], "882000")
    @Expect(formIds(["merge","2","15","16","16","9007199254740993"])[2], "9007199254740993")
    @Expect(liveStudy(["1000","100","90","2","3","0","1"])[5], "2/2 词")
}

@Test
func reportPaginationAndLifecycle() {
    let groups = learnedGroups(["1","2026-01-01","2","","2026-01-01","2026-01-02"])
    @Expect(groups[0], "2026-01-02")
    @Expect(groups[3], "3")
    @Expect(groups[4], "")
    @Expect(reportQuery(["constellation","900"])[2], "120")
    @Expect(backupPage(["wordIdentities","0","1","2","glow"]).contains("glow"))
    @Expect(liveResult(["update","9"])[1], "1")
    @Expect(liveResult(["stop","9"])[1], "0")
    @Expect(captureResult(["1","1","1","88200"])[0], "discard")
}

@Test
func wordXmlAcrossPages() {
    let ns = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
    let opened = documentText(["page","0","0","0","0","","","","0","1","start",ns,"w:document",
        "2","start",ns,"w:p","3","start",ns,"w:t","4","text","","词"])
    let done = documentText(["finish",opened[0],opened[1],opened[2],opened[3],opened[4],opened[5],opened[6],
        opened[7],"4","text","","萤","3","end",ns,"w:t","2","end",ns,"w:p"])
    @Expect(done[8], "词萤")
    @Expect(inputDocument(["article","光.DOCX","0","0"])[1], "光")
    @Expect(readPolicy(["backup","1048576"])[0], "1048576")
}

@Test
func cancelledBookTicket() {
    let ticket = openBookTask()
    let worker = findBookTask(ticket)
    @Expect(worker.stopped.load(), false)
    closeBookTask(ticket)
    @Expect(worker.stopped.load(), true)
    var failed = false
    try { worker.check() } catch (_: IllegalArgumentException) { failed = true }
    @Expect(failed, true)
    @Expect(closeBookTask(ticket).size,0)
}

@Test
func storedDictionaryAndHistory() {
    let mapped = dispatch("storageRows",["word",""," Glow ","光","/g/","Glow.","发光。"])
    @Expect(mapped[7], "glow")
    @Expect(mapped[8], "/g/")
    @Expect(mapped[9], "光")
    @Expect(dispatch("identityKeys",[" Found ","Don't"])[1], "don't")
    @Expect(historyKind(0.0,true,true,0), UInt8(49))
    @Expect(historyKind(0.0,true,false,0), UInt8(50))
    @Expect(dispatch("backupFields",["每日统计","s2024-02-29","1","2","2","5"]).size, 0)
}

@Test
func practiceBatches() {
    @Expect(dispatch("practicePage",["spellingWords","","不合格","hi","Cat","glow"]),["2","3"])
    @Expect(dispatch("practicePage",["recent","cloze","spelling","cloze","cloze"]),["1","2"])
}

@Test
func restoreProjectionAndCatalog() {
    let origins = dispatch("restoreInventory",["3","1","2","3","custom","2","1","2","test","1","2"])
    @Expect(origins[0],"extra")
    @Expect(origins[1],"builtin")
    @Expect(origins[3],"0")
    let projection = dispatch("mappedStorage",["mastered","41","","8"])
    @Expect(projection[6],"2")
    @Expect(projection[7],"8")
    @Expect(dispatch("bookCount",["Glow"," glow ","words"])[0],"2")
    @Expect(dispatch("catalogRepair",["1","b","2","b","2"])[0],"skip")
    @Expect(dispatch("catalogRepair",["1","b","2","b","3"])[0],"import")
}

@Test
func segmentedJsonAndReading() {
    let text = "{\"💡\":[{\"a\":\"],\"}]}"
    let cuts = backupScan(["0","0","-1","-1"], text.size, { i => text[i] })
    @Expect(cuts[0],"0")
    @Expect(cuts[4],"open")
    @Expect(cuts[5],"6")
    @Expect(cuts[6],"close")
    @Expect(dispatch("readingPage",["initial","k2","2","k1","k2","k3"])[0],"1")
    @Expect(dispatch("readingPage",["person","James’s","James"])[0],"James")
    @Expect(dispatch("readingPage",["link","7","k","glow","7","j","glow","7","k","glow"])[0],"1")
    @Expect(dispatch("readingPage",["practice","记","A","A","Glow.","笔记","Glow","0"])[0],"0")
}

@Test
func sessionEvidence() {
    @Expect(dispatch("sessionReviews",["1","4","8","1","7","7","3","7","4","7","9"]),["1"])
    @Expect(dispatch("sessionReviews",["7","4","8","0","7","8"]).size,0)
}

@Test
func sessionHistoryAndLibrary() {
    let batch = dispatch("reportQuery",["sessionHistory","9","7","9"])
    @Expect(batch[1],"iii")
    @Expect(batch[2..],["9","7","9"])
    @Expect(batch[0].contains("ORDER BY review_at DESC,id DESC LIMIT 5"),true)
    @Expect(dispatch("libraryPage",["books","1","2","base","custom","base"]),["filtered","1"])
    @Expect(dispatch("libraryPage",["preview","ok"," ","\u{feff}"]),["2","1","2"])
}

@Test
func repeatedHeadsAcrossPages() {
    let worker = BookContext()
    worker.index(["heads","GLOW","  moon ","glow"])
    @Expect(worker.matchPage(["lookupPage","glow","Glow"]),["2","1","0","1"])
    @Expect(worker.matchPage(["lookupPage"," MOON "]),["1","0"])
    @Expect(worker.matchPage(["lookupPage","missing"]).size,0)
}

@Test
func nestedWordPages() {
    let start = "{\"books\":[{\"words\":[{\"word\":\"lit"
    let cursor = backupScan(["0","0","-1","-1"],start.size,{ i => start[i] })
    @Expect(cursor[1],"1")
    @Expect(cursor[6],"innerOpen")
    let tail = "💡\"}]}]}"
    let end = backupScan(cursor[0..4],tail.size,{ i => tail[i] })
    @Expect(end[0..4],["0","0","-1","-1"])
    @Expect(end[4],"innerClose")
    @Expect(end[5],"4")
    @Expect(end[6],"close")
    @Expect(backupWords(["I1","one","I7","two","B7"," TWO ","B7","two"]),["0","2"])
}

@Test
func independentBookTickets() {
    let first = openBookTask()
    let second = openBookTask()
    findBookTask(first).index(["heads","a"])
    findBookTask(second).index(["heads","b"])
    closeBookTask(first)
    @Expect(findBookTask(second).matchPage(["lookupPage","a","b"]),["0","1"])
    closeBookTask(second)
}

@Test
func numericWordSelection() {
    let rows = [("I",9007199254740991,"glow"),("I",1,"oil"),("B",1,"Oil"),("B",9007199254740991,"glow")]
    @Expect(selectBackupWords(rows.size,{ i => rows[i] }),[3,2])
}

@Test
func bookBackgroundTask() {
    @Expect(prepareBookTask(["editPreview","0","glow","光","moon",""]),["1","1"])
    @Expect(prepareBookTask(["parseBook","text","A","Glow 光\nGLOW 光"]),["A","glow","","光","",""])
    @Expect(prepareBookTask(["preview","已知","  ","月亮"]),["1","1"])
}

@Test
func batchedPlaybackAndCalendar() {
    let script = dispatch("audioScript", ["123","数字","skip","sun","n. 太阳，阳光"," A sun. ",
        "moon","月亮","Moon 月亮","sky","","skip"])
    @Expect(script, ["1","太阳","A sun.","2","月亮",""])
    let report = dispatch("reportQuery", ["analytics","2024-03-01","2024-02-26","1","2"])
    @Expect(report[0].contains("WITH RECURSIVE"), true)
    @Expect(report[1..], ["ssii","2024-03-01","2024-02-26","1","2"])
    @Expect(backupWords(["I1","glow","I9007199254740991","moon","B1","Glow","B9007199254740991","moon"]), ["2","3"])
}
