package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

/**
 * 把已经由 parseXml 建立的 XSLT XML 树整理成 Stylesheet 规则表。
 *
 * 本文件只读取并分类样式表顶层声明，同时使用现有 parseXPath 预解析
 * match、select 和 use。模板内容仍保留在 sourceNode 中，供后续执行器读取。
 * 它不执行 XPath、模板、变量，也不加载 include/import 外部资源。
 */
public func analyzeStylesheetDocument(document: XmlDocument): Stylesheet {
    func isXsltElement(node: XmlNode): Bool {
        match (node.namespaceUri) {
            case Some(uri) => uri == "http://www.w3.org/1999/XSL/Transform"
            case None =>
                match (node.prefix) {
                    case Some(prefix) => prefix == "xsl"
                    case None => false
                }
        }
    }

    func requireAttribute(node: XmlNode, elementName: String, attributeName: String): String {
        match (node.getAttribute(attributeName)) {
            case Some(value) =>
                if (value.isEmpty()) {
                    throw IllegalArgumentException("xsl:${elementName} requires attribute ${attributeName}.")
                }
                value
            case None => throw IllegalArgumentException("xsl:${elementName} requires attribute ${attributeName}.")
        }
    }

    func parseYesNo(node: XmlNode, attributeName: String): Bool {
        match (node.getAttribute(attributeName)) {
            case Some(value) =>
                if (value == "yes") {
                    true
                } else if (value == "no") {
                    false
                } else {
                    throw IllegalArgumentException("xsl:output attribute ${attributeName} must be yes or no.")
                }
            case None => throw IllegalArgumentException("xsl:output attribute ${attributeName} must be yes or no.")
        }
    }

    func parseCdataSectionElements(node: XmlNode, output: StylesheetOutput): Unit {
        match (node.getAttribute("cdata-section-elements")) {
            case Some(value) =>
                let runes = value.toRuneArray()
                var start: Int64 = 0
                var index: Int64 = 0
                while (index < runes.size) {
                    let current = runes[index]
                    if (current == r' ' || current == r'\t' || current == r'\r' || current == r'\n') {
                        if (start < index) {
                            output.cdataSectionElements.add(xmlRuneSlice(runes, start, index))
                        }
                        start = index + 1
                    }
                    index++
                }
                if (start < runes.size) {
                    output.cdataSectionElements.add(xmlRuneSlice(runes, start, runes.size))
                }
            case None => ()
        }
    }

    func analyzeOutput(node: XmlNode, output: StylesheetOutput): Unit {
        match (node.getAttribute("method")) {
            case Some(method) =>
                if (method == "xml") {
                    output.method = StylesheetOutputMethod.Xml
                } else if (method == "html") {
                    output.method = StylesheetOutputMethod.Html
                } else if (method == "text") {
                    output.method = StylesheetOutputMethod.Text
                } else if (!method.isEmpty()) {
                    output.method = StylesheetOutputMethod.Custom(method)
                }
            case None => ()
        }
        match (node.getAttribute("version")) {
            case Some(version) => output.version = version
            case None => ()
        }
        match (node.getAttribute("encoding")) {
            case Some(encoding) => output.encoding = encoding
            case None => ()
        }
        match (node.getAttribute("omit-xml-declaration")) {
            case Some(_) => output.omitXmlDeclaration = parseYesNo(node, "omit-xml-declaration")
            case None => ()
        }
        match (node.getAttribute("standalone")) {
            case Some(_) => output.standalone = Some(parseYesNo(node, "standalone"))
            case None => ()
        }
        match (node.getAttribute("indent")) {
            case Some(_) => output.indent = parseYesNo(node, "indent")
            case None => ()
        }
        match (node.getAttribute("doctype-public")) {
            case Some(value) => output.doctypePublic = Some(value)
            case None => ()
        }
        match (node.getAttribute("doctype-system")) {
            case Some(value) => output.doctypeSystem = Some(value)
            case None => ()
        }
        match (node.getAttribute("media-type")) {
            case Some(value) => output.mediaType = Some(value)
            case None => ()
        }
        parseCdataSectionElements(node, output)
    }

    func analyzeDecimalFormat(node: XmlNode): XsltDecimalFormat {
        var nameExpr: ?String = None
        match (node.getAttribute("name")) {
            case Some(value) => nameExpr = Some(value)
            case None => ()
        }
        let format = XsltDecimalFormat(name: nameExpr)
        match (node.getAttribute("decimal-separator")) {
            case Some(value) => format.decimalSeparator = Some(value)
            case None => ()
        }
        match (node.getAttribute("grouping-separator")) {
            case Some(value) => format.groupingSeparator = Some(value)
            case None => ()
        }
        match (node.getAttribute("infinity")) {
            case Some(value) => format.infinity = Some(value)
            case None => ()
        }
        match (node.getAttribute("minus-sign")) {
            case Some(value) => format.minusSign = Some(value)
            case None => ()
        }
        match (node.getAttribute("NaN")) {
            case Some(value) => format.nan = Some(value)
            case None => ()
        }
        match (node.getAttribute("percent")) {
            case Some(value) => format.percent = Some(value)
            case None => ()
        }
        match (node.getAttribute("per-mille")) {
            case Some(value) => format.perMille = Some(value)
            case None => ()
        }
        match (node.getAttribute("zero-digit")) {
            case Some(value) => format.zeroDigit = Some(value)
            case None => ()
        }
        match (node.getAttribute("digit")) {
            case Some(value) => format.digit = Some(value)
            case None => ()
        }
        match (node.getAttribute("pattern-separator")) {
            case Some(value) => format.patternSeparator = Some(value)
            case None => ()
        }
        format
    }

    func analyzeTemplate(node: XmlNode, stylesheet: Stylesheet, order: Int64): Unit {
        let matchAttr = node.getAttribute("match")
        let nameAttr = node.getAttribute("name")
        var hasMatch = false
        match (matchAttr) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    hasMatch = true
                }
            case None => ()
        }
        var hasName = false
        match (nameAttr) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    hasName = true
                }
            case None => ()
        }
        if (!hasMatch && !hasName) {
            throw IllegalArgumentException("xsl:template requires match or name.")
        }
        var matchExpr: ?XPathExpression = None
        match (matchAttr) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    matchExpr = Some(parseXPath(value))
                }
            case None => ()
        }
        var nameExpr: ?String = None
        match (nameAttr) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    nameExpr = Some(value)
                }
            case None => ()
        }
        var modeExpr: ?String = None
        match (node.getAttribute("mode")) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    modeExpr = Some(value)
                }
            case None => ()
        }
        let rule = XsltTemplateRule(node, matchPattern: matchExpr, name: nameExpr, mode: modeExpr, declarationOrder: order)
        for (child in node.childNodes) {
            if (child.nodeType == NodeType.Element && isXsltElement(child) && child.localName == "param") {
                let paramName = requireAttribute(child, "param", "name")
                var selectExpr: ?XPathExpression = None
                match (child.getAttribute("select")) {
                    case Some(value) =>
                        if (!value.isEmpty()) {
                            selectExpr = Some(parseXPath(value))
                        }
                    case None => ()
                }
                rule.parameters.add(XsltBinding(child, paramName, select: selectExpr, isParameter: true))
            }
        }
        stylesheet.addTemplate(rule)
    }

    func analyzeBinding(node: XmlNode, stylesheet: Stylesheet, isParameter: Bool): Unit {
        let bindingName = requireAttribute(node, if (isParameter) { "param" } else { "variable" }, "name")
        var selectExpr: ?XPathExpression = None
        match (node.getAttribute("select")) {
            case Some(value) =>
                if (!value.isEmpty()) {
                    selectExpr = Some(parseXPath(value))
                }
            case None => ()
        }
        stylesheet.addGlobalBinding(XsltBinding(node, bindingName, select: selectExpr, isParameter: isParameter))
    }

    func analyzeKey(node: XmlNode, stylesheet: Stylesheet): Unit {
        let keyName = requireAttribute(node, "key", "name")
        let matchValue = requireAttribute(node, "key", "match")
        let useValue = requireAttribute(node, "key", "use")
        let matchExpr = parseXPath(matchValue)
        let useExpr = parseXPath(useValue)
        stylesheet.addKey(XsltKeyDeclaration(node, keyName, matchExpr, useExpr))
    }

    func analyzeReference(node: XmlNode, stylesheet: Stylesheet, kind: StylesheetReferenceKind): Unit {
        var elementName = "import"
        match (kind) {
            case StylesheetReferenceKind.Include => elementName = "include"
            case StylesheetReferenceKind.Import => elementName = "import"
        }
        let href = requireAttribute(node, elementName, "href")
        stylesheet.addReference(StylesheetReference(node, href, kind))
    }

    func analyzeRoot(root: XmlNode, document: XmlDocument): Stylesheet {
        if (!isXsltElement(root)) {
            throw IllegalArgumentException("The document root is not an XSLT stylesheet.")
        }
        if (root.localName != "stylesheet" && root.localName != "transform") {
            throw IllegalArgumentException("The document root is not an XSLT stylesheet.")
        }
        var version: String = ""
        match (root.getAttribute("version")) {
            case Some(value) => version = value
            case None => version = "(none)"
        }
        if (version != "1.0" && version != "2.0" && version != "3.0") {
            throw IllegalArgumentException("XSLT version not defined or invalid: ${version}.")
        }
        let stylesheet = Stylesheet(document, version: version)
        for (attribute in root.attributes) {
            if (attribute.nodeName == "xmlns") {
                stylesheet.addNamespace("", attribute.nodeValue)
            } else {
                match (attribute.prefix) {
                    case Some(prefix) =>
                        if (prefix == "xmlns") {
                            stylesheet.addNamespace(attribute.localName, attribute.nodeValue)
                        }
                    case None => ()
                }
            }
        }
        var order: Int64 = 0
        for (child in root.childNodes) {
            if (child.nodeType != NodeType.Element) {
                continue
            }
            if (!isXsltElement(child)) {
                continue
            }
            if (child.localName == "template") {
                analyzeTemplate(child, stylesheet, order)
                order++
            } else if (child.localName == "variable") {
                analyzeBinding(child, stylesheet, false)
            } else if (child.localName == "param") {
                analyzeBinding(child, stylesheet, true)
            } else if (child.localName == "key") {
                analyzeKey(child, stylesheet)
            } else if (child.localName == "include") {
                analyzeReference(child, stylesheet, StylesheetReferenceKind.Include)
            } else if (child.localName == "import") {
                analyzeReference(child, stylesheet, StylesheetReferenceKind.Import)
            } else if (child.localName == "output") {
                analyzeOutput(child, stylesheet.output)
            } else if (child.localName == "decimal-format") {
                stylesheet.decimalFormats.add(analyzeDecimalFormat(child))
            } else {
                throw IllegalArgumentException("Unsupported top-level XSLT declaration: ${child.localName}.")
            }
        }
        stylesheet
    }

    match (document.documentElement()) {
        case Some(root) =>
            if (isXsltElement(root) && root.localName == "template") {
                let wrapper = XmlDocument()
                let stylesheetElement = wrapper.createElementNS("http://www.w3.org/1999/XSL/Transform", "xsl:stylesheet")
                stylesheetElement.setAttribute("xmlns:xsl", "http://www.w3.org/1999/XSL/Transform")
                stylesheetElement.setAttribute("version", "1.0")
                stylesheetElement.appendChild(root.cloneNode())
                wrapper.appendChild(stylesheetElement)
                return analyzeRoot(stylesheetElement, wrapper)
            }
            analyzeRoot(root, document)
        case None => throw IllegalArgumentException("Stylesheet document has no root element.")
    }
}
