package xslt_processor.xml

import std.collection.*
/**
 * XML/HTML 序列化配置。
 *
 * 单独序列化 XML 时可以直接使用本类；XSLT 的 StylesheetOutput 继承本类，
 * 因此解析出的输出配置可以直接传给 XmlSerializer，不需要复制字段。
 */
public open class XmlSerializerOptions {
    public var version: String = "1.0"
    public var encoding: String = "UTF-8"
    public var omitXmlDeclaration: Bool = false
    public var standalone: ?Bool = None
    public var doctypePublic: ?String = None
    public var doctypeSystem: ?String = None
    public var indent: Bool = false
    public var selfCloseEmptyElements: Bool = true
    public var escapeTextContent: Bool = true
    public var resolveCData: Bool = true
    public let cdataSectionElements: ArrayList<String> = ArrayList<String>()

    public init() {}
}

public func serializeXmlAttribute(attribute: XmlNode): String {
    " " + attribute.nodeName + "=\"" + escapeAttribute(attribute.nodeValue) + "\""
}

public func serializeText(node: XmlNode): String {
    match (node.nodeType) {
        case NodeType.Text | NodeType.CDataSection => return node.nodeValue
        case NodeType.Document | NodeType.DocumentFragment | NodeType.Element =>
            var result = ""
            for (child in node.childNodes) {
                result = result + serializeText(child)
            }
            return result
        case _ => return ""
    }
}

public func serializeMarkupNode(node: XmlNode, options: XmlSerializerOptions, html: Bool, depth: Int64): String {
    let voidSet = ["area", "base", "basefont", "br", "col", "embed", "frame", "hr", "img", "input", "isindex", "link",
        "meta", "param", "source", "track", "wbr"]

    func indent(level: Int64): String {
        var s = ""
        var i = 0
        while (i < level) {
            s += "  "
            i++
        }
        s
    }

    func hasTextChild(n: XmlNode): Bool {
        for (c in n.childNodes) {
            if (c.nodeType == NodeType.Text || c.nodeType == NodeType.CDataSection) {
                return true
            }
        }
        false
    }

    func serializeChild(child: XmlNode, options: XmlSerializerOptions, html: Bool, depth: Int64, parent: XmlNode): String {
        if (child.nodeType == NodeType.Text) {
            if (html && (parent.nodeName == "script" || parent.nodeName == "style")) {
                return child.nodeValue
            }
            if (!child.escape || !options.escapeTextContent) {
                return child.nodeValue
            }
            if (!html) {
                let list = options.cdataSectionElements
                if (list.contains(parent.nodeName) || list.contains(parent.localName)) {
                    let safe = child.nodeValue.replace("]]>", "]]]]><![CDATA[>")
                    return "<![CDATA[" + safe + "]]>"
                }
            }
            return escapeText(child.nodeValue)
        }
        if (child.nodeType == NodeType.CDataSection) {
            if (html) {
                return child.nodeValue
            } else if (options.resolveCData) {
                return escapeText(child.nodeValue)
            } else {
                return "<![CDATA[" + child.nodeValue + "]]>"
            }
        }
        return serializeMarkupNode(child, options, html, depth)
    }

    if (node.nodeType == NodeType.Document || node.nodeType == NodeType.DocumentFragment) {
        var result = ""
        for (child in node.childNodes) {
            result += serializeMarkupNode(child, options, html, depth)
        }
        return result
    }

    if (node.nodeType == NodeType.Element) {
        var attrStr = ""
        for (attr in node.attributes) {
            attrStr += serializeXmlAttribute(attr)
        }
        let hasChildren = !node.childNodes.isEmpty()
        if (!hasChildren) {
            if (html) {
                if (voidSet.contains(node.nodeName)) {
                    return "<" + node.nodeName + attrStr + ">"
                } else if (options.selfCloseEmptyElements) {
                    return "<" + node.nodeName + attrStr + "/>"
                } else {
                    return "<" + node.nodeName + attrStr + "></" + node.nodeName + ">"
                }
            } else {
                if (options.selfCloseEmptyElements) {
                    return "<" + node.nodeName + attrStr + "/>"
                } else {
                    return "<" + node.nodeName + attrStr + "></" + node.nodeName + ">"
                }
            }
        }
        var content = ""
        let useIndent = options.indent && !hasTextChild(node)
        if (useIndent) {
            content += "\n"
            for (child in node.childNodes) {
                content += indent(depth + 1) + serializeChild(child, options, html, depth + 1, node) + "\n"
            }
            content += indent(depth)
        } else {
            for (child in node.childNodes) {
                content += serializeChild(child, options, html, depth + 1, node)
            }
        }
        return "<" + node.nodeName + attrStr + ">" + content + "</" + node.nodeName + ">"
    }

    if (node.nodeType == NodeType.Text) {
        if (!node.escape || !options.escapeTextContent) {
            return node.nodeValue
        }
        return escapeText(node.nodeValue)
    }

    if (node.nodeType == NodeType.CDataSection) {
        if (html) {
            return node.nodeValue
        } else if (options.resolveCData) {
            return escapeText(node.nodeValue)
        } else {
            return "<![CDATA[" + node.nodeValue + "]]>"
        }
    }

    if (node.nodeType == NodeType.Comment) {
        return "<!--" + node.nodeValue + "-->"
    }

    if (node.nodeType == NodeType.DocumentType) {
        if (node.nodeValue.startsWith("<!DOCTYPE")) {
            return node.nodeValue
        } else {
            return "<!DOCTYPE " + node.nodeValue + ">"
        }
    }

    if (node.nodeType == NodeType.ProcessingInstruction) {
        if (node.nodeValue.isEmpty()) {
            return "<?" + node.nodeName + "?>"
        } else {
            return "<?" + node.nodeName + " " + node.nodeValue + "?>"
        }
    }

    return ""
}

