package lexicore

import std.collection.*
import std.regex.*
import std.convert.*
import std.unicode.*

@C
public struct TextField {
    public let data: CString
    public let bytes: Int64
    public init(value: String) {
        data = unsafe { LibC.mallocCString(value) }
        bytes = value.size
    }
}

func writeFields(values: Array<String>, dst: CPointer<CPointer<TextField>>): Unit {
    if (values.isEmpty()) { return }
    if (values.size > 600000) { throw IllegalArgumentException("返回字段过多") }
    var bytes: Int64 = 0
    for (s in values) { bytes += s.size }
    if (bytes > 67108864) { throw IllegalArgumentException("文本过长") }
    unsafe {
        let result = LibC.malloc<TextField>(count: values.size)
        var written: Int64 = 0
        try {
            for (value in values) {
                (result + written).write(TextField(value))
                written++
            }
            dst.write(result)
        } catch (e: Exception) {
            for (i in 0..written) { LibC.free(result.read(i).data) }
            LibC.free(result)
            throw e
        }
    }
}

@C
public func lg_transform(action: CString, src: CPointer<TextField>, count: Int64,
    dst: CPointer<CPointer<TextField>>): Int64 {
    try {
        let name = action.toString()
        // Scan the N-API owned UTF-8 buffer in place. Only the four small
        // cursor values need conversion. No borrowed pointer escapes this call.
        let scan = name == "backupScan"
        if (scan && count != 5) { throw IllegalArgumentException("业务数据字段不完整") }
        func field(i: Int64): String {
            let item = unsafe { src.read(i) }
            let p = item.data.getChars()
            String.fromUtf8(Array<UInt8>(item.bytes, { j => unsafe { p.read(j) } }))
        }
        let values = if (scan) {
            let chunk = unsafe { src.read(4) }
            let bytes = chunk.data.getChars()
            backupScan(Array<String>(4, field), chunk.bytes, { i => unsafe { bytes.read(i) } })
        } else if (name == "bookTask" && count >= 3 && field(0) == "managed") {
            if (count > 100004) { throw IllegalArgumentException("词书字段不完整") }
            let context = findBookTask(field(1))
            let payload = Array<String>(count-2, { i =>
                if (i%256 == 0) { context.check() }
                field(i+2)
            })
            prepareBookTask(payload, context: context)
        } else if (name == "backupWords") {
            backupWordRows(count, field)
        } else if (name == "backupUnique") {
            backupUniqueRows(count, field)
        } else {
            dispatch(name, Array<String>(count, field))
        }
        writeFields(values, dst)
        return values.size
    } catch (e: Exception) {
        try { writeFields([e.message], dst) } catch (_: Exception) { return -1 }
        return -1
    }
}

