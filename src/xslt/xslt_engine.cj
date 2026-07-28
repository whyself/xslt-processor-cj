package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*
/** 为一次转换建立 XPath 根上下文，并安装命名空间和外部参数。 */
public func xsltCreateExpressionContext(input: XmlDocument, namespaces: Array<StylesheetNamespace>,
    parameters: Array<(String, XPathValue)>): ExprContext {
    let context = ExprContext([input], root: Some(input))
    for (ns in namespaces) {
        context.setNamespace(ns.prefix, ns.uri)
    }
    for ((name, value) in parameters) {
        context.setVariable(name, value)
    }
    return context
}

/** 按声明顺序合并未命名的默认 xsl:decimal-format。 */
private func resolveDefaultDecimalFormat(stylesheet: Stylesheet): XPathDecimalFormatSettings {
    let settings = XPathDecimalFormatSettings()
    for (declaration in stylesheet.decimalFormats) {
        if (declaration.name.isSome()) {
            continue
        }
        match (declaration.decimalSeparator) {
            case Some(value) => settings.decimalSeparator = value
            case None => ()
        }
        match (declaration.groupingSeparator) {
            case Some(value) => settings.groupingSeparator = value
            case None => ()
        }
        match (declaration.infinity) {
            case Some(value) => settings.infinity = value
            case None => ()
        }
        match (declaration.minusSign) {
            case Some(value) => settings.minusSign = value
            case None => ()
        }
        match (declaration.nan) {
            case Some(value) => settings.nan = value
            case None => ()
        }
        match (declaration.percent) {
            case Some(value) => settings.percent = value
            case None => ()
        }
        match (declaration.perMille) {
            case Some(value) => settings.perMille = value
            case None => ()
        }
        match (declaration.zeroDigit) {
            case Some(value) => settings.zeroDigit = value
            case None => ()
        }
        match (declaration.digit) {
            case Some(value) => settings.digit = value
            case None => ()
        }
        match (declaration.patternSeparator) {
            case Some(value) => settings.patternSeparator = value
            case None => ()
        }
    }
    settings
}

/** include/import 必须在进入转换引擎前由资源层展开。 */
public func xsltValidateTransformReferences(stylesheet: Stylesheet): Unit {
    if (!stylesheet.references.isEmpty()) {
        throw IllegalStateException("External stylesheet references must be loaded before transform.")
    }
}

/** 为当前输入文档建立 xsl:key 索引。 */
public func prepareXsltKeyEntries(input: XmlDocument, stylesheet: Stylesheet): Unit {
    if (stylesheet.keys.isEmpty()) {
        return
    }

    let candidates = ArrayList<XmlNode>()
    func collect(node: XmlNode): Unit {
        candidates.add(node)
        for (attribute in node.attributes) {
            candidates.add(attribute)
        }
        for (child in node.childNodes) {
            collect(child)
        }
    }
    collect(input)

    let context = ExprContext([input], root: Some(input))
    for (namespace in stylesheet.namespaces) {
        context.setNamespace(namespace.prefix, namespace.uri)
    }
    for (declaration in stylesheet.keys) {
        for (candidate in candidates) {
            if (!xsltPatternMatches(candidate, declaration.matchPattern, context)) {
                continue
            }
            let nodeContext = context.clone(nodeList: Some([candidate]), position: Some(0))
            let value = evaluateXPath(declaration.use, nodeContext).stringValue()
            stylesheet.preparedKeyEntries.add(XsltKeyEntry(declaration.name, value, candidate))
        }
    }
}

/**
 * 使用已分析的样式表转换输入文档。
 */
public func xsltTransformDocument(input: XmlDocument, stylesheet: Stylesheet, parameters: Array<(String, XPathValue)>): XmlDocument {
    xsltValidateTransformReferences(stylesheet)

    let output = XmlDocument()

    let expressionContext = xsltCreateExpressionContext(input, stylesheet.namespaces.toArray(), parameters)
    expressionContext.xsltVersion = stylesheet.version
    expressionContext.decimalFormatSettings = resolveDefaultDecimalFormat(stylesheet)
    for (entry in stylesheet.preparedKeyEntries) {
        expressionContext.registerKey(entry.name, entry.value, entry.node)
    }

    let context = XsltContext(stylesheet, expressionContext, output)

    for (binding in stylesheet.globalBindings) {
        executeXsltNode(binding.sourceNode, context)
    }

    match (resolveFirstMatchedTemplate(input, stylesheet, context)) {
        case Some(template) =>
            // 模板上下文使用 match 表达式选中的节点，而不是发起调度的文档节点。
            match (template.matchPattern) {
                case Some(pattern) => match (evaluateXPath(pattern, expressionContext)) {
                    case XPathValue.NodeSetValue(nodes) =>
                        if (!nodes.isEmpty()) {
                            expressionContext.nodeList = nodes
                            expressionContext.position = 0
                        }
                    case _ => ()
                }
                case None => ()
            }
            executeXsltTemplate(template, context)
        case None => ()
    }

    output
}
