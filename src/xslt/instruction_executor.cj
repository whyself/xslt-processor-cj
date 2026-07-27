package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*
/** 展开属性值模板中的 XPath 表达式。 */
public func xsltExpandAttributeValueTemplate(value: String, context: ExprContext, parser: (String) -> XPathExpression,
    evaluator: (XPathExpression, ExprContext) -> XPathValue): String {
    let sb = StringBuilder()
    var i: Int64 = 0
    while (i < value.size) {
        let openOpt = value.indexOf("{", i)
        match (openOpt) {
            case None =>
                sb.append(value[i..])
                break
            case Some(openIdx) =>
                sb.append(value[i..openIdx])
                let nextOpenOpt = value.indexOf("{", openIdx + 1)
                let segmentEnd: Int64
                match (nextOpenOpt) {
                    case None => segmentEnd = value.size
                    case Some(nextOpen) => segmentEnd = nextOpen
                }
                let segment = value[(openIdx + 1)..segmentEnd]
                var closeCount: Int64 = 0
                var closePos: Int64 = -1
                var searchStart: Int64 = 0
                while (true) {
                    let posOpt = segment.indexOf("}", searchStart)
                    match (posOpt) {
                        case None => break
                        case Some(pos) =>
                            closeCount++
                            if (closePos == -1) {
                                closePos = pos
                            }
                            searchStart = pos + 1
                    }
                }
                if (closeCount == 1) {
                    let exprStr = segment[0..closePos]
                    let expr = parser(exprStr)
                    let result = evaluator(expr, context)
                    sb.append(result.stringValue())
                    if (closePos + 1 < segment.size) {
                        sb.append(segment[(closePos + 1)..])
                    }
                } else {
                    sb.append(segment)
                }
                i = segmentEnd
        }
    }
    return sb.toString()
}

/** 判断样式表中的普通文本节点是否应写入结果树。 */
public func xsltShouldOutputText(node: XmlNode): Bool {
    if (node.nodeType != NodeType.Text) {
        return false
    }
    for (c in node.nodeValue) {
        if (c != 32 && c != 9 && c != 13 && c != 10) {
            return true
        }
    }
    let parentOpt = node.parentNode
    match (parentOpt) {
        case Some(parent) =>
            if (parent.nodeType == NodeType.Element && parent.localName == "text") {
                let nsMatch = parent.namespaceUri == Some(XSLT_NAMESPACE_URI)
                let prefixMatch = parent.namespaceUri == None && parent.prefix == Some("xsl")
                if (nsMatch || prefixMatch) {
                    return true
                }
            }
            var current: ?XmlNode = parent
            while (true) {
                match (current) {
                    case Some(cur) =>
                        if (cur.nodeType == NodeType.Element) {
                            let spaceValOpt = cur.getAttribute("xml:space")
                            match (spaceValOpt) {
                                case Some(val) =>
                                    if (val == "preserve") {
                                        return true
                                    } else if (val == "default") {
                                        return false
                                    }
                                case None => ()
                            }
                        }
                        current = cur.parentNode
                    case None => return false
                }
            }
            return false
        case None => return false
    }
}

/** 把可选 select 统一成执行器可遍历的节点集合。 */
public func xsltResolveSelectedNodes(select: ?XPathExpression, fallback: Array<XmlNode>, context: ExprContext,
    evaluator: (XPathExpression, ExprContext) -> XPathValue): Array<XmlNode> {
    match (select) {
        case None => fallback
        case Some(expr) =>
            let value = evaluator(expr, context)
            match (value) {
                case NodeSetValue(nodes) => nodes
                case _ => throw IllegalStateException("XSLT select expression must return a node set.")
            }
    }
}

/** 比较两个 xsl:sort 键。 */
public func xsltCompareSortValues(left: XPathValue, right: XPathValue, dataType: String, order: String): Ordering {
    let cmp: Ordering
    if (dataType == "number") {
        let l = left.numberValue()
        let r = right.numberValue()
        if (l > r) {
            cmp = Ordering.GT
        } else if (l < r) {
            cmp = Ordering.LT
        } else {
            cmp = Ordering.EQ
        }
    } else {
        cmp = left.stringValue().compare(right.stringValue())
    }
    if (order == "descending") {
        match (cmp) {
            case Ordering.LT => return Ordering.GT
            case Ordering.GT => return Ordering.LT
            case _ => return cmp
        }
    } else {
        return cmp
    }
}