public func serializeXml(node: XmlNode, options: XmlSerializerOptions): String {
    var parts = ArrayList<String>()

    if (!options.omitXmlDeclaration) {
        var decl = "<?xml version=\"" + options.version + "\" encoding=\"" + options.encoding + "\""
        match (options.standalone) {
            case Some(sa) => decl = decl + " standalone=\"" + (if (sa) {
                "yes"
            } else {
                "no"
            }) + "\""
            case None => ()
        }
        decl = decl + "?>"
        parts.add(decl)
    }

    var hasDocType = false
    if (node.nodeType == NodeType.DocumentType) {
        hasDocType = true
    } else if (node.nodeType == NodeType.Document || node.nodeType == NodeType.DocumentFragment) {
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.DocumentType) {
                hasDocType = true
                break
            }
        }
    }

    if (!hasDocType && (options.doctypeSystem != None || options.doctypePublic != None)) {
        var rootName: String = ""
        if (node.nodeType == NodeType.Element) {
            rootName = node.nodeName
        } else if (node.nodeType == NodeType.Document || node.nodeType == NodeType.DocumentFragment) {
            for (child in node.childNodes) {
                if (child.nodeType == NodeType.Element) {
                    rootName = child.nodeName
                    break
                }
            }
        }

        if (!rootName.isEmpty()) {
            var doctype = "<!DOCTYPE " + rootName
            if (options.doctypePublic != None && options.doctypeSystem != None) {
                match (options.doctypePublic) {
                    case Some(pub) => match (options.doctypeSystem) {
                        case Some(sys) => doctype = doctype + " PUBLIC \"" + pub + "\" \"" + sys + "\""
                        case None => ()
                    }
                    case None => ()
                }
            } else if (options.doctypeSystem != None) {
                match (options.doctypeSystem) {
                    case Some(sys) => doctype = doctype + " SYSTEM \"" + sys + "\""
                    case None => ()
                }
            } else if (options.doctypePublic != None) {
                match (options.doctypePublic) {
                    case Some(pub) => doctype = doctype + " PUBLIC \"" + pub + "\""
                    case None => ()
                }
            }
            doctype = doctype + ">"
            parts.add(doctype)
        }
    }

    let content = serializeMarkupNode(node, options, false, 0)
    parts.add(content)

    if (parts.size == 0) {
        return ""
    }
    var sb = parts[0]
    for (i in 1..parts.size) {
        if (options.indent) {
            sb = sb + "\n" + parts[i]
        } else {
            sb = sb + parts[i]
        }
    }
    sb
}

public func serializeHtml(node: XmlNode, options: XmlSerializerOptions): String {
    var result = serializeMarkupNode(node, options, true, 0)
    var hasDocType = false
    for (child in node.childNodes) {
        if (child.nodeType == NodeType.DocumentType) {
            hasDocType = true
            break
        }
    }
    if (!hasDocType && (options.doctypePublic != None || options.doctypeSystem != None)) {
        var rootName = "html"
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.Element) {
                rootName = child.nodeName
                break
            }
        }
        var doctypeStr = "<!DOCTYPE " + rootName
        match (options.doctypePublic) {
            case Some(pub) =>
                doctypeStr += " PUBLIC \"" + pub + "\""
                match (options.doctypeSystem) {
                    case Some(sys) => doctypeStr += " \"" + sys + "\""
                    case None => ()
                }
            case None => match (options.doctypeSystem) {
                case Some(sys) => doctypeStr += " SYSTEM \"" + sys + "\""
                case None => ()
            }
        }
        doctypeStr += ">"
        if (options.indent) {
            result = doctypeStr + "\n" + result
        } else {
            result = doctypeStr + result
        }
    }
    result
}

/** 对外集中提供 XML、HTML 和纯文本三种输出方式。 */
public class XmlSerializer {
    public let options: XmlSerializerOptions

    public init(options!: XmlSerializerOptions = XmlSerializerOptions()) {
        this.options = options
    }

    public func xml(node: XmlNode): String {
        serializeXml(node, options)
    }

    public func html(node: XmlNode): String {
        serializeHtml(node, options)
    }

    public func text(node: XmlNode): String {
        serializeText(node)
    }
}
