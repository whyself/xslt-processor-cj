package xslt_processor.xml

/** 解码十进制、十六进制和命名字符实体。无法识别的内容保持原样。 */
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
        i++

        if (i < size && arr[i].position() == 0x23) {
            i++
            var isHex = false
            if (i < size && (arr[i].position() == 0x78 || arr[i].position() == 0x58)) {
                isHex = true
                i++
            }

            let numStart = i
            while (i < size) {
                let p = arr[i].position()
                let digit = if (isHex) {
                    (p >= 0x30 && p <= 0x39) || (p >= 0x61 && p <= 0x66) || (p >= 0x41 && p <= 0x46)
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
                if (i < size && arr[i].position() == 0x3B) {
                    i++
                }
                var j = start
                while (j < i) {
                    res += arr[j].toString()
                    j++
                }
            } else {
                let hasSemicolon = (i < size && arr[i].position() == 0x3B)
                if (hasSemicolon) {
                    i++
                }

                let radix: Int64 = if (isHex) {
                    16
                } else {
                    10
                }
                var codePoint: Int64 = 0
                var parseSucceeded = true
                var j = numStart
                while (j < numEnd) {
                    let p = arr[j].position()
                    let digit: Int64
                    if (p >= 0x30 && p <= 0x39) {
                        digit = Int64(p - 0x30)
                    } else if (p >= 0x61 && p <= 0x66) {
                        digit = Int64(p - 0x61 + 10)
                    } else {
                        digit = Int64(p - 0x41 + 10)
                    }
                    if (codePoint > (Int64.Max - digit) / radix) {
                        parseSucceeded = false
                        break
                    }
                    codePoint = codePoint * radix + digit
                    j++
                }
                let codePointOpt: ?Int64 = if (parseSucceeded) {
                    Some(codePoint)
                } else {
                    None
                }

                match (codePointOpt) {
                    case Some(cp) =>
                        let replOpt = lookupNumericEntity(cp)
                        match (replOpt) {
                            case Some(repl) => res += repl
                            case None =>
                                if (cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF)) {
                                    res += Rune(UInt32(cp)).toString()
                                } else {
                                    res += Rune(UInt32(0xFFFD)).toString()
                                }
                        }
                    case None => res += Rune(UInt32(0xFFFD)).toString()
                }
            }
            continue
        }

        let nameStart = i
        while (i < size) {
            let r = arr[i]
            let p = r.position()
            let isAlphaNum = (p >= 0x30 && p <= 0x39) || (p >= 0x61 && p <= 0x7A) || (p >= 0x41 && p <= 0x5A)
            if (!isAlphaNum) {
                break
            }
            i++
        }
        let nameEnd = i

        if (i < size && arr[i].position() == 0x3B) {
            i++
            var nameStr = ""
            var j = nameStart
            while (j < nameEnd) {
                nameStr += arr[j].toString()
                j++
            }
            let replOpt = lookupNamedEntity(nameStr, true)
            match (replOpt) {
                case Some(repl) => res += repl
                case None =>
                    var j = start
                    while (j < i) {
                        res += arr[j].toString()
                        j++
                    }
            }
            continue
        }

        // 没有分号时采用最长可识别名称。
        var found = false
        var len = nameEnd - nameStart
        while (len > 0) {
            var subName = ""
            var j = nameStart
            while (j < nameStart + len) {
                subName += arr[j].toString()
                j++
            }
            let opt = lookupNamedEntity(subName, false)
            match (opt) {
                case Some(repl) =>
                    res += repl
                    i = nameStart + len
                    found = true
                    break
                case None => len--
            }
        }

        if (!found) {
            var j = start
            while (j < i) {
                res += arr[j].toString()
                j++
            }
        }
    }

    return res
}

/** 转义 XML 文本内容，同时避免重复转义已有的 &amp;。 */
public func escapeText(input: String): String {
    var result = input.replace("&", "&amp;")
    result = result.replace("&amp;amp;", "&amp;")
    result = result.replace("<", "&lt;")
    result = result.replace(">", "&gt;")
    return result
}

/** 转义 XML 属性值。 */
public func escapeAttribute(input: String): String {
    let escaped = escapeText(input)
    return escaped.replace("\"", "&quot;")
}