func dispatch(action: String, a: Array<String>): Array<String> {
    validateFields(action, a)
    match (action) {
        case "senses" => meaningAnswers(a[0])
        case "meaning" => [flag(matchesMeaning(a[0], a[1]))]
        case "challengeWords" => challengeWords(a)
        case "challengeStep" => challengeStep(a)
        case "spelling" => spelling(a)
        case "containsCloze" => containsCloze(a)
        case "cloze" => clozeRound(a)
        case "articleBody" => [articleBody(a[0])]
        case "tokens" => articleSpans(a[0], false)
        case "paragraphs" => articleSpans(a[0], true)
        case "sentence" => selectSentence(a[0], num(a[1]))
        case "targets" => targetChoices(a[0])
        case "validTarget" => [flag(validTarget(a[0], a[1], a[2]))]
        case "mask" => maskSpans(a)
        case "recallMatches" => [flag(normalized(a[0]) == normalized(a[1].trim()))]
        case "sentenceQueue" => sentenceQueue(a)
        case "openBookTask" => [openBookTask()]
        case "closeBookTask" => closeBookTask(a[0])
        case "bookTask" => prepareBookTask(a)
        case "parseBook" => parseBook(a)
        case "formatBook" => [formatBook(a)]
        case "docxLines" => [docxLines(a[0])]
        case "dictionary" => dictionaryIndex(a, true)
        case "validateDictionary" => dictionaryIndex(a, false)
        case "lookupKeys" => lookupKeys(a[0])
        case "lookupResults" => lookupResults(a)
        case "cleanShared" => [cleanShared(a[0])]
        case "sharedWords" => sharedWords(a[0])
        case "audioMeaning" => [audioMeaning(a[0])]
        case "audioExample" => [audioExample(a[0])]
        case "audioScript" => audioScript(a)
        case "wordInitial" => [wordInitial(a[0])]
        case "alphabet" => alphabet(a)
        case "nearestRow" => [nearestRow(a)]
        case "readingWords" => readingWords(a[0])
        case "readingSummary" => readingSummary(a)
        case "readingFilter" => readingFilter(a)
        case "readingReason" => [readingReason(a)]
        case "readingOrder" => readingOrder(a)
        case "statistics" => statistics(a)
        case "glow" => [glowReason(a)]
        case "legacyMastery" => masteredBeforeV3(a)
        case "practiceDuration" => [practiceDuration(a)]
        case "settings" => settingsValues(a)
        case "validateReminder" => validateReminder(a)
        case "reminderDecision" => reminderDecision(a)
        case "date" => [validateDate(a[0])]
        case "draft" => [draftSpelling(a)]
        case "draftMeaning" => [draftMeaning(a[0])]
        case "storedDraft" => [flag(storedDraft(a))]
        case "storedTarget" => [flag(storedTarget(a[0], a[1], a[2]))]
        case "validateWords" => validateWords(a)
        case "bookName" => [bookName(a[0])]
        case "targetedIds" => targetedIds(a)
        case "editableSlots" => editableSlots(a)
        case "fillDefinitions" => fillDefinitions(a)
        case "searchMatches" => searchMatches(a)
        case "launchTarget" => launchTarget(a[0])
        case "decodedTarget" => decodedTarget(a[0])
        case "noteName" => [noteName(a)]
        case "noteTitle" => parseNote(a, true)
        case "noteArticle" => parseNote(a, false)
        case "wordNote" => [wordNote(a)]
        case "sentenceNote" => [sentenceNote(a)]
        case "sentenceCollection" => [sentenceCollection(a)]
        case "mistakesNote" => [mistakesNote(a)]
        case "exampleKeys" => exampleKeys(a, true)
        case "missingExamples" => exampleKeys(a, false)
        case "paragraphMatches" => paragraphMatches(a)
        case "backupWords" => backupWords(a)
        case "restoreIds" => restoreIds(a)
        case "restoreCursor" => restoreCursor(a)
        case "recentRecalls" => recentRecalls(a)
        case "attemptDuration" => [attemptDuration(a)]
        case "sentenceNoteText" => [sentenceNoteText(a)]
        case "readingProgress" => readingProgress(a)
        case "transactionPlan" => transactionPlan(a[0])
        case "safetyFile" => [safetyFile(a[0])]
        case "upgradeStore" => upgradeStore(num(a[0]))
        case "migrationSource" => migrationSource(a)
        case "finishMigration" => finishMigration(a[0])
        case "replayHistory" => replayHistory(a)
        case "saveLearningPlan" => saveLearningPlan(a)
        case "flagWrites" => flagWrites(a)
        case "sessionWrites" => sessionWrites(a)
        case "recordWrites" => recordWrites(a)
        case "summaryWrites" => summaryWrites(a)
        case "undoWrites" => undoWrites(a)
        case "restoreWrites" => restoreWrites(a)
        case "removeArticle" => removeArticle(a)
        case "voiceIndex" => [voiceIndex(a).toString()]
        case "speechError" => [speechError(a)]
        case "speechRequest" => speechRequest(a)
        case "formIds" => formIds(a)
        case "dailyForm" => dailyForm(a)
        case "liveStudy" => liveStudy(a)
        case "recordingLimits" => recordingLimits()
        case "wavHeader" => wavHeader(num(a[0]))
        case "catalogAction" => catalogAction(a)
        case "lookupImport" => lookupImport(a)
        case "bookHeads" => bookHeads(a)
        case "bookItems" => prepareBookMembers(a)
        case "bookWrites" => bookWrites(a)
        case "reminderKind" => [reminderKind(a)]
        case "calendarMatches" => [flag(calendarMatches(a))]
        case "selectedDaily" => [selectedDaily(a)]
        case "excludePlan" => excludePlan(a)
        case "reminderPlan" => reminderPlan(a)
        case "wordQuery" => wordQuery(a)
        case "experienceWrites" => experienceWrites(a)
        case "restoreSteps" => restoreSteps(num(a[0]))
        case "experienceRestore" => experienceRestore(a)
        case "detachedSource" => detachedSource(a)
        case "initializeSteps" => initializeSteps()
        case "selectBook" => [selectBook(a)]
        case "snapshotQueries" => snapshotQueries()
        case "dailyOffset" => [dailyOffset(a)]
        case "startStudy" => startStudy(a)
        case "studySources" => studySources(a)
        case "saveArticle" => saveArticle(a)
        case "settingsWrites" => settingsWrites(a)
        case "enrichmentWrites" => enrichmentWrites(a)
        case "restoreBook" => restoreBook(a)
        case "restoreDefinitions" => restoreDefinitions(a)
        case "backupLinks" => backupLinks(a)
        case "sharedRecords" => sharedRecords(a)
        case "shareSource" => shareSource(a)
        case "hapticPattern" => hapticPattern(a)
        case "reportQuery" => reportQuery(a)
        case "learnedGroups" => learnedGroups(a)
        case "checkDocument" => checkDocument(a)
        case "documentText" => documentText(a)
        case "backupLayout" => backupLayout(a)
        case "backupBook" => [backupBook(a)]
        case "backupPage" => measuredBackupPage(a)
        case "voiceProbe" => voiceProbe(a)
        case "playbackPolicy" => [playbackPolicy(a)]
        case "liveCommand" => [liveCommand(a)]
        case "liveResult" => liveResult(a)
        case "captureCommand" => [captureCommand(a)]
        case "captureResult" => captureResult(a)
        case "playbackSequence" => playbackSequence(a[0])
        case "recordingCache" => recordingCache(a)
        case "readPolicy" => readPolicy(a)
        case "inputDocument" => inputDocument(a)
        case "importKind" => [importKind(a)]
        case "importedBookName" => [importedBookName(a)]
        case "backupFields" => checkBackupFields(a)
        case "backupCount" => checkBackupCount(a)
        case "storageRows" => storageRows(a)
        case "dictionaryHeader" => dictionaryHeader(a)
        case "distinctCandidates" => distinctCandidates(a)
        case "identityKeys" => identityKeys(a)
        case "practicePage" => practicePage(a)
        case "backupUnique" => backupUnique(a)
        case "restoreSettings" => restoreSettings(a)
        case "masteryIndices" => masteryIndices(a)
        case "bookPage" => checkBookPage(a)
        case "catalogRepair" => catalogRepair(a)
        case "dictionaryRead" => dictionaryRead(a)
        case "bookCount" => [bookIdentityCount(a).toString()]
        case "mappedStorage" => mappedStorage(a)
        case "restoreInventory" => restoreInventory(a)
        case "backupRowKeys" => checkBackupFields(a, keys: true)
        case "readingPage" => readingPage(a)
        case "sessionReviews" => currentReviews(a)
        case "libraryPage" => libraryPage(a)
        case _ => throw IllegalArgumentException("未知业务操作")
    }
}

