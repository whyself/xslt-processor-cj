package xslt_processor.xml

import std.collection.*
/** 开始标签中的一个属性，仅供 XML 解析过程使用。 */
public class XmlParsedAttribute {
    public let name: String
    public let value: String

    public init(name: String, value: String) {
        this.name = name
        this.value = value
    }
}

/** 已读取的开始标签及扫描结束位置。 */
public class XmlParsedStartTag {
    public let name: String
    public let attributes: ArrayList<XmlParsedAttribute>
    public let selfClosing: Bool
    public let nextIndex: Int64

    public init(
        name: String,
        attributes: ArrayList<XmlParsedAttribute>,
        selfClosing: Bool,
        nextIndex: Int64
    ) {
        this.name = name
        this.attributes = attributes
        this.selfClosing = selfClosing
        this.nextIndex = nextIndex
    }
}

public func xmlRuneSlice(runes: Array<Rune>, start: Int64, end: Int64): String {
    if (start < 0 || end > runes.size || start > end) {
        throw IllegalArgumentException("Invalid Rune range.")
    }
    let list = ArrayList<Rune>()
    for (i in start..end) {
        list.add(runes[i])
    }
    return String(list)
}

public func xmlStartsWithAt(runes: Array<Rune>, index: Int64, expected: String): Bool {
    if (index < 0 || index >= runes.size) {
        return false
    }
    let expectedRunes = expected.toRuneArray()
    if (index + expectedRunes.size > runes.size) {
        return false
    }
    for (i in 0..expectedRunes.size) {
        if (runes[index + i] != expectedRunes[i]) {
            return false
        }
    }
    return true
}

