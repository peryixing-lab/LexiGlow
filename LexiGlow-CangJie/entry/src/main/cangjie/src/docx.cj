package lexicore

import std.collection.*


// Only the synchronous call owns this borrowed Uint8Array view. No archive
// path is materialized on disk. Read little-endian fields without unaligned casts.
private class DocxArchive {
    private let data: CPointer<UInt8>
    private let length: Int64

    init(data: CPointer<UInt8>, length: Int64) {
        this.data = data
        this.length = length
    }

    private func check(offset: Int64, size: Int64): Unit {
        if (offset < 0 || size < 0 || offset > length-size) {
            throw IllegalArgumentException("DOCX 压缩目录损坏")
        }
    }

    private func u16(offset: Int64): Int64 {
        check(offset,2)
        unsafe { Int64(data.read(offset)) + 256*Int64(data.read(offset+1)) }
    }

    private func u32(offset: Int64): Int64 { u16(offset) + 65536*u16(offset+2) }

    private func nameAt(offset: Int64, size: Int64): String {
        check(offset,size)
        let bytes = Array<UInt8>(size, { i => unsafe { data.read(offset+i) } })
        String.fromUtf8(bytes).removePrefix("\u{feff}")
    }

    private func directoryEnd(): Int64 {
        var i = length-22
        while (i >= max(0,length-65557)) {
            if (u32(i) == 0x06054B50 && i+22+u16(i+20) == length) {
                if (u16(i+4) == 0 && u16(i+6) == 0) { return i }
                break
            }
            i--
        }
        throw IllegalArgumentException("DOCX 不是有效的单卷 Word 文档")
    }

    private func safeName(name: String): Bool {
        if (name.startsWith("/")) { return false }
        for (b in name.toArray()) { if (b < 32 || b == 92 || b == 58) { return false } }
        for (part in name.split("/")) { if (part == ".." || part == ".") { return false } }
        true
    }

    func document(): Array<String> {
        if (length < 22 || length > 5242880) { throw IllegalArgumentException("DOCX 文件为空、损坏或超过 5 MB") }
        let end = directoryEnd()
        let count = u16(end+10)
        let start = u32(end+16)
        if (count < 1 || count > 2000 || count != u16(end+8) || start+u32(end+12) != end) {
            throw IllegalArgumentException("DOCX 压缩目录过大或格式不支持")
        }
        var pos = start
        var total: Int64 = 0
        var found: Int64 = -1
        let names = HashSet<String>()
        for (_ in 0..count) {
            if (pos+46 > end || u32(pos) != 0x02014B50) { throw IllegalArgumentException("DOCX 压缩目录损坏") }
            let flags = u16(pos+8)
            let method = u16(pos+10)
            let compressed = u32(pos+20)
            let size = u32(pos+24)
            let nameSize = u16(pos+28)
            let next = pos+46+nameSize+u16(pos+30)+u16(pos+32)
            if (nameSize < 1 || nameSize > 1024 || next > end || (flags & 1) != 0 ||
                (method != 0 && method != 8) || size == 0xFFFFFFFF || compressed == 0xFFFFFFFF || u16(pos+34) != 0) {
                throw IllegalArgumentException("DOCX 使用了不支持的加密或压缩格式")
            }
            let name = nameAt(pos+46,nameSize)
            if (!safeName(name) || !names.add(name) || (u16(pos+40) & 0xF000) == 0xA000) {
                throw IllegalArgumentException("DOCX 含不安全的压缩路径")
            }
            total += size
            if (total > 20971520) { throw IllegalArgumentException("DOCX 解压内容超过 20 MB") }
            if (name == "word/document.xml") {
                if (size < 1 || size > 4194304 || compressed > 5242880) {
                    throw IllegalArgumentException("DOCX 正文超过 4 MB")
                }
                if (u32(pos+42)+30+nameSize+compressed > start) {
                    throw IllegalArgumentException("DOCX 正文位置不正确")
                }
                found = pos
            }
            pos = next
        }
        if (pos != end || found < 0 || !names.contains("[Content_Types].xml")) {
            throw IllegalArgumentException("DOCX 缺少 Word 正文，请使用 .docx 格式")
        }
        localEntry(found)
    }

    private func localEntry(pos: Int64): Array<String> {
        let offset = u32(pos+42)
        if (offset+30 > length || u32(offset) != 0x04034B50) {
            throw IllegalArgumentException("DOCX 压缩目录损坏")
        }
        let nameLength = u16(offset+26)
        let start = offset+30+nameLength+u16(offset+28)
        let compressed = u32(pos+20)
        let size = u32(pos+24)
        let method = u16(pos+10)
        let checksum = u32(pos+16)
        let flags = u16(pos+8)
        if (start+compressed > length || nameAt(offset+30,nameLength) != "word/document.xml" ||
            u16(offset+6) != flags || u16(offset+8) != method) {
            throw IllegalArgumentException("DOCX 压缩数据与目录不一致")
        }
        if ((flags & 8) == 0 && (u32(offset+18) != compressed || u32(offset+22) != size || u32(offset+14) != checksum)) {
            throw IllegalArgumentException("DOCX 正文校验失败")
        }
        if (method == 0 && compressed != size) { throw IllegalArgumentException("DOCX 正文大小不正确") }
        [start.toString(),compressed.toString(),size.toString(),method.toString(),checksum.toString()]
    }
}

@C
public func lg_docx(data: CPointer<UInt8>, length: Int64, dst: CPointer<CPointer<TextField>>): Int64 {
    try {
        let fields = DocxArchive(data,length).document()
        writeFields(fields,dst)
        fields.size
    } catch (e: Exception) {
        try { writeFields([e.message], dst) } catch (_: Exception) { return -1 }
        -1
    }
}