private class XsltSortSpec {
    let expression: XPathExpression
    let dataType: String
    let order: String

    init(expression: XPathExpression, dataType: String, order: String) {
        this.expression = expression
        this.dataType = dataType
        this.order = order
    }
}

/**
 * 执行一条已分析模板的内容。
 */

/** 同一组兄弟节点共享一个克隆作用域，保留声明顺序。 */
private func executeXsltChildren(parent: XmlNode, context: XsltContext): Unit {
    let childContext = context.cloneScope()
    for (child in parent.childNodes) {
        executeXsltNode(child, childContext)
    }
}

/** 执行普通结果节点或分派 XSLT 指令。 */
public func executeXsltNode(node: XmlNode, context: XsltContext): Unit {
    if (node.nodeType == NodeType.Element) {
        if (isXsltElement(node)) {
            executeXsltInstruction(node, context)
        } else {
            executeLiteralElement(node, context)
        }
    } else if (node.nodeType == NodeType.Text) {
        if (xsltShouldOutputText(node)) {
            appendText(node.nodeValue, context)
        }
    } else if (node.nodeType == NodeType.CDataSection || node.nodeType == NodeType.Comment) {
        // 普通 CDATA 和注释不直接复制；xsl:text 与 xsl:comment 由专用指令处理。
        ()
    } else {
        executeXsltChildren(node, context)
    }
}

/** 按 localName 稳定分派指令；未支持指令不会落入普通元素。 */
private func executeXsltInstruction(node: XmlNode, context: XsltContext): Unit {
    let name = node.localName
    if (name == "apply-templates") {
        executeApplyTemplates(node, context)
    } else if (name == "call-template") {
        executeCallTemplate(node, context)
    } else if (name == "value-of") {
        executeValueOf(node, context)
    } else if (name == "text") {
        executeText(node, context)
    } else if (name == "copy") {
        executeCopy(node, context)
    } else if (name == "copy-of") {
        executeCopyOf(node, context)
    } else if (name == "element") {
        executeElement(node, context)
    } else if (name == "attribute") {
        executeAttribute(node, context)
    } else if (name == "comment") {
        executeComment(node, context)
    } else if (name == "if") {
        executeIf(node, context)
    } else if (name == "choose") {
        executeChoose(node, context)
    } else if (name == "for-each") {
        executeForEach(node, context)
    } else if (name == "variable") {
        executeBinding(node, context, false, true)
    } else if (name == "param") {
        executeBinding(node, context, true, false)
    } else if (name == "with-param" || name == "when" || name == "otherwise" || name == "sort") {
        throw IllegalStateException("xsl:${name} can only be used by its parent instruction.")
    } else if (name == "apply-imports" || name == "attribute-set" || name == "fallback" || name == "message" || name ==
        "namespace-alias" || name == "number" || name == "preserve-space" || name == "processing-instruction" || name ==
        "strip-space") {
        throw IllegalStateException("Unsupported XSLT instruction: ${name}.")
    } else if (name == "stylesheet" || name == "transform" || name == "template" || name == "output" || name == "key" ||
        name == "decimal-format" || name == "include" || name == "import") {
        throw IllegalStateException("Stylesheet-level XSLT instruction cannot execute here: ${name}.")
    } else {
        throw IllegalStateException("Unsupported XSLT instruction: ${name}.")
    }
}

/** 引擎、apply-templates 和 call-template 共用的模板进入点。 */
public func executeXsltTemplate(
    template: XsltTemplateRule,
    context: XsltContext,
    mode!: ?String = None,
    inApplyTemplates!: Bool = false
): Unit {
    context.enterTemplate(
        template,
        mode: mode,
        inApplyTemplates: inApplyTemplates
    )
    try {
        executeXsltChildren(template.sourceNode, context)
        context.leaveTemplate()
    } catch (error: Exception) {
        context.leaveTemplate()
        throw error
    }
}

