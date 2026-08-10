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

public func xmlReadStartTag(runes: Array<Rune>, start: Int64, version: String): XmlParsedStartTag {
    func isXmlWhitespace(r: Rune): Bool {
        r == r' ' || r == r'\t' || r == r'\n' || r == r'\r'
    }

    let namePattern = if (version == "1.0") { XML10_NAME } else { XML11_NAME }

    var i = start + 1
    if (i >= runes.size) {
        throw IllegalArgumentException("Invalid XML start tag.")
    }

    // Parse tag name
    let nameStart = i
    while (i < runes.size && !isXmlWhitespace(runes[i]) && runes[i] != r'>' && !(runes[i] == r'/' && i + 1 < runes.size && runes[i + 1] == r'>')) {
        i++
    }
    if (i == nameStart) {
        throw IllegalArgumentException("Invalid XML start tag.")
    }
    let tagName = xmlRuneSlice(runes, nameStart, i)
    if (!xmlTokenMatchesWhole(namePattern, tagName)) {
        throw IllegalArgumentException("Invalid XML start tag.")
    }

    var attributes = ArrayList<XmlParsedAttribute>()
    var selfClosing = false

    while (true) {
        // Skip whitespace
        while (i < runes.size && isXmlWhitespace(runes[i])) {
            i++
        }
        if (i >= runes.size) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }

        if (runes[i] == r'>') {
            i++
            break
        }
        if (runes[i] == r'/' && i + 1 < runes.size && runes[i + 1] == r'>') {
            selfClosing = true
            i += 2
            break
        }

        // Parse attribute name
        let attrNameStart = i
        while (i < runes.size && !isXmlWhitespace(runes[i]) && runes[i] != r'=' && runes[i] != r'>' && !(runes[i] == r'/' && i + 1 < runes.size && runes[i + 1] == r'>')) {
            i++
        }
        if (i == attrNameStart) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        let attrName = xmlRuneSlice(runes, attrNameStart, i)
        if (!xmlTokenMatchesWhole(namePattern, attrName)) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }

        // Skip whitespace before '='
        while (i < runes.size && isXmlWhitespace(runes[i])) {
            i++
        }
        if (i >= runes.size || runes[i] != r'=') {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        i++

        // Skip whitespace after '='
        while (i < runes.size && isXmlWhitespace(runes[i])) {
            i++
        }
        if (i >= runes.size || (runes[i] != r'\'' && runes[i] != r'"')) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }

        // Parse attribute value
        let quoteRune = runes[i]
        i++
        let valueStart = i
        while (i < runes.size && runes[i] != quoteRune) {
            i++
        }
        if (i >= runes.size) {
            throw IllegalArgumentException("Invalid XML start tag.")
        }
        let rawValue = xmlRuneSlice(runes, valueStart, i)
        i++ // skip closing quote

        let decodedValue = decodeEntities(rawValue)
        attributes.add(XmlParsedAttribute(attrName, decodedValue))
    }

    XmlParsedStartTag(tagName, attributes, selfClosing, i)
}

public func xmlCopyNamespaces(source: HashMap<String, String>): HashMap<String, String> {
    return source.clone()
}

public func xmlResolveNamespace(name: String, attribute: Bool, namespaces: HashMap<String, String>): ?String {
    if (name.contains(":")) {
        let parts = name.split(":")
        let prefix = parts[0]
        namespaces.get(prefix)
    } else {
        if (attribute) {
            None
        } else {
            namespaces.get("")
        }
    }
}

