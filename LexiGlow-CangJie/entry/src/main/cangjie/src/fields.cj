package lexicore

import std.convert.*

// Counts come from the other runtime. Check a variable-length section before
// using it in a slice or multiplying by its stride.
private func section(value: String, maximum: Int64): Int64 {
    let n = Int64.tryParse(value) ?? -1
    if (n < 0 || n > maximum) { throw IllegalArgumentException("业务数据数量无效") }
    return n
}

func validateFields(action: String, a: Array<String>): Unit {
    let n = a.size
    let valid = match (action) {
        case "senses" | "articleBody" | "tokens" | "paragraphs" | "targets" | "docxLines" | "lookupKeys" |
            "cleanShared" | "sharedWords" | "audioMeaning" | "audioExample" | "wordInitial" | "readingWords" |
            "date" | "draftMeaning" | "bookName" | "launchTarget" | "decodedTarget" => n == 1
        case "meaning" | "containsCloze" | "sentence" | "recallMatches" |
            "noteName" | "noteTitle" | "noteArticle" => n == 2
        case "readingProgress" | "validTarget" | "mask" | "storedTarget" => n == 3
        case "readingReason" | "glow" | "practiceDuration" | "validateReminder" | "storedDraft" => n == 4
        case "sentenceNoteText" | "settings" | "reminderDecision" => n == 6
        case "recentRecalls" => n >= 1 && (n-1)%2 == 0
        case "attemptDuration" => n == 5
        case "sentenceNote" => n == 7
        case "challengeStep" => n == 8
        case "draft" => n == 9
        case "spelling" => n >= 2 && (if (a[1] == "hint" || a[1] == "letters") { n == 2 }
            else { n == 3 && (a[1] == "middle" || a[1] == "dictation") })
        case "cloze" => n >= 2 && (n-2)%5 == 0 && (a[0] != "-1" || n >= 7)
        case "challengeWords" | "legacyMastery" | "exampleKeys" | "missingExamples" => n%3 == 0
        case "dictionary" | "validateDictionary" | "validateWords" => n%4 == 0
        case "backupWords" | "lookupResults" => n%2 == 0
        case "alphabet" => n >= 1 && (n-1)%2 == 0
        case "nearestRow" => n >= 1
        case "readingFilter" => n >= 2 && n%2 == 0
        case "readingOrder" => n%7 == 0
        case "readingSummary" => n >= 1 && section(a[0],n-1) < n
        case "formatBook" => n >= 1 && (n-1)%5 == 0
        case "openBookTask" => n == 0
        case "closeBookTask" => n == 1
        case "bookTask" => n >= 1 && n <= 100002
        case "parseBook" => n >= 2 && ((a[0] == "json" && (n-2)%5 == 0) || (a[0] == "text" && n == 3))
        case "editableSlots" => n >= 4 && (n-4)%2 == 0
        case "fillDefinitions" => n%9 == 0
        case "searchMatches" => n >= 3 && (n-3)%2 == 0
        case "targetedIds" => true
        case "sentenceCollection" => n >= 1 && (n-1)%4 == 0
        case "mistakesNote" => n >= 1 && (n-1)%8 == 0
        case "wordNote" =>
            if (n < 15) { n == 9 } else {
                let rest = n-15-section(a[13],n-15)
                (rest-section(a[14],rest))%3 == 0
            }
        case "statistics" => n >= 3 && (n-3-section(a[2],n-3))%4 == 0
        case "restoreCursor" => n >= 2 && n <= 252
        case "restoreIds" => n >= 1 && n%2 == 1 && section(a[0], (n-1)/2) <= (n-1)/2
        case "paragraphMatches" => n >= 1 && (n-1-section(a[0],n-1))%2 == 0
        case "sentenceQueue" => n >= 4 && (n-4-5*section(a[3],(n-4)/5))%7 == 0
        case "transactionPlan" | "safetyFile" | "upgradeStore" => n == 1
        case "migrationSource" => n == 1 || n == 2
        case "finishMigration" => n == 1
        case "replayHistory" => n >= 14 && n <= 18446 && (n-14)%9 == 0
        case "saveLearningPlan" => n == 8
        case "flagWrites" => n == 3
        case "sessionWrites" => n == 1 || n == 2
        case "recordWrites" => n == 20
        case "summaryWrites" => n == 22
        case "undoWrites" => n == 36
        case "restoreWrites" => n == 0 || n == 2
        case "removeArticle" => n == 1
        case "voiceIndex" => n >= 1 && (n-1)%3 == 0
        case "speechError" | "speechRequest" => n == 3
        case "audioScript" => n%3 == 0
        case "formIds" => n >= 2 && (a[0] == "load" || a[0] == "merge" || a[0] == "add" || a[0] == "remove")
        case "dailyForm" => n == 4
        case "liveStudy" => n == 7
        case "recordingLimits" => n == 0
        case "wavHeader" => n == 1
        case "lookupImport" => n == 3
        case "catalogAction" => n >= 2
        case "bookHeads" => true
        case "bookItems" => n >= 2 && (n-2-section(a[1],n-2))%3 == 0
        case "bookWrites" => n >= 2 && match (a[0]) {
            case "version" => n == 2
            case "book" => n == 5
            case "rename" => n == 3
            case "identity" => n == 6
            case "edit" => n == 11
            case _ => false
        }
        case "reminderKind" => n == 4
        case "calendarMatches" => n >= 6
        case "selectedDaily" | "excludePlan" => n >= 1
        case "reminderPlan" => n == 3
        case "wordQuery" => n >= 2 && match (a[0]) {
            case "available" | "backup" | "dates" => n == 2
            case "single" | "unlearned" | "daily" | "challenge" | "spelling" => n == 3
            case "audio" => n == 4
            case "night" | "search" => n == 5
            case "due" => n == 6
            case "learned" => n == 6 || n == 8
            case _ => false
        }
        case "experienceWrites" => n >= 1 && match (a[0]) {
            case "memory" => n == 14
            case "updateMemory" | "attempt" => n == 8
            case "recall" => n == 12
            case "draft" => n == 11
            case "complete" => n == 13
            case "glow" => n == 4
            case "clearUndo" => n == 1
            case "position" | "reading" | "removeDraft" | "removeMemory" | "define" | "practice" => true
            case _ => false
        }
        case "experienceRestore" => n >= 1
        case "restoreSteps" => n == 1
        case "detachedSource" => n == 3
        case "initializeSteps" | "snapshotQueries" => n == 0
        case "selectBook" => n >= 2
        case "dailyOffset" => n == 2
        case "startStudy" | "saveArticle" | "restoreBook" => n == 4
        case "studySources" => n == 5
        case "settingsWrites" => n == 1
        case "enrichmentWrites" => n == 2 || (n >= 3 && (n-3-8*section(a[2],(n-3)/8))%3 == 0)
        case "restoreDefinitions" => n%6 == 0
        case "backupLinks" => n >= 2 && match (a[0]) {
            case "session" => n >= 5 && section(a[1],n-5) <= n-5
            case "words" => section(a[1],n-2) <= n-2
            case "recalls" => (n-2-section(a[1],n-2))%2 == 0
            case "sentences" | "drafts" => (n-2-section(a[1],n-2))%7 == 0
            case _ => false
        }
        case "sharedRecords" => true
        case "shareSource" => n == 2
        case "hapticPattern" => n == 3
        case "reportQuery" => n > 0 && match (a[0]) {
            case "analytics" => n == 5
            case "backupDictionary" => n <= 251
            case "sessionHistory" => n >= 2 && n <= 251
            case "summary" | "mistakes" => n == 3
            case "books" | "glow" | "mastered" | "words" | "extraWords" | "progress" | "records" | "plans" => n == 1
            case "due" | "days" | "history" | "constellation" | "practice" | "today" | "yesterday" => n == 2
            case _ => false
        }
        case "learnedGroups" => n >= 1 && section(a[0],(n-1)/2) <= (n-1)/2
        case "checkDocument" => n == 1
        case "documentText" => n >= 9 && n <= 4105 && (n-9)%4 == 0 && (a[0] == "page" || a[0] == "finish")
        case "backupLayout" => n == 7
        case "backupBook" => n == 5
        case "backupPage" => n >= 3
        case "liveResult" => n == 2
        case "voiceProbe" | "playbackPolicy" | "captureResult" => n == 4
        case "liveCommand" => n == 3
        case "captureCommand" => n == 8
        case "playbackSequence" => n == 1
        case "recordingCache" => true
        case "readPolicy" | "importKind" => n == 2
        case "inputDocument" | "importedBookName" => n == 4
        case "backupFields" => n >= 2
        case "backupCount" => n == 3
        case "storageRows" => n >= 2 && n <= 6502
        case "dictionaryHeader" => n == 3
        case "distinctCandidates" => n <= 8
        case "identityKeys" => n <= 2048
        case "practicePage" => n >= 2 && ["meanings","spellingWords","recent"].contains(a[0])
        case "backupUnique" => n >= 1 && n <= 300001
        case "restoreSettings" => n == 15 && a[0] == "学习设置"
        case "masteryIndices" => n <= 400000
        case "bookPage" => n > 0 && n <= 5120 && n%5 == 0
        case "catalogRepair" => n >= 1 && n%2 == 1 && section(a[0],(n-1)/2) <= (n-1)/2
        case "dictionaryRead" => n == 2
        case "bookCount" => n <= 50000
        case "mappedStorage" => n >= 1 && n <= 501
        case "restoreInventory" => n >= 1 && section(a[0],100000) < n
        case "backupRowKeys" => n >= 2
        case "readingPage" => n >= 1 && match (a[0]) {
            case "initial" => n >= 3
            case "person" => n >= 2
            case "link" => n >= 4 && (n-4)%3 == 0
            case "filter" | "practice" => n >= 3 && (n-3)%5 == 0
            case "sources" => true
            case "choices" => n == 3
            case _ => false
        }
        case "sessionReviews" => n >= 4 && section(a[3],100000) <= n-4 && (n-4-num(a[3]))%2 == 0
        case "libraryPage" => n >= 1 && match (a[0]) {
            case "books" => n >= 3
            case "preview" => true
            case "dates" => n >= 2 && n%2 == 0
            case _ => false
        }
        case _ => throw IllegalArgumentException("未知业务操作")
    }
    if (!valid) { throw IllegalArgumentException("业务数据字段不完整") }
}
