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
            case Some(uri) => uri == XSLT_NAMESPACE_URI
            case None => match (node.prefix) {
                case Some(p) => p == "xsl"
                case None => false
            }
        }
    }
    func requiredAttribute(node: XmlNode, name: String): String {
        match (node.getAttribute(name)) {
            case Some(value) =>
                if (value.isEmpty()) {
                    throw IllegalArgumentException("xsl:${node.localName} requires attribute ${name}.")
                }
                value
            case None => throw IllegalArgumentException("xsl:${node.localName} requires attribute ${name}.")
        }
    }
    func processOutput(node: XmlNode, stylesheet: Stylesheet): Unit {
        let output = stylesheet.output
        match (node.getAttribute("method")) {
            case Some(m) =>
                if (m == "xml") {
                    output.method = StylesheetOutputMethod.Xml
                } else if (m == "html") {
                    output.method = StylesheetOutputMethod.Html
                } else if (m == "text") {
                    output.method = StylesheetOutputMethod.Text
                } else if (m != "") {
                    output.method = StylesheetOutputMethod.Custom(m)
                }
            case None => ()
        }
        match (node.getAttribute("version")) {
            case Some(v) => output.version = v
            case None => ()
        }
        match (node.getAttribute("encoding")) {
            case Some(v) => output.encoding = v
            case None => ()
        }
        match (node.getAttribute("omit-xml-declaration")) {
            case Some(v) =>
                if (v == "yes") {
                    output.omitXmlDeclaration = true
                } else if (v == "no") {
                    output.omitXmlDeclaration = false
                } else {
                    throw IllegalArgumentException("xsl:output attribute omit-xml-declaration must be yes or no.")
                }
            case None => ()
        }
        match (node.getAttribute("standalone")) {
            case Some(v) =>
                if (v == "yes") {
                    output.standalone = Some(true)
                } else if (v == "no") {
                    output.standalone = Some(false)
                } else {
                    throw IllegalArgumentException("xsl:output attribute standalone must be yes or no.")
                }
            case None => ()
        }
        match (node.getAttribute("doctype-public")) {
            case Some(v) => output.doctypePublic = Some(v)
            case None => ()
        }
        match (node.getAttribute("doctype-system")) {
            case Some(v) => output.doctypeSystem = Some(v)
            case None => ()
        }
        match (node.getAttribute("indent")) {
            case Some(v) =>
                if (v != "yes" && v != "no") {
                    throw IllegalArgumentException("xsl:output attribute indent must be yes or no.")
                }
                // indent 当前仅参与配置解析，序列化结果保持紧凑。
                output.indent = false
            case None => ()
        }
        match (node.getAttribute("cdata-section-elements")) {
            case Some(values) =>
                let runes = values.toRuneArray()
                var start: Int64 = -1
                var i: Int64 = 0
                while (i < runes.size) {
                    let r = runes[i]
                    if (r == r' ' || r == r'\t' || r == r'\r' || r == r'\n') {
                        if (start >= 0) {
                            let elementName = xmlRuneSlice(runes, start, i)
                            if (!elementName.isEmpty()) {
                                output.cdataSectionElements.add(elementName)
                            }
                            start = -1
                        }
                    } else {
                        if (start < 0) {
                            start = i
                        }
                    }
                    i += 1
                }
                if (start >= 0) {
                    let elementName = xmlRuneSlice(runes, start, runes.size)
                    if (!elementName.isEmpty()) {
                        output.cdataSectionElements.add(elementName)
                    }
                }
            case None => ()
        }
        match (node.getAttribute("media-type")) {
            case Some(v) => output.mediaType = Some(v)
            case None => ()
        }
    }
    func processDecimalFormat(node: XmlNode, stylesheet: Stylesheet): Unit {
        let nameExpr: ?String = node.getAttribute("name")
        let df = XsltDecimalFormat(name: nameExpr)
        match (node.getAttribute("decimal-separator")) {
            case Some(v) => df.decimalSeparator = Some(v)
            case None => ()
        }
        match (node.getAttribute("grouping-separator")) {
            case Some(v) => df.groupingSeparator = Some(v)
            case None => ()
        }
        match (node.getAttribute("infinity")) {
            case Some(v) => df.infinity = Some(v)
            case None => ()
        }
        match (node.getAttribute("minus-sign")) {
            case Some(v) => df.minusSign = Some(v)
            case None => ()
        }
        match (node.getAttribute("NaN")) {
            case Some(v) => df.nan = Some(v)
            case None => ()
        }
        match (node.getAttribute("percent")) {
            case Some(v) => df.percent = Some(v)
            case None => ()
        }
        match (node.getAttribute("per-mille")) {
            case Some(v) => df.perMille = Some(v)
            case None => ()
        }
        match (node.getAttribute("zero-digit")) {
            case Some(v) => df.zeroDigit = Some(v)
            case None => ()
        }
        match (node.getAttribute("digit")) {
            case Some(v) => df.digit = Some(v)
            case None => ()
        }
        match (node.getAttribute("pattern-separator")) {
            case Some(v) => df.patternSeparator = Some(v)
            case None => ()
        }
        stylesheet.decimalFormats.add(df)
    }
    let root = document.documentElement()
    match (root) {
        case None => throw IllegalArgumentException("Stylesheet document has no root element.")
        case Some(rootElement) =>
            // 单独传入 xsl:template 时，包装成等价的 1.0 stylesheet 统一分析。
            if (rootElement.localName == "template") {
                if (isXsltElement(rootElement)) {
                    let wrapped = XmlDocument()
                    let stylesheetElement = wrapped.createElementNS(
                        XSLT_NAMESPACE_URI,
                        "xsl:stylesheet"
                    )
                    stylesheetElement.setAttributeNS(
                        XMLNS_NAMESPACE_URI,
                        "xmlns:xsl",
                        XSLT_NAMESPACE_URI
                    )
                    stylesheetElement.setAttribute("version", "1.0")
                    stylesheetElement.appendChild(rootElement.cloneNode())
                    wrapped.appendChild(stylesheetElement)
                    return analyzeStylesheetDocument(wrapped)
                }
            }
            if (rootElement.localName != "stylesheet" && rootElement.localName != "transform") {
                throw IllegalArgumentException("The document root is not an XSLT stylesheet.")
            }
            if (!isXsltElement(rootElement)) {
                throw IllegalArgumentException("The document root is not an XSLT stylesheet.")
            }
            let versionAttr = rootElement.getAttribute("version")
            let version: String
            match (versionAttr) {
                case Some(v) =>
                    if (v != "1.0" && v != "2.0" && v != "3.0") {
                        throw IllegalArgumentException("XSLT version not defined or invalid: ${v}.")
                    }
                    version = v
                case None => throw IllegalArgumentException("XSLT version not defined or invalid: (none).")
            }
            let stylesheet = Stylesheet(document, version: version)
            for (attr in rootElement.attributes) {
                if (attr.nodeName == "xmlns") {
                    stylesheet.addNamespace("", attr.nodeValue)
                } else {
                    let isXmlnsPrefix = match (attr.prefix) {
                        case Some(prefix) => prefix == "xmlns"
                        case None => false
                    }
                    if (isXmlnsPrefix) {
                        stylesheet.addNamespace(attr.localName, attr.nodeValue)
                    }
                }
            }
            var order: Int64 = 0
            for (child in rootElement.childNodes) {
                if (child.nodeType != NodeType.Element) {
                    continue
                }
                if (!isXsltElement(child)) {
                    continue
                }
                let localName = child.localName
                if (localName == "template") {
                    let matchExpr: ?XPathExpression
                    let nameExpr: ?String
                    let modeExpr: ?String
                    let matchAttr = child.getAttribute("match")
                    let nameAttr = child.getAttribute("name")
                    match (matchAttr) {
                        case Some(m) =>
                            if (m != "") {
                                matchExpr = Some(parseXPath(m))
                            } else {
                                matchExpr = None
                            }
                        case None => matchExpr = None
                    }
                    match (nameAttr) {
                        case Some(n) =>
                            if (n != "") {
                                nameExpr = Some(n)
                            } else {
                                nameExpr = None
                            }
                        case None => nameExpr = None
                    }
                    if (matchExpr.isNone() && nameExpr.isNone()) {
                        throw IllegalArgumentException("xsl:template requires match or name.")
                    }
                    modeExpr = child.getAttribute("mode")
                    let rule = XsltTemplateRule(child, matchPattern: matchExpr, name: nameExpr, mode: modeExpr,
                        declarationOrder: order)
                    order += 1
                    for (inner in child.childNodes) {
                        if (inner.nodeType != NodeType.Element) {
                            continue
                        }
                        if (!isXsltElement(inner)) {
                            continue
                        }
                        if (inner.localName == "param") {
                            let paramName = requiredAttribute(inner, "name")
                            let paramSelect: ?XPathExpression
                            match (inner.getAttribute("select")) {
                                case Some(s) =>
                                    if (s != "") {
                                        paramSelect = Some(parseXPath(s))
                                    } else {
                                        paramSelect = None
                                    }
                                case None => paramSelect = None
                            }
                            rule.parameters.add(XsltBinding(inner, paramName, select: paramSelect, isParameter: true))
                        }
                    }
                    stylesheet.addTemplate(rule)
                } else if (localName == "variable" || localName == "param") {
                    let isParam = localName == "param"
                    let bindingName = requiredAttribute(child, "name")
                    let selectExpr: ?XPathExpression
                    match (child.getAttribute("select")) {
                        case Some(s) =>
                            if (s != "") {
                                selectExpr = Some(parseXPath(s))
                            } else {
                                selectExpr = None
                            }
                        case None => selectExpr = None
                    }
                    stylesheet.addGlobalBinding(XsltBinding(child, bindingName, select: selectExpr, isParameter: isParam))
                } else if (localName == "key") {
                    let keyName = requiredAttribute(child, "name")
                    let matchAttrValue = requiredAttribute(child, "match")
                    let useAttrValue = requiredAttribute(child, "use")
                    let matchExpr = parseXPath(matchAttrValue)
                    let useExpr = parseXPath(useAttrValue)
                    stylesheet.addKey(XsltKeyDeclaration(child, keyName, matchExpr, useExpr))
                } else if (localName == "include") {
                    let href = requiredAttribute(child, "href")
                    stylesheet.addReference(StylesheetReference(child, href, StylesheetReferenceKind.Include))
                } else if (localName == "import") {
                    let href = requiredAttribute(child, "href")
                    stylesheet.addReference(StylesheetReference(child, href, StylesheetReferenceKind.Import))
                } else if (localName == "output") {
                    processOutput(child, stylesheet)
                } else if (localName == "decimal-format") {
                    processDecimalFormat(child, stylesheet)
                } else {
                    throw IllegalArgumentException("Unsupported top-level XSLT declaration: ${localName}.")
                }
            }
            stylesheet
    }
}
