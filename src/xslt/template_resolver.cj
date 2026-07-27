package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*
/**
 * 按声明顺序筛选匹配模板。
 *
 * 这里不计算 priority 或 import precedence。XPath 只用于判断 matchPattern
 * 是否选中了当前输入节点，模板内容仍由 executeXsltTemplate 执行。
 */
public func xsltResolveMatchingTemplates(node: XmlNode, mode: ?String, filterByMode: Bool, firstOnly: Bool,
    templates: Array<XsltTemplateRule>, context: ExprContext, evaluator: (XPathExpression, ExprContext) -> XPathValue): Array<XsltTemplateRule> {
    // 内部辅助函数：判断给定 anchor 是否匹配表达式
    func matchesExpression(expr: XPathExpression, anchor: XmlNode, ctx: ExprContext): Bool {
        match (expr) {
            case Union(left, right) =>
                if (matchesExpression(left, anchor, ctx)) {
                    true
                } else {
                    matchesExpression(right, anchor, ctx)
                }
            case LocationPath(isAbsolute, steps) =>
                if (isAbsolute) {
                    // absolute: 只用原始 ctx 求值一次
                    let value = evaluator(expr, ctx)
                    match (value) {
                        case NodeSetValue(nodes) =>
                            // 从文档节点匹配绝对 child 路径时，使用根元素参与比较。
                            var found = false
                            for (n in nodes) {
                                if (n.id == node.id) {
                                    found = true
                                    break
                                }
                                if (node.nodeType == NodeType.Document) {
                                    for (rootElement in node.childNodes) {
                                        if (rootElement.nodeType == NodeType.Element) {
                                            if (n.id == rootElement.id) {
                                                found = true
                                            }
                                            break
                                        }
                                    }
                                    if (found) {
                                        break
                                    }
                                }
                            }
                            found
                        case _ => false
                    }
                } else {
                    // relative: 遍历祖先链
                    var current: ?XmlNode = Some(anchor)
                    var matched = false
                    while (true) {
                        match (current) {
                            case Some(cur) =>
                                let subCtx = context.clone(nodeList: Some([cur]), position: Some(0))
                                let value = evaluator(expr, subCtx)
                                match (value) {
                                    case NodeSetValue(nodes) => for (n in nodes) {
                                        if (n.id == node.id) {
                                            matched = true
                                            break
                                        }
                                    }
                                    case _ => () // 不匹配
                                }
                                if (matched) {
                                    break
                                }
                                current = cur.parentNode
                            case None => break
                        }
                    }
                    matched
                }
            case _ => false
        }
    }

    let result = ArrayList<XsltTemplateRule>()
    for (template in templates) {
        // 检查 matchPattern
        match (template.matchPattern) {
            case Some(expr) =>
                // 检查 mode
                if (filterByMode) {
                    if (template.mode != mode) {
                        continue
                    }
                }
                // 判断是否匹配
                if (matchesExpression(expr, node, context)) {
                    result.add(template)
                    if (firstOnly) {
                        break
                    }
                }
            case None => () // 跳过具名模板
        }
    }
    result.toArray()
}

/** call-template 按声明顺序返回第一个同名模板。 */
public func resolveNamedTemplate(
    name: String,
    stylesheet: Stylesheet
): ?XsltTemplateRule {
    if (name == "") {
        throw IllegalArgumentException("xsl:call-template requires attribute name.")
    }
    stylesheet.findNamedTemplate(name)
}

/**
 * 根部调度只返回第一条匹配模板，并在当前输入层级标记已经完成匹配。
 */
public func resolveFirstMatchedTemplate(
    node: XmlNode,
    stylesheet: Stylesheet,
    context: XsltContext
): ?XsltTemplateRule {
    if (context.baseTemplateMatched) {
        return None
    }

    let matches = xsltResolveMatchingTemplates(
        node,
        None,
        false,
        true,
        stylesheet.templates.toArray(),
        context.expressionContext,
        evaluateXPath
    )
    if (matches.isEmpty()) {
        None
    } else {
        context.baseTemplateMatched = true
        Some(matches[0])
    }
}

/** apply-templates 返回声明顺序中最后一条匹配模板。 */
public func resolveApplyTemplates(
    node: XmlNode,
    mode: ?String,
    stylesheet: Stylesheet,
    context: XsltContext
): Array<XsltTemplateRule> {
    let filterByMode = match (mode) {
        case Some(_) => true
        case None => false
    }
    let matches = xsltResolveMatchingTemplates(
        node,
        mode,
        filterByMode,
        false,
        stylesheet.templates.toArray(),
        context.expressionContext,
        evaluateXPath
    )
    if (matches.isEmpty()) {
        []
    } else {
        [matches[matches.size - 1]]
    }
}

/** 判断单个节点是否满足一条 match 模式，供 key 索引构建复用。 */
public func xsltPatternMatches(
    node: XmlNode,
    pattern: XPathExpression,
    context: ExprContext
): Bool {
    let source = XmlDocument().createElement("xsl:template")
    let rule = XsltTemplateRule(source, matchPattern: Some(pattern))
    !xsltResolveMatchingTemplates(
        node,
        None,
        false,
        true,
        [rule],
        context,
        evaluateXPath
    ).isEmpty()
}