private func executeLiteralElement(node: XmlNode, context: XsltContext): Unit {
    let result = match (node.namespaceUri) {
        case Some(uri) => context.outputDocument.createElementNS(uri, node.nodeName)
        case None => context.outputDocument.createElement(node.nodeName)
    }
    for (attribute in node.attributes) {
        let value = expandAttributeValue(attribute.nodeValue, context)
        match (attribute.namespaceUri) {
            case Some(uri) => result.setAttributeNS(uri, attribute.nodeName, value)
            case None => result.setAttribute(attribute.nodeName, value)
        }
    }
    context.outputNode.appendChild(result)
    let nested = context.cloneWithOutput(result)
    nested.outputDepth++
    executeXsltChildren(node, nested)
}

private func executeValueOf(node: XmlNode, context: XsltContext): Unit {
    let expression = parseRequiredExpression(node, "select")
    appendText(evaluateXPath(expression, context.expressionContext).stringValue(), context)
}

private func executeText(node: XmlNode, context: XsltContext): Unit {
    let text = XPathValue.NodeSetValue([node]).stringValue()
    let result = context.outputDocument.createTransformedTextNode(text)
    match (node.getAttribute("disable-output-escaping")) {
        case Some(value) =>
            if (value == "yes") {
                result.escape = false
            }
        case None => ()
    }
    context.outputNode.appendChild(result)
}

private func executeIf(node: XmlNode, context: XsltContext): Unit {
    let test = parseRequiredExpression(node, "test")
    if (evaluateXPath(test, context.expressionContext).booleanValue()) {
        executeXsltChildren(node, context)
    }
}

private func executeChoose(node: XmlNode, context: XsltContext): Unit {
    var otherwiseNode: ?XmlNode = None
    for (child in node.childNodes) {
        if (child.nodeType != NodeType.Element) {
            continue
        }
        if (!isXsltElement(child)) {
            continue
        }
        if (child.localName == "when") {
            let test = parseRequiredExpression(child, "test")
            if (evaluateXPath(test, context.expressionContext).booleanValue()) {
                executeXsltChildren(child, context)
                return
            }
        } else if (child.localName == "otherwise") {
            otherwiseNode = Some(child)
        }
    }
    match (otherwiseNode) {
        case Some(otherwise) => executeXsltChildren(otherwise, context)
        case None => ()
    }
}

private func executeApplyTemplates(node: XmlNode, context: XsltContext): Unit {
    let select = parseOptionalExpression(node, "select")
    let fallback: Array<XmlNode> = match (context.expressionContext.currentNode()) {
        case Some(current) => current.childNodes.toArray()
        case None => []
    }
    let selected = xsltResolveSelectedNodes(
        select,
        fallback,
        context.expressionContext,
        evaluateXPath
    )
    let mode = nonEmptyAttribute(node, "mode")
    var position: Int64 = 0
    while (position < selected.size) {
        let current = selected[position]
        let selectedContext = context.cloneWithExpressionContext(
            selected,
            position: position
        )
        if (current.nodeType == NodeType.Text) {
            if (xsltShouldOutputText(current)) {
                appendText(current.nodeValue, selectedContext)
            }
        } else if (current.nodeType == NodeType.CDataSection) {
            appendText(current.nodeValue, selectedContext)
        } else if (current.nodeType != NodeType.Text) {
            let templates = resolveApplyTemplates(
                current,
                mode,
                context.stylesheet,
                selectedContext
            )
            for (template in templates) {
                executeXsltTemplate(
                    template,
                    selectedContext,
                    mode: mode,
                    inApplyTemplates: true
                )
            }
        }
        position++
    }
}

private func executeCallTemplate(node: XmlNode, context: XsltContext): Unit {
    let name = requiredAttribute(node, "name")
    let callContext = context.cloneScope()
    for (child in node.childNodes) {
        if (child.nodeType == NodeType.Element) {
            if (isXsltElement(child) && child.localName == "with-param") {
                executeBinding(child, callContext, false, true)
            }
        }
    }
    match (resolveNamedTemplate(name, context.stylesheet)) {
        case Some(template) => executeXsltTemplate(template, callContext)
        case None => ()
    }
}