// ArkUI text positions and existing saved offsets count UTF-16 code units.
func units(s: String): Int64 {
    var n: Int64 = 0
    for (b in s.toArray()) {
        if (b >= 240) { n += 2 } else if (b < 128 || b >= 192) { n++ }
    }
    return n
}

func clip(s: String, limit: Int64): String {
    if (s.size <= limit) { return s }
    var n: Int64 = 0
    for (i in 0..s.size) {
        let b = s[i]
        if (b >= 240) { n += 2 } else if (b < 128 || b >= 192) { n++ }
        if (n > limit) { return s[0..i] }
    }
    return s
}

func lower(s: String): String { s.toLower() }
func normalized(s: String): String { lower(s).replace("’", "'") }
func num(s: String): Int64 { Int64.parse(s) }
func flag(v: Bool): String { if (v) { "1" } else { "0" } }

func replaceMatches(re: Regex, s: String, replacement: (MatchData) -> String): String {
    let parts = ArrayList<String>()
    var cursor: Int64 = 0
    for (m in re.findAll(s, group: true)) {
        parts.add(s[cursor..m.matchPosition().start])
        parts.add(replacement(m))
        cursor = m.matchPosition().end
    }
    if (cursor == 0) { return s }
    parts.add(s[cursor..])
    return String.join(parts.toArray(), delimiter: "")
}

// The regex engine defaults to byte mode, including inside character classes.
func utfRe(s: String): Regex { Regex("(*UTF)" + s) }
