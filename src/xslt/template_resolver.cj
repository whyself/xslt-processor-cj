package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

/**
 * 按 xslt-processor 3.3.1 的声明顺序筛选匹配模板。
 *
 * 这里不计算 priority 或 import precedence。XPath 只用于判断 matchPattern
 * 是否选中了当前输入节点，模板内容仍由 executeXsltTemplate 执行。
 */
public func xsltResolveMatchingTemplates(
    node: XmlNode,
    mode: ?String,
    filterByMode: Bool,
    firstOnly: Bool,
    templates: Array<XsltTemplateRule>,
    context: ExprContext,
    evaluator: (XPathExpression, ExprContext) -> XPathValue
): Array<XsltTemplateRule> {
    func modesEqual(a: ?String, b: ?String): Bool {
        match (a) {
            case Some(aValue) =>
                match (b) {
                    case Some(bValue) => aValue == bValue
                    case None => false
                }
            case None =>
                match (b) {
                    case Some(_) => false
                    case None => true
                }
        }
    }

    func containsNodeId(nodes: Array<XmlNode>, id: Int64): Bool {
        for (candidate in nodes) {
            if (candidate.id == id) {
                return true
            }
        }
        false
    }

    func firstElementChild(container: XmlNode): ?XmlNode {
        for (child in container.childNodes) {
            if (child.nodeType == NodeType.Element) {
                return Some(child)
            }
        }
        None
    }

    func evaluateRelative(
        pattern: XPathExpression,
        target: XmlNode,
        baseContext: ExprContext
    ): Bool {
        var current: ?XmlNode = Some(target)
        var searching = true
        var resultFound = false
        while (searching) {
            match (current) {
                case Some(anchor) =>
                    let anchorNodes: Array<XmlNode> = [anchor]
                    let anchorContext = baseContext.clone(nodeList: Some(anchorNodes), position: Some(0))
                    let result = evaluator(pattern, anchorContext)
                    var foundInResult = false
                    match (result) {
                        case NodeSetValue(nodes) =>
                            foundInResult = containsNodeId(nodes, target.id)
                        case _ => ()
                    }
                    if (foundInResult) {
                        resultFound = true
                        searching = false
                    } else {
                        current = anchor.parentNode
                    }
                case None =>
                    searching = false
            }
        }
        return resultFound
    }

    func matchesPattern(
        pattern: XPathExpression,
        target: XmlNode,
        baseContext: ExprContext
    ): Bool {
        match (pattern) {
            case Union(left, right) =>
                matchesPattern(left, target, baseContext) || matchesPattern(right, target, baseContext)
            case LocationPath(isAbsolute, _) =>
                if (isAbsolute) {
                    let result = evaluator(pattern, baseContext)
                    match (result) {
                        case NodeSetValue(nodes) =>
                            if (containsNodeId(nodes, target.id)) {
                                true
                            } else if (target.nodeType == NodeType.Document) {
                                match (firstElementChild(target)) {
                                    case Some(firstElement) =>
                                        containsNodeId(nodes, firstElement.id)
                                    case None => false
                                }
                            } else {
                                false
                            }
                        case _ => false
                    }
                } else {
                    evaluateRelative(pattern, target, baseContext)
                }
            case _ => false
        }
    }

    let matchedTemplates = ArrayList<XsltTemplateRule>()
    for (template in templates) {
        match (template.matchPattern) {
            case Some(pattern) =>
                var modeAccepted = true
                if (filterByMode) {
                    modeAccepted = modesEqual(template.mode, mode)
                }
                if (modeAccepted && matchesPattern(pattern, node, context)) {
                    matchedTemplates.add(template)
                    if (firstOnly) {
                        return matchedTemplates.toArray()
                    }
                }
            case None => ()
        }
    }
    return matchedTemplates.toArray()
}

/** call-template 按声明顺序返回第一个同名模板。 */
func resolveNamedTemplate(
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
func resolveFirstMatchedTemplate(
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
func resolveApplyTemplates(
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
func xsltPatternMatches(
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