private func executeBinding(
    node: XmlNode,
    context: XsltContext,
    isParameter: Bool,
    overrideValue: Bool
): Unit {
    let name = requiredAttribute(node, "name")
    let value: XPathValue
    if (!node.childNodes.isEmpty()) {
        let fragment = context.outputDocument.createDocumentFragment()
        executeXsltChildren(node, context.cloneWithOutput(fragment))
        value = XPathValue.NodeSetValue([fragment])
    } else {
        match (parseOptionalExpression(node, "select")) {
            case Some(expression) => value = evaluateXPath(expression, context.expressionContext)
            case None => value = XPathValue.StringValue("")
        }
    }
    if (isParameter && !overrideValue) {
        context.setParameterIfAbsent(name, value)
    } else {
        context.setVariable(name, value)
    }
}

private func executeForEach(node: XmlNode, context: XsltContext): Unit {
    let select = Some(parseRequiredExpression(node, "select"))
    let selected = xsltResolveSelectedNodes(
        select,
        [],
        context.expressionContext,
        evaluateXPath
    )
    let sorted = sortSelectedNodes(selected, node, context)
    var position: Int64 = 0
    while (position < sorted.size) {
        let loopContext = context.cloneWithExpressionContext(
            sorted,
            position: position
        ).cloneScope()
        executeForEachChildren(node, loopContext)
        position++
    }
}

private func executeForEachChildren(node: XmlNode, context: XsltContext): Unit {
    for (child in node.childNodes) {
        if (child.nodeType == NodeType.Element) {
            if (isXsltElement(child) && child.localName == "sort") {
                continue
            }
        }
        executeXsltNode(child, context)
    }
}

private func executeCopy(node: XmlNode, context: XsltContext): Unit {
    match (context.expressionContext.currentNode()) {
        case Some(source) => match (appendShallowCopy(source, context.outputNode, context.outputDocument)) {
            case Some(result) => executeXsltChildren(node, context.cloneWithOutput(result))
            case None => ()
        }
        case None => ()
    }
}

private func executeCopyOf(node: XmlNode, context: XsltContext): Unit {
    let expression = parseRequiredExpression(node, "select")
    let value = evaluateXPath(expression, context.expressionContext)
    match (value) {
        case XPathValue.NodeSetValue(nodes) => for (source in nodes) {
            appendDeepCopy(source, context.outputNode, context.outputDocument)
        }
        case _ => appendText(value.stringValue(), context)
    }
}

private func executeElement(node: XmlNode, context: XsltContext): Unit {
    let name = expandAttributeValue(requiredAttribute(node, "name"), context)
    let result = match (nonEmptyAttribute(node, "namespace")) {
        case Some(uri) => context.outputDocument.createElementNS(uri, name)
        case None => context.outputDocument.createElement(name)
    }
    context.outputNode.appendChild(result)
    executeXsltChildren(node, context.cloneWithOutput(result))
}

private func executeAttribute(node: XmlNode, context: XsltContext): Unit {
    let name = expandAttributeValue(requiredAttribute(node, "name"), context)
    let fragment = context.outputDocument.createDocumentFragment()
    executeXsltChildren(node, context.cloneWithOutput(fragment))
    let value = XPathValue.NodeSetValue([fragment]).stringValue()
    match (nonEmptyAttribute(node, "namespace")) {
        case Some(uri) => context.outputNode.setAttributeNS(uri, name, value)
        case None => context.outputNode.setAttribute(name, value)
    }
}

private func executeComment(node: XmlNode, context: XsltContext): Unit {
    let fragment = context.outputDocument.createDocumentFragment()
    executeXsltChildren(node, context.cloneWithOutput(fragment))
    let value = XPathValue.NodeSetValue([fragment]).stringValue()
    context.outputNode.appendChild(context.outputDocument.createComment(value))
}

private func sortSelectedNodes(
    nodes: Array<XmlNode>,
    instruction: XmlNode,
    context: XsltContext
): Array<XmlNode> {
    let specs = ArrayList<XsltSortSpec>()
    for (child in instruction.childNodes) {
        if (child.nodeType == NodeType.Element) {
            if (isXsltElement(child) && child.localName == "sort") {
                let expression = parseRequiredExpression(child, "select")
                let dataType = match (nonEmptyAttribute(child, "data-type")) {
                    case Some(value) => value
                    case None => "text"
                }
                let order = match (nonEmptyAttribute(child, "order")) {
                    case Some(value) => value
                    case None => "ascending"
                }
                specs.add(XsltSortSpec(expression, dataType, order))
            }
        }
    }
    if (specs.isEmpty() || nodes.size < 2) {
        return nodes
    }

    let sorted = ArrayList<XmlNode>()
    for (node in nodes) {
        var insertAt = sorted.size
        while (insertAt > 0) {
            if (compareSortNodes(node, sorted[insertAt - 1], specs, context) != Ordering.LT) {
                break
            }
            insertAt--
        }
        sorted.add(node, at: insertAt)
    }
    sorted.toArray()
}