public func parseXml(xml: String): XmlDocument {
    let runes = xml.toRuneArray()
    let htmlMode = xml.toAsciiUpper().startsWith("<!DOCTYPE HTML")
    let doc = XmlDocument()
    let nodeStack = ArrayList<XmlNode>()
    let nsStack = ArrayList<HashMap<String, String>>()
    let rootNs = HashMap<String, String>()
    rootNs["xml"] = "http://www.w3.org/XML/1998/namespace"
    rootNs["xmlns"] = "http://www.w3.org/2000/xmlns/"
    nsStack.add(rootNs)
    var version = "1.0"
    var i: Int64 = 0

    func findEnd(start: Int64, terminator: String): Int64 {
        var j = start
        while (j < runes.size) {
            if (xmlStartsWithAt(runes, j, terminator)) {
                return j
            }
            j++
        }
        runes.size
    }

    func appendCurrent(parent: XmlNode, node: XmlNode): Unit {
        parent.appendChild(node)
    }

    while (i < runes.size) {
        if (xmlStartsWithAt(runes, i, "<?")) {
            let end = findEnd(i + 2, "?>")
            if (end >= runes.size) {
                throw IllegalArgumentException("XML declaration is not closed")
            }
            let decl = xmlRuneSlice(runes, i + 2, end)
            if (decl.startsWith("xml")) {
                if (decl.contains("version")) {
                    if (decl.contains("1.0")) {
                        version = "1.0"
                    } else if (decl.contains("1.1")) {
                        version = "1.1"
                    } else {
                        throw IllegalArgumentException("XML VersionInfo has an unknown version number.")
                    }
                }
            }
            i = end + 2
        } else if (xmlStartsWithAt(runes, i, "<!--")) {
            let end = findEnd(i + 4, "-->")
            if (end >= runes.size) {
                throw IllegalArgumentException("Comment is not closed")
            }
            let comment = xmlRuneSlice(runes, i + 4, end)
            let node = doc.createComment(comment)
            if (nodeStack.size > 0) {
                appendCurrent(nodeStack[nodeStack.size - 1], node)
            } else {
                doc.appendChild(node)
            }
            i = end + 3
        } else if (xmlStartsWithAt(runes, i, "<![CDATA[")) {
            let end = findEnd(i + 9, "]]>")
            if (end >= runes.size) {
                throw IllegalArgumentException("CDATA is not closed")
            }
            let cdata = xmlRuneSlice(runes, i + 9, end)
            let node = doc.createCDATASection(cdata)
            if (nodeStack.size > 0) {
                appendCurrent(nodeStack[nodeStack.size - 1], node)
            } else {
                doc.appendChild(node)
            }
            i = end + 3
        } else if (xmlStartsWithAt(runes, i, "<!DOCTYPE")) {
            let end = findEnd(i + 9, ">")
            if (end >= runes.size) {
                throw IllegalArgumentException("DOCTYPE is not closed")
            }
            let dtd = xmlRuneSlice(runes, i + 9, end)
            let node = doc.createDTDSection(dtd)
            if (nodeStack.size > 0) {
                appendCurrent(nodeStack[nodeStack.size - 1], node)
            } else {
                doc.appendChild(node)
            }
            i = end + 1
        } else if (xmlStartsWithAt(runes, i, "</")) {
            let nameStart = i + 2
            var nameEnd = nameStart
            while (nameEnd < runes.size && runes[nameEnd] != r'>') {
                nameEnd++
            }
            if (nameEnd >= runes.size) {
                throw IllegalArgumentException("End tag is not closed")
            }
            let name = xmlRuneSlice(runes, nameStart, nameEnd)
            let namePattern = if (version == "1.0") { XML10_NAME } else { XML11_NAME }
            if (!xmlTokenMatchesWhole(namePattern, name)) {
                throw IllegalArgumentException("Invalid end tag name")
            }
            if (nodeStack.size == 0) {
                throw IllegalArgumentException("End tag without matching start tag")
            }
            let top = nodeStack[nodeStack.size - 1]
            if (top.nodeName != name) {
                throw IllegalArgumentException("Mismatched end tag")
            }
            nodeStack.remove(at: nodeStack.size - 1)
            nsStack.remove(at: nsStack.size - 1)
            i = nameEnd + 1
        } else if (xmlStartsWithAt(runes, i, "<")) {
            let tag = xmlReadStartTag(runes, i, version)
            let tagName = tag.name
            let tagAttributes = tag.attributes
            let selfClosing = tag.selfClosing
            let nextIndex = tag.nextIndex

            let currentNs = nsStack[nsStack.size - 1]
            let newNs = xmlCopyNamespaces(currentNs)
            for (attribute in tagAttributes) {
                let attrName = attribute.name
                let attrValue = attribute.value
                if (attrName == "xmlns") {
                    newNs[""] = attrValue
                } else if (attrName.startsWith("xmlns:")) {
                    let prefix = attrName[6..attrName.size]
                    newNs[prefix] = attrValue
                }
            }

            let nsResult = xmlResolveNamespace(tagName, false, newNs)
            let element: XmlNode = match (nsResult) {
                case Some(nsUri) => doc.createElementNS(nsUri, tagName)
                case None => doc.createElement(tagName)
            }

            for (attribute in tagAttributes) {
                let attrName = attribute.name
                let attrValue = attribute.value
                let attrNode: XmlNode
                if (attrName == "xmlns") {
                    attrNode = doc.createAttributeNS("http://www.w3.org/2000/xmlns/", attrName)
                } else if (attrName.startsWith("xmlns:")) {
                    attrNode = doc.createAttributeNS("http://www.w3.org/2000/xmlns/", attrName)
                } else {
                    let attrNsResult = xmlResolveNamespace(attrName, true, newNs)
                    attrNode = match (attrNsResult) {
                        case Some(nsUri) => doc.createAttributeNS(nsUri, attrName)
                        case None => doc.createAttribute(attrName)
                    }
                }
                attrNode.nodeValue = attrValue
                element.setAttributeNode(attrNode)
            }

            if (nodeStack.size > 0) {
                appendCurrent(nodeStack[nodeStack.size - 1], element)
            } else {
                doc.appendChild(element)
            }

            let lowerName = tagName.toAsciiLower()
            let isHtmlVoid = htmlMode && (lowerName == "hr" || lowerName == "link" || lowerName == "meta")
            if (!selfClosing && !isHtmlVoid) {
                nodeStack.add(element)
                nsStack.add(newNs)
            }
            i = nextIndex
        } else {
            let textStart = i
            var textEnd = textStart
            while (textEnd < runes.size && runes[textEnd] != r'<') {
                textEnd++
            }
            let rawText = xmlRuneSlice(runes, textStart, textEnd)
            let decodedText = decodeEntities(rawText)
            let textNode = doc.createTextNode(decodedText)
            if (nodeStack.size > 0) {
                appendCurrent(nodeStack[nodeStack.size - 1], textNode)
            } else {
                doc.appendChild(textNode)
            }
            i = textEnd
        }
    }
    doc
}
