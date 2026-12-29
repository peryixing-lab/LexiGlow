package lexicore

import std.convert.*
import std.collection.*

private let backupMax = 9007199254740991
private let timeMax = 8640000000000000
private let invalidControl = utfRe(#"[\x00-\x08\x0B\x0C\x0E-\x1F]"#)
// ECMAScript trim, including the byte order mark and excluding U+0085.
private let blankField = utfRe(#"^[\x09-\x0D\x20\x{a0}\x{1680}\x{2000}-\x{200a}\x{2028}\x{2029}\x{202f}\x{205f}\x{3000}\x{feff}]*$"#)

// The host tags JSON scalars before crossing the string-only bridge. Missing,
// null, strings and booleans must never be coerced to valid numbers.
private class BackupFields {
    let values: Array<String>
    var at: Int64 = 1

    init(values: Array<String>) { this.values = values }

    func take(): String {
        if (at >= values.size) { throw IllegalArgumentException("备份字段不完整") }
        at++
        values[at-1]
    }

    func integer(label: String, min!: Int64 = 0, max!: Int64 = backupMax): Int64 {
        let value = Int64.tryParse(take()) ?? -9007199254740992
        if (value < min || value > max) { throw IllegalArgumentException(label + "数值不正确") }
        value
    }

    func text(label: String, limit: Int64, required!: Bool = false): Int64 {
        let value = take()
        if (value.startsWith("s") && value.size <= limit*3+1) {
            let body = value[1..]
            let length = units(body)
            if (length <= limit && !(required && blankField.find(body).isSome()) && invalidControl.find(body).isNone()) {
                return length
            }
        }
        throw IllegalArgumentException(label + "文本不正确")
    }

    func boolean(label: String): Unit {
        let value = take()
        if (value != "T" && value != "F") { throw IllegalArgumentException(label + "格式不正确") }
    }

    func choice(label: String, allowed: Array<String>): Unit {
        let value = take()
        if (!value.startsWith("s") || !allowed.contains(value[1..])) { throw IllegalArgumentException(label + "不支持") }
    }

    func date(): Unit {
        let value = take()
        if (!value.startsWith("s")) { throw IllegalArgumentException("备份日期格式不正确") }
        validateDate(value[1..])
    }

    func row(key: String): Unit {
        match (key) {
            case "备份" =>
                if (take() != "sciying-learning-backup") {
                    throw IllegalArgumentException("这不是词萤学习备份；词书文件请使用「导入自定义词书」")
                }
                if (!["1","2","3","4","5"].contains(take())) {
                    throw IllegalArgumentException("不支持此备份版本，请更新词萤后再恢复")
                }
                integer("导出时间",max: timeMax)
                integer("词典版本")
            case "单词身份" =>
                integer("单词编号",min: 1)
                text("词头",120,required: true)
            case "自定义单词" =>
                if (values.size-at < 7) { throw IllegalArgumentException("备份字段不完整") }
                let id = Int64.tryParse(values[at]) ?? -9007199254740992
                if (id < -backupMax || id > backupMax || !values[at+1].startsWith("s")) {
                    throw IllegalArgumentException("自定义单词与单词身份不一致")
                }
                if (values[at+3] == "s") { at += 7 } else { row("单词") }
            case "单词" | "词书单词" =>
                integer("单词编号",min: 1)
                text("单词",120,required: true)
                text("音标",1000)
                text("释义",4000,required: true)
                text("例句",8000)
                text("例句翻译",8000)
                text("来源词书",160)
            case "词书" =>
                text("词书编号",160,required: true)
                text("词书名称",160,required: true)
                text("词书分类",100,required: true)
                text("词书说明",4000)
            case "学习设置" =>
                boolean("引导状态")
                text("当前词书",160,required: true)
                integer("每日单词目标",min: 1,max: 100)
                boolean("朗读设置")
                boolean("自动朗读")
                boolean("提醒设置")
                integer("提醒小时",max: 23)
                integer("提醒分钟",max: 59)
                choice("外观",["system","light","dark"])
                choice("学习偏好",["normal","exam"])
                text("英语基础",60)
                text("考试日期",20)
                boolean("拼写设置")
                boolean("振动设置")
            case "学习会话" =>
                integer("学习位置",max: 250)
                integer("已完成数量",max: 250)
                integer("开始时间",max: timeMax)
                choice("学习模式",["","today","quick","review","new","onboarding","mistake"])
            case "会话单词" => choice("单词学习类型",["new","review"])
            case "学习进度" =>
                integer("单词编号",min: 1)
                integer("记忆强度",max: 100)
                integer("复习等级",max: 100)
                integer("下次复习时间",max: timeMax)
                integer("上次复习时间",max: timeMax)
                let reviews = integer("复习次数")
                integer("错误次数",max: reviews)
                boolean("收藏")
                boolean("生词本")
                integer("犹豫次数")
                integer("作答耗时")
                integer("连续遗忘")
                integer("连续认识")
            case "每日计划" =>
                date()
                integer("新词目标")
                integer("复习目标")
                integer("已学新词")
                integer("已完成复习")
                integer("预计时间")
                choice("计划时间",["normal","busy","free"])
                integer("待复习量")
            case "每日统计" =>
                date()
                integer("每日新词数")
                let reviews = integer("每日复习数")
                integer("每日认识数",max: reviews)
                integer("每日学习时间")
            case "练习记录" =>
                integer("练习编号",min: 1)
                text("练习模式",60,required: true)
                let total = integer("练习题数")
                integer("练习正确数",max: total)
                integer("练习耗时")
                integer("练习完成时间",max: timeMax)
            case "逐词练习" =>
                text("逐词记录编号",160,required: true)
                integer("单词编号",min: 1)
                choice("练习类型",["meaning","spelling","dictation","cloze"])
                boolean("答题结果")
                boolean("提示记录")
                integer("答题时间",max: 3600000)
                integer("答题日期",max: timeMax)
            case "文章" =>
                integer("文章编号",min: 1)
                text("文章标题",80,required: true)
                text("文章正文",60000,required: true)
                integer("文章日期",max: timeMax)
            case "原句" =>
                text("原句编号",160,required: true)
                integer("单词编号",min: 1)
                integer("原句来源",min: -1000000)
                text("原句标题",80,required: true)
                text("原句位置",80,required: true)
                let length = text("收藏原句",2000,required: true)
                text("原句备注",500)
                integer("原句日期",max: timeMax)
                text("原句目标词形",80)
                integer("原句目标位置",min: -1,max: length)
                boolean("原句回忆开关")
            case "原句回忆记录" =>
                text("原句回忆编号",160,required: true)
                text("回忆原句编号",160,required: true)
                boolean("原句回忆结果")
                boolean("原句提示记录")
                integer("原句回忆耗时",max: 3600000)
                integer("原句回忆日期",max: timeMax)
            case "待补充词" =>
                text("待补充编号",140,required: true)
                text("待补充词头",80,required: true)
                let length = text("待补充原句",2000,required: true)
                integer("待补充来源",min: -1000000)
                text("待补充标题",80,required: true)
                text("待补充段落",80,required: true)
                text("待补充词形",80,required: true)
                integer("待补充位置",max: length)
                integer("待补充日期",max: timeMax)
            case "阅读文章" => integer("阅读文章",min: -1000000)
            case "阅读进度" =>
                let last = integer("段落数")
                integer("阅读位置",max: last)
                boolean("阅读完成")
                integer("阅读日期",max: timeMax)
            case "读后答案" =>
                let options = integer("选项数")
                integer("读后答案",min: -1,max: options-1)
            case "星光记录" =>
                date()
                date()
                text("星光原因",160,required: true)
            case "掌握记录" =>
                integer("单词编号",min: 1)
                integer("首次掌握时间",max: timeMax)
            case _ => throw IllegalArgumentException("未知备份字段")
        }
        ()
    }
}

func checkBackupFields(a: Array<String>, keys!: Bool = false): Array<String> {
    if (a.size >= 256) { reclaimBatchMemory() }
    let cursor = BackupFields(a)
    let keyed = match (a[0]) {
        case "词书单词" | "学习进度" | "每日计划" | "每日统计" | "练习记录" | "逐词练习" |
            "文章" | "星光记录" | "掌握记录" => true
        case _ => false
    }
    let output = ArrayList<String>()
    while (cursor.at < a.size) {
        let start = cursor.at
        cursor.row(a[0])
        if (keys && keyed) { output.add(a[start]) }
    }
    output.toArray()
}

func checkBackupCount(a: Array<String>): Array<String> {
    let limit = match (a[0]) {
        case "单词身份" | "自定义单词" | "完整词典" | "学习进度" | "练习记录" | "原句回忆记录" | "掌握记录" => 100000
        case "词书" | "阅读进度" => 1000
        case "词书单词" | "每日计划" | "每日统计" | "星光记录" => 50000
        case "学习会话单词" => 250
        case "回忆记录" | "逐词练习" => 300000
        case "文章" => 20
        case "原句" => 5000
        case "待补充词" => 500
        case "读后答案" => num(a[2])
        case _ => throw IllegalArgumentException("未知备份字段")
    }
    let count = num(a[1])
    if (count < 0 || count > limit) { throw IllegalArgumentException(a[0]+"缺失或数量过多") }
    []
}

private func historyNumber(v: Float64, label: String, min!: Int64 = 0, max!: Int64 = backupMax): Int64 {
    // The positive range check also excludes NaN before integer conversion.
    if (!(v >= Float64(min) && v <= Float64(max)) || Float64(Int64(v)) != v) {
        throw IllegalArgumentException(label + "数值不正确")
    }
    Int64(v)
}

func historyKind(kind: Float64, legacy: Bool, first: Bool, level: Int64): UInt8 {
    if (kind == 1.0) { return 49 }
    if (kind == 2.0) { return 50 }
    if (kind == 0.0 && legacy) { return if (first && level == 0) { 49 } else { 50 } }
    throw IllegalArgumentException("记录类型不支持")
}

// The first two doubles carry the version and last sorted ID of the previous
// page. Each row contains nine numbers, a type tag and the legacy first-seen
// flag. The result has one ASCII type tag per row. No pointer escapes this call.
@C
public func lg_history(src: CPointer<Float64>, size: Int64, dst: CPointer<CPointer<TextField>>): Int64 {
    try {
        if (size < 13 || size > 2818 || (size-2)%11 != 0) { throw IllegalArgumentException("回忆记录字段不完整") }
        let kinds = Array<UInt8>((size-2)/11,repeat: 0)
        unsafe {
            let legacy = historyNumber(src.read(0),"备份版本",min: 1,max: 5) < 3
            var previous = historyNumber(src.read(1),"记录编号")
            for (i in 0..kinds.size) {
                let row = src + 2 + i*11
                let id = historyNumber(row.read(0),"记录编号",min: 1)
                if (id == previous) { throw IllegalArgumentException("回忆记录有重复项") }
                if (id < previous) { throw IllegalArgumentException("回忆记录顺序不正确") }
                previous = id
                historyNumber(row.read(1),"单词编号",min: 1)
                historyNumber(row.read(2),"回忆结果",max: 2)
                historyNumber(row.read(3),"回忆时间",max: timeMax)
                historyNumber(row.read(4),"回忆耗时")
                let level = historyNumber(row.read(5),"原复习等级",max: 100)
                historyNumber(row.read(6),"新复习等级",max: 100)
                historyNumber(row.read(7),"原记忆强度",max: 100)
                historyNumber(row.read(8),"新记忆强度",max: 100)
                kinds[i] = historyKind(row.read(9),legacy,row.read(10) == 1.0,level)
            }
        }
        writeFields([String.fromUtf8(kinds)],dst)
        1
    } catch (e: Exception) {
        try { writeFields([e.message],dst) } catch (_: Exception) { return -1 }
        -1
    }
}
