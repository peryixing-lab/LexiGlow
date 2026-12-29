package lexicore

import std.collection.*

// Header: relation, number of parent IDs, then parent IDs and referencing
// rows. Validating whole sets avoids one native call per practice record.
func backupLinks(a: Array<String>): Array<String> {
    let first = 2+num(a[1])
    let owners = HashSet<String>(a[2..first])
    match (a[0]) {
        case "session" =>
            if (owners.isEmpty()) { throw IllegalArgumentException("备份中没有词书") }
            if (owners.size != first-2) { throw IllegalArgumentException("备份含重复词书编号") }
            if (!owners.contains(a[first])) { throw IllegalArgumentException("备份当前词书不存在") }
            let index = num(a[first+1])
            if (index != num(a[first+2]) || index > a.size-first-3) {
                throw IllegalArgumentException("备份中的学习位置有误")
            }
            for (i in first+3..a.size) {
                if (!a[i].isEmpty() && !owners.contains(a[i])) {
                    throw IllegalArgumentException("学习会话引用的词书不存在")
                }
            }
        case "words" =>
            for (i in first..a.size) {
                if (!owners.contains(a[i])) {
                    throw IllegalArgumentException("备份缺少学习记录对应的单词，无法完整恢复；请在原设备重新导出")
                }
            }
        case "recalls" =>
            let seen = HashSet<String>()
            for (i in first..a.size : 2) {
                if (!seen.add(a[i])) { throw IllegalArgumentException("原句回忆记录有重复项") }
                if (!owners.contains(a[i+1])) { throw IllegalArgumentException("回忆记录对应的原句不存在") }
            }
        case "sentences" | "drafts" => checkSources(a,first,owners)
        case _ => throw IllegalArgumentException("备份引用类型无效")
    }
    []
}

// Length-prefix the key components. A separator can also occur in a stored
// paragraph key, in user prose or in a shared document.
private func component(s: String): String { s.size.toString()+":"+s }

private func checkSources(a: Array<String>, start: Int64, articles: HashSet<String>): Unit {
    checkSourceRows(a[0] == "drafts",(a.size-start)/7,
        { i => a[start+i] },{ i => articles.contains(a[start+i]) })
}

// Keep error precedence and composite keys identical for both transports.
func checkSourceRows(draft: Bool, count: Int64, field: (Int64) -> String, sourceExists: (Int64) -> Bool): Unit {
    let label = if (draft) { "待补充词" } else { "原句" }
    let ids = HashSet<String>()
    let keys = HashSet<String>()
    for (i in 0..count*7 : 7) {
        if (!ids.add(field(i))) { throw IllegalArgumentException(label+"有重复项") }
        let word = field(i+1)
        let source = field(i+2)
        if (source != "0" && !sourceExists(i+2)) {
            throw IllegalArgumentException(if (draft) { "待补充词来源不存在" } else { "原句来源文章不存在" })
        }
        let sentence = field(i+4)
        let target = field(i+5)
        let position = field(i+6)
        if (draft) {
            if (!storedDraft([sentence,target,position,word])) {
                throw IllegalArgumentException("待补充词形与原句位置不一致")
            }
        } else if (position == "-1") {
            if (!target.isEmpty()) { throw IllegalArgumentException("原句目标词缺少确认位置") }
        } else if (!storedTarget(sentence,target,position)) {
            throw IllegalArgumentException("原句目标词形与位置不一致")
        }
        let key = component(word)+component(source)+component(field(i+3))+sentence
        if (!keys.add(key)) { throw IllegalArgumentException(label+"来源有重复项") }
    }
}
