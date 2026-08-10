package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

/** 为一次转换建立 XPath 根上下文，并安装命名空间和外部参数。 */
public func xsltCreateExpressionContext(input: XmlDocument, namespaces: Array<StylesheetNamespace>, parameters: Array<(String, XPathValue)>): ExprContext {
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
func xsltValidateTransformReferences(stylesheet: Stylesheet): Unit {
    if (!stylesheet.references.isEmpty()) {
        throw IllegalStateException("External stylesheet references must be loaded before transform.")
    }
}

/** 在进入 AI 组合函数前，把 xsl:key 声明展开为本次输入文档的索引项。 */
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

/** 隔离 XSLT 组合测试与 XPath AI target 的传递评估依赖。 */
func xsltEvaluateExpression(expression: XPathExpression, context: ExprContext): XPathValue {
    evaluateXPath(expression, context)
}

/**
 * 组合已迁移的 Context、模板解析函数和指令调度函数，完成一次结果树转换。
 *
 * 本函数不重复实现 XPath、模板匹配或指令语义。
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
            match (template.matchPattern) {
                case Some(pattern) =>
                    match (xsltEvaluateExpression(pattern, expressionContext)) {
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