private func compareSortNodes(
    left: XmlNode,
    right: XmlNode,
    specs: ArrayList<XsltSortSpec>,
    context: XsltContext
): Ordering {
    for (spec in specs) {
        let leftContext = context.expressionContext.createChild([left])
        let rightContext = context.expressionContext.createChild([right])
        let comparison = xsltCompareSortValues(
            evaluateXPath(spec.expression, leftContext),
            evaluateXPath(spec.expression, rightContext),
            spec.dataType,
            spec.order
        )
        if (comparison != Ordering.EQ) {
            return comparison
        }
    }
    Ordering.EQ
}

private func appendShallowCopy(
    source: XmlNode,
    destination: XmlNode,
    document: XmlDocument
): ?XmlNode {
    if (source.nodeType == NodeType.Element) {
        let copy = match (source.namespaceUri) {
            case Some(uri) => document.createElementNS(uri, source.nodeName)
            case None => document.createElement(source.nodeName)
        }
        match (source.namespaceUri) {
            case Some(uri) => copy.setAttribute("xmlns", uri)
            case None => ()
        }
        destination.appendChild(copy)
        return Some(copy)
    }
    if (source.nodeType == NodeType.Text) {
        destination.appendChild(document.createTextNode(source.nodeValue))
    } else if (source.nodeType == NodeType.CDataSection) {
        destination.appendChild(document.createCDATASection(source.nodeValue))
    } else if (source.nodeType == NodeType.Comment) {
        destination.appendChild(document.createComment(source.nodeValue))
    } else if (source.nodeType == NodeType.Attribute) {
        destination.setAttribute(source.nodeName, source.nodeValue)
    }
    None
}

private func appendDeepCopy(
    source: XmlNode,
    destination: XmlNode,
    document: XmlDocument
): Unit {
    if (source.nodeType == NodeType.Document || source.nodeType == NodeType.DocumentFragment) {
        for (child in source.childNodes) {
            appendDeepCopy(child, destination, document)
        }
        return
    }
    match (appendShallowCopy(source, destination, document)) {
        case Some(copy) =>
            for (attribute in source.attributes) {
                match (attribute.namespaceUri) {
                    case Some(uri) => copy.setAttributeNS(uri, attribute.nodeName, attribute.nodeValue)
                    case None => copy.setAttribute(attribute.nodeName, attribute.nodeValue)
                }
            }
            for (child in source.childNodes) {
                appendDeepCopy(child, copy, document)
            }
        case None => ()
    }
}

private func expandAttributeValue(value: String, context: XsltContext): String {
    xsltExpandAttributeValueTemplate(
        value,
        context.expressionContext,
        {source: String => parseXPath(source)},
        evaluateXPath
    )
}

private func parseRequiredExpression(node: XmlNode, name: String): XPathExpression {
    parseXPath(requiredAttribute(node, name))
}

private func parseOptionalExpression(node: XmlNode, name: String): ?XPathExpression {
    match (nonEmptyAttribute(node, name)) {
        case Some(value) => Some(parseXPath(value))
        case None => None
    }
}

private func requiredAttribute(node: XmlNode, name: String): String {
    match (nonEmptyAttribute(node, name)) {
        case Some(value) => value
        case None => throw IllegalArgumentException("xsl:${node.localName} requires attribute ${name}.")
    }
}

private func nonEmptyAttribute(node: XmlNode, name: String): ?String {
    match (node.getAttribute(name)) {
        case Some(value) =>
            if (value.isEmpty()) {
                None
            } else {
                Some(value)
            }
        case None => None
    }
}

private func appendText(value: String, context: XsltContext): Unit {
    context.outputNode.appendChild(context.outputDocument.createTransformedTextNode(value))
}

private func isXsltElement(node: XmlNode): Bool {
    match (node.namespaceUri) {
        case Some(uri) => uri == XSLT_NAMESPACE_URI
        case None => node.prefix == Some("xsl")
    }
}
