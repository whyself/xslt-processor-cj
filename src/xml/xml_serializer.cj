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
    public let cdataSectionElements = ArrayList<String>()

    public init() {}
}

public func serializeXmlAttribute(attribute: XmlNode): String {
    " " + attribute.nodeName + "=\"" + escapeAttribute(attribute.nodeValue) + "\""
}

public func serializeText(node: XmlNode): String {
    match (node.nodeType) {
        case NodeType.Text | NodeType.CDataSection =>
            return node.nodeValue
        case NodeType.Document | NodeType.DocumentFragment | NodeType.Element =>
            var result = ""
            for (child in node.childNodes) {
                result = result + serializeText(child)
            }
            return result
        case _ =>
            return ""
    }
}

public func serializeMarkupNode(node: XmlNode, options: XmlSerializerOptions, html: Bool, depth: Int64): String {
    let voidSet = ["area","base","basefont","br","col","embed","frame","hr","img","input","isindex","link","meta","param","source","track","wbr"]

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
    func hasDocumentType(node: XmlNode): Bool {
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.DocumentType) {
                return true
            }
        }
        false
    }

    func getRootElementName(node: XmlNode): String {
        if (node.nodeType == NodeType.Element) {
            return node.nodeName
        }
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.Element) {
                return child.nodeName
            }
        }
        ""
    }

    var result = ""
    if (!options.omitXmlDeclaration) {
        result += "<?xml version=\"${options.version}\" encoding=\"${options.encoding}\""
        match (options.standalone) {
            case Some(true) => result += " standalone=\"yes\""
            case Some(false) => result += " standalone=\"no\""
            case None => ()
        }
        result += "?>"
        if (options.indent) {
            result += "\n"
        }
    }

    let hasDoctype = hasDocumentType(node)
    if (!hasDoctype && (options.doctypeSystem != None || options.doctypePublic != None)) {
        let rootName = getRootElementName(node)
        var doctype = "<!DOCTYPE ${rootName}"
        match (options.doctypePublic) {
            case Some(publicId) =>
                match (options.doctypeSystem) {
                    case Some(systemId) =>
                        doctype += " PUBLIC \"${publicId}\" \"${systemId}\""
                    case None =>
                        doctype += " PUBLIC \"${publicId}\""
                }
            case None =>
                match (options.doctypeSystem) {
                    case Some(systemId) =>
                        doctype += " SYSTEM \"${systemId}\""
                    case None => ()
                }
        }
        doctype += ">"
        result += doctype
        if (options.indent) {
            result += "\n"
        }
    }

    result += serializeMarkupNode(node, options, false, 0)
    result
}

public func serializeHtml(node: XmlNode, options: XmlSerializerOptions): String {
    let content = serializeMarkupNode(node, options, true, 0)
    let hasDoctype = options.doctypeSystem.isSome() || options.doctypePublic.isSome()
    var hasDocumentType = false
    for (child in node.childNodes) {
        if (child.nodeType == NodeType.DocumentType) {
            hasDocumentType = true
            break
        }
    }
    if (hasDoctype && !hasDocumentType) {
        var rootName = "html"
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.Element) {
                rootName = child.nodeName
                break
            }
        }
        var doctype = "<!DOCTYPE ${rootName}"
        match (options.doctypePublic) {
            case Some(publicId) =>
                doctype += " PUBLIC \"${publicId}\""
                match (options.doctypeSystem) {
                    case Some(systemId) => doctype += " \"${systemId}\""
                    case None => ()
                }
            case None =>
                match (options.doctypeSystem) {
                    case Some(systemId) => doctype += " SYSTEM \"${systemId}\""
                    case None => ()
                }
        }
        doctype += ">"
        if (options.indent) {
            return doctype + "\n" + content
        }
        return doctype + content
    }
    content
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
