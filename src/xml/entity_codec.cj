package xslt_processor.xml

import std.convert.*


public func decodeEntities(input: String): String {
    let arr = input.toRuneArray()
    let size = arr.size
    var res = ""
    var i: Int64 = 0

    while (i < size) {
        if (arr[i].position() != 0x26) {
            res += arr[i].toString()
            i++
            continue
        }

        let start = i
        i++ // skip '&'

        // ---- Numeric entity ----
        if (i < size && arr[i].position() == 0x23) {
            i++ // skip '#'
            var isHex = false
            if (i < size && (arr[i].position() == 0x78 || arr[i].position() == 0x58)) {
                isHex = true
                i++
            }

            let numStart = i
            while (i < size) {
                let p = arr[i].position()
                let digit = if (isHex) {
                    (p >= 0x30 && p <= 0x39) ||
                    (p >= 0x61 && p <= 0x66) ||
                    (p >= 0x41 && p <= 0x46)
                } else {
                    (p >= 0x30 && p <= 0x39)
                }
                if (!digit) {
                    break
                }
                i++
            }
            let numEnd = i

            if (numEnd == numStart) {
                // no digits
                if (i < size && arr[i].position() == 0x3B) {
                    i++ // skip ';'
                }
                // output original sequence from start to i
                var j = start
                while (j < i) {
                    res += arr[j].toString()
                    j++
                }
            } else {
                // have digits
                var hasSemicolon = (i < size && arr[i].position() == 0x3B)
                if (hasSemicolon) {
                    i++ // skip ';'
                }

                // build number string
                var numStr = ""
                var j = numStart
                while (j < numEnd) {
                    numStr += arr[j].toString()
                    j++
                }
                let codePointOpt = if (isHex) {
                    Int64.tryParse(numStr, radix: 16)
                } else {
                    Int64.tryParse(numStr, radix: 10)
                }

                match(codePointOpt) {
                    case Some(cp) =>
                        let replOpt = lookupNumericEntity(cp)
                        match(replOpt) {
                            case Some(repl) =>
                                res += repl
                            case None =>
                                if (cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF)) {
                                    res += Rune(UInt32(cp)).toString()
                                } else {
                                    res += Rune(UInt32(0xFFFD)).toString()
                                }
                        }
                    case None =>
                        res += Rune(UInt32(0xFFFD)).toString()
                }

                if (!hasSemicolon) {
                    // keep i at current position (points to the character after digits)
                    // do not advance further
                }
            }
            continue
        }

        // ---- Named entity ----
        let nameStart = i
        while (i < size) {
            let r = arr[i]
            let p = r.position()
            let isAlphaNum = (p >= 0x30 && p <= 0x39) ||
                             (p >= 0x61 && p <= 0x7A) ||
                             (p >= 0x41 && p <= 0x5A)
            if (!isAlphaNum) {
                break
            }
            i++
        }
        let nameEnd = i

        if (i < size && arr[i].position() == 0x3B) {
            i++ // skip ';'
            // build name string
            var nameStr = ""
            var j = nameStart
            while (j < nameEnd) {
                nameStr += arr[j].toString()
                j++
            }
            let replOpt = lookupNamedEntity(nameStr, true)
            match(replOpt) {
                case Some(repl) =>
                    res += repl
                case None =>
                    var j = start
                    while (j < i) {
                        res += arr[j].toString()
                        j++
                    }
            }
            continue
        }

        // No semicolon – try longest valid prefix
        var found = false
        var len = nameEnd - nameStart
        while (len > 0) {
            // build subname
            var subName = ""
            var j = nameStart
            while (j < nameStart + len) {
                subName += arr[j].toString()
                j++
            }
            let opt = lookupNamedEntity(subName, false)
            match(opt) {
                case Some(repl) =>
                    res += repl
                    i = nameStart + len
                    found = true
                    break
                case None =>
                    len--
            }
        }

        if (!found) {
            // output whole '&...' sequence
            var j = start
            while (j < i) {
                res += arr[j].toString()
                j++
            }
        }
    }

    return res
}

public func escapeText(input: String): String {
    // 第一步：替换&为&amp;
    var result = input.replace("&", "&amp;")
    // 第二步：替换&amp;amp;为&amp;
    result = result.replace("&amp;amp;", "&amp;")
    // 第三步：替换<为&lt;
    result = result.replace("<", "&lt;")
    // 第四步：替换>为&gt;
    result = result.replace(">", "&gt;")
    return result
}

public func escapeAttribute(input: String): String {
    let escaped = escapeText(input)
    return escaped.replace("\"", "&quot;")
}
