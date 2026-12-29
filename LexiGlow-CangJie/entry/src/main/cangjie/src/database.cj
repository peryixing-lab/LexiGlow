package lexicore

import std.collection.*

// Resolve both paths before opening the store. The caller can still roll
// back a failed native call without asking that call for recovery steps.
func transactionPlan(backup: String): Array<String> {
    match (backup) {
        case "1" => ["backup","begin","work","commit","rollback","restore"]
        case "0" => ["begin","work","commit","rollback"]
        case _ => throw IllegalArgumentException("事务参数无效")
    }
}

func safetyFile(name: String): String {
    if (name == "ciying.db") { "pre_restore.db" } else { name + ".pre_restore.db" }
}

// A statement consists of SQL, a binding signature and one value per
// signature character. All text, including JSON, stays in bound parameters.
class SqlBatch {
    private let values = ArrayList<String>()

    func write(sql: String, types: String, args: Array<String>): Unit {
        if (types.size != args.size) { throw IllegalArgumentException("数据库参数数量错误") }
        values.add(sql)
        values.add(types)
        values.add(all: args)
    }

    func write(sql: String): Unit { write(sql, "", []) }

    func marker(key: String, value: String): Unit {
        write("INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)", "ss", [key, value])
    }

    func saveSession(payload: String): Unit {
        write("INSERT OR REPLACE INTO study_session(id,payload) VALUES(1,?)", "s", [payload])
    }

    func result(): Array<String> { values.toArray() }
}

func upgradeStore(version: Int64): Array<String> {
    if (version < 0 || version > 6) { throw IllegalArgumentException("学习数据来自较新版本，请更新词萤后再打开") }
    let plan = SqlBatch()
    if (version == 6) { return [] }
    if (version == 0) {
        for (sql in baseSchema) { plan.write(sql) }
    } else if (version == 1) {
        for (column in ["word","phonetic","meaning","example","translation"]) {
            plan.write("ALTER TABLE word_book_item ADD COLUMN override_" + column + " TEXT")
        }
    }
    if (version < 3) {
        for (column in ["hesitation_count","last_response_ms","consecutive_failures","consecutive_known"]) {
            plan.write("ALTER TABLE word_progress ADD COLUMN " + column + " INTEGER NOT NULL DEFAULT 0")
        }
        plan.write("ALTER TABLE daily_plan ADD COLUMN backlog_count INTEGER NOT NULL DEFAULT 0")
        for (sql in schema3) { plan.write(sql) }
    }
    if (version < 4) { for (sql in schema4) { plan.write(sql) } }
    if (version < 5) { for (sql in schema5) { plan.write(sql) } }
    if (version < 6) { for (sql in schema6) { plan.write(sql) } }
    // user_version must commit with the DDL or be rolled back with it.
    plan.write("PRAGMA user_version = 6")
    return plan.result()
}
