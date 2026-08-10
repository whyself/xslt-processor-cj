package xslt_processor

import xslt_processor.xml.*
import xslt_processor.xpath.*
import xslt_processor.xslt.*

private func serializeXsltResult(document: XmlDocument, stylesheet: Stylesheet): String {
    // 3.3.1 的 xsltProcess 使用 xmlTransformedText：不写 XML 声明，也不格式化缩进。
    stylesheet.output.omitXmlDeclaration = true
    stylesheet.output.indent = false
    let serializer = XmlSerializer(options: stylesheet.output)
    match (stylesheet.output.method) {
        case StylesheetOutputMethod.Xml => serializer.xml(document)
        case StylesheetOutputMethod.Html => serializer.html(document)
        case StylesheetOutputMethod.Text => serializer.text(document)
        case StylesheetOutputMethod.Custom(_) => serializer.xml(document)
    }
}

private func processAnalyzedStylesheet(
    inputSource: String,
    stylesheet: Stylesheet,
    parameters: Array<(String, XPathValue)>,
    cData: Bool,
    escape: Bool,
    selfClosingTags: Bool
): String {
    stylesheet.output.resolveCData = cData
    stylesheet.output.escapeTextContent = escape
    stylesheet.output.selfCloseEmptyElements = selfClosingTags
    let input = parseXml(inputSource)
    prepareXsltKeyEntries(input, stylesheet)
    let output = xsltTransformDocument(input, stylesheet, parameters)
    serializeXsltResult(output, stylesheet)
}

/**
 * 把 XML 和不含外部引用的 XSLT 字符串直接转换成输出字符串。
 *
 * include/import 存在时使用 processXsltWithResources。
 */
public func processXslt(
    inputSource: String,
    stylesheetSource: String,
    parameters!: Array<(String, XPathValue)> = [],
    cData!: Bool = true,
    escape!: Bool = true,
    selfClosingTags!: Bool = true
): String {
    let stylesheet = analyzeStylesheetDocument(parseXml(stylesheetSource))
    processAnalyzedStylesheet(inputSource, stylesheet, parameters, cData, escape, selfClosingTags)
}

/**
 * 使用 readResource 读取原始 href，展开 include/import 后完成转换。
 */
public func processXsltWithResources(
    inputSource: String,
    stylesheetSource: String,
    readResource: (String) -> String,
    parameters!: Array<(String, XPathValue)> = [],
    cData!: Bool = true,
    escape!: Bool = true,
    selfClosingTags!: Bool = true
): String {
    let stylesheet = loadStylesheet(stylesheetSource, readResource)
    processAnalyzedStylesheet(inputSource, stylesheet, parameters, cData, escape, selfClosingTags)
}