public func xmlReadStartTag(
    runes: Array<Rune>,
    start: Int64,
    version!: String = "1.0"
): XmlParsedStartTag {
    var i = start + 1
    let size = runes.size

    func isWs(c: Rune): Bool {
        c == r' ' || c == r'\t' || c == r'\n' || c == r'\r'
    }

    var tagNameEnd = i
    while (tagNameEnd < size && !isWs(runes[tagNameEnd]) && runes[tagNameEnd] != r'>' && runes[tagNameEnd] != r'/') {
        tagNameEnd++
    }
    if (tagNameEnd == i) {
        throw IllegalArgumentException("Invalid XML start tag.")
    }
    let tagName = xmlRuneSlice(runes, i, tagNameEnd)
    let namePattern = if (version == "1.1") {
        XML11_NAME
    } else {
        XML10_NAME
    }
    if (!xmlTokenMatchesWhole(namePattern, tagName)) {
        throw IllegalArgumentException("Invalid XML element name: ${tagName}.")
    }
    i = tagNameEnd

    var attributes = ArrayList<(String, String)>()
    var selfClosing = false

    while (i < size) {
        while (i < size && isWs(runes[i])) {
            i++
        }
        if (i >= size) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        if (runes[i] == r'>') {
            i++
            break
        }
        if (runes[i] == r'/') {
            if (i + 1 < size && runes[i + 1] == r'>') {
                selfClosing = true
                i += 2
                break
            } else {
                throw IllegalArgumentException("Invalid XML start tag.")
            }
        }

        var attrNameStart = i
        while (i < size && !isWs(runes[i]) && runes[i] != r'=' && runes[i] != r'>' && runes[i] != r'/') {
            i++
        }
        if (i == attrNameStart) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        let attrName = xmlRuneSlice(runes, attrNameStart, i)
        if (!xmlTokenMatchesWhole(namePattern, attrName)) {
            throw IllegalArgumentException("Invalid XML attribute name: ${attrName}.")
        }

        while (i < size && isWs(runes[i])) {
            i++
        }
        if (i >= size || runes[i] != r'=') {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        i++

        while (i < size && isWs(runes[i])) {
            i++
        }
        if (i >= size) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }

        let quoteChar = runes[i]
        if (quoteChar != r'\'' && quoteChar != r'"') {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        i++

        var valStart = i
        while (i < size && runes[i] != quoteChar) {
            i++
        }
        if (i >= size) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        let rawValue = xmlRuneSlice(runes, valStart, i)
        let decodedValue = decodeEntities(rawValue)
        attributes.add((attrName, decodedValue))
        i++
    }

    let attrsList = ArrayList<XmlParsedAttribute>()
    for ((name, value) in attributes) {
        attrsList.add(XmlParsedAttribute(name, value))
    }

    XmlParsedStartTag(tagName, attrsList, selfClosing, i)
}

public func xmlCopyNamespaces(source: HashMap<String, String>): HashMap<String, String> {
    source.clone()
}

public func xmlResolveNamespace(name: String, attribute: Bool, namespaces: HashMap<String, String>): ?String {
    let parts = name.split(":")
    if (parts.size > 1) {
        return namespaces.get(parts[0])
    } else {
        if (attribute) {
            return None
        } else {
            return namespaces.get("")
        }
    }
}

public func parseXml(xml: String): XmlDocument {
    let runes = xml.toRuneArray()
    let doc = XmlDocument()
    let rootNs = HashMap<String, String>()
    rootNs["xml"] = XML_NAMESPACE_URI
    rootNs["xmlns"] = XMLNS_NAMESPACE_URI
    let nsStack = ArrayList<HashMap<String, String>>()
    nsStack.add(rootNs)
    let nodeStack = ArrayList<XmlNode>()
    nodeStack.add(doc)
    var index: Int64 = 0
    var xmlVersion = "1.0"
    let voidElements = ["hr", "link", "meta"]
    var isHtml = xml.toAsciiUpper().startsWith("<!DOCTYPE HTML")

    while (index < runes.size) {
        if (xmlStartsWithAt(runes, index, "<!--")) {
            var end = index + 4
            while (end + 2 < runes.size) {
                if (runes[end] == r'-' && runes[end + 1] == r'-' && runes[end + 2] == r'>') {
                    break
                }
                end++
            }
            let innerStart = index + 4
            let innerEnd = end
            end += 3
            let data = xmlRuneSlice(runes, innerStart, innerEnd)
            let commentNode = doc.createComment(data)
            nodeStack[nodeStack.size - 1].appendChild(commentNode)
            index = end
        } else if (xmlStartsWithAt(runes, index, "<![CDATA[")) {
            var end = index + 9
            while (end + 2 < runes.size) {
                if (runes[end] == r']' && runes[end + 1] == r']' && runes[end + 2] == r'>') {
                    break
                }
                end++
            }
            let innerStart = index + 9
            let innerEnd = end
            end += 3
            let data = xmlRuneSlice(runes, innerStart, innerEnd)
            let cdataNode = doc.createCDATASection(data)
            nodeStack[nodeStack.size - 1].appendChild(cdataNode)
            index = end
        } else if (xmlStartsWithAt(runes, index, "<!DOCTYPE")) {
            var depth = 0
            var end = index + 9
            while (end < runes.size) {
                if (runes[end] == r'>') {
                    if (depth == 0) {
                        break
                    }
                    depth--
                } else if (runes[end] == r'<') {
                    depth++
                }
                end++
            }
            end++
            let slice = xmlRuneSlice(runes, index, end)
            if (slice.startsWith("<!DOCTYPE HTML")) {
                isHtml = true
            }
            let dtdNode = doc.createDTDSection(slice)
            doc.appendChild(dtdNode)
            index = end
        } else if (xmlStartsWithAt(runes, index, "<?") && !xmlStartsWithAt(runes, index, "</")) {
            var end = index + 2
            while (end + 1 < runes.size) {
                if (runes[end] == r'?' && runes[end + 1] == r'>') {
                    break
                }
                end++
            }
            let piStart = index + 2
            let piEnd = end
            end += 2
            if (piEnd - piStart >= 3) {
                let first = runes[piStart]
                let second = runes[piStart + 1]
                let third = runes[piStart + 2]
                if ((first == r'x' || first == r'X') && (second == r'm' || second == r'M') && (third == r'l' || third ==
                    r'L')) {
                    var version = ""
                    var vpos = piStart + 3
                    while (vpos + 7 <= piEnd) {
                        if (runes[vpos] == r'v' && runes[vpos + 1] == r'e' && runes[vpos + 2] == r'r' &&
                            runes[vpos + 3] == r's' && runes[vpos + 4] == r'i' && runes[vpos + 5] == r'o' &&
                            runes[vpos + 6] == r'n') {
                            var startVal = vpos + 7
                            while (startVal < piEnd && (runes[startVal] == r' ' || runes[startVal] == r'=')) {
                                startVal++
                            }
                            if (startVal < piEnd) {
                                let qt = runes[startVal]
                                if (qt == r'"' || qt == r'\'') {
                                    startVal++
                                    var endVal = startVal
                                    while (endVal < piEnd && runes[endVal] != qt) {
                                        endVal++
                                    }
                                    version = xmlRuneSlice(runes, startVal, endVal)
                                }
                            }
                            break
                        }
                        vpos++
                    }
                    if (version != "1.0" && version != "1.1") {
                        throw Exception("XML VersionInfo has an unknown version number.")
                    }
                    xmlVersion = version
                }
            }
            index = end
        } else if (xmlStartsWithAt(runes, index, "</")) {
            var nameStart = index + 2
            var nameEnd = nameStart
            while (nameEnd < runes.size && runes[nameEnd] != r'>') {
                nameEnd++
            }
            let tagName = xmlRuneSlice(runes, nameStart, nameEnd)
            let namePattern = if (xmlVersion == "1.1") {
                XML11_NAME
            } else {
                XML10_NAME
            }
            if (!xmlTokenMatchesWhole(namePattern, tagName)) {
                throw IllegalArgumentException("Invalid XML closing element name: ${tagName}.")
            }
            if (nodeStack.size > 1) {
                let top = nodeStack[nodeStack.size - 1]
                if (top.nodeName == tagName) {
                    nodeStack.remove(at: nodeStack.size - 1)
                    nsStack.remove(at: nsStack.size - 1)
                }
            }
            index = nameEnd + 1
        } else if (runes[index] == r'<') {
            let tagInfo = xmlReadStartTag(runes, index, version: xmlVersion)
            let tagName = tagInfo.name
            let attributes = tagInfo.attributes
            let selfClosing = tagInfo.selfClosing
            let nextIdx = tagInfo.nextIndex
            let isSelfClosing = selfClosing || (isHtml && voidElements.contains(tagName.toAsciiLower()))
            let parentNs = nsStack[nsStack.size - 1]
            let childNs = xmlCopyNamespaces(parentNs)
            let elementAttributes = ArrayList<XmlNode>()
            for (attr in attributes) {
                let attrName = attr.name
                let attrValue = attr.value
                if (attrName == "xmlns") {
                    childNs[""] = attrValue
                    let attrNode = doc.createAttributeNS(XMLNS_NAMESPACE_URI, attrName)
                    attrNode.nodeValue = attrValue
                    elementAttributes.add(attrNode)
                } else if (attrName.startsWith("xmlns:")) {
                    let parts = attrName.split(":")
                    let prefix = parts[1]
                    childNs[prefix] = attrValue
                    let attrNode = doc.createAttributeNS(XMLNS_NAMESPACE_URI, attrName)
                    attrNode.nodeValue = attrValue
                    elementAttributes.add(attrNode)
                } else {
                    let attrUriOpt = xmlResolveNamespace(attrName, true, childNs)
                    let attrUri = match (attrUriOpt) {
                        case Some(v) => v
                        case None => ""
                    }
                    let attrNode = if (attrUri.isEmpty()) {
                        doc.createAttribute(attrName)
                    } else {
                        doc.createAttributeNS(attrUri, attrName)
                    }
                    attrNode.nodeValue = attrValue
                    elementAttributes.add(attrNode)
                }
            }
            let elemUriOpt = xmlResolveNamespace(tagName, false, childNs)
            let elemUri = match (elemUriOpt) {
                case Some(v) => v
                case None => ""
            }
            let element = if (elemUri.isEmpty()) {
                doc.createElement(tagName)
            } else {
                doc.createElementNS(elemUri, tagName)
            }
            for (attrNode in elementAttributes) {
                element.setAttributeNode(attrNode)
            }
            nodeStack[nodeStack.size - 1].appendChild(element)
            if (!isSelfClosing) {
                nodeStack.add(element)
                nsStack.add(childNs)
            }
            index = nextIdx
        } else {
            let textStart = index
            while (index < runes.size && runes[index] != r'<') {
                index++
            }
            let text = xmlRuneSlice(runes, textStart, index)
            if (text.size > 0) {
                // 普通 XML 文本在进入 DOM 时保存解码后的值；序列化阶段再
                // 根据 escape 选项编码。CDATA 分支仍保持原始内容。
                let textNode = doc.createTextNode(decodeEntities(text))
                nodeStack[nodeStack.size - 1].appendChild(textNode)
            }
        }
    }
    return doc
}
