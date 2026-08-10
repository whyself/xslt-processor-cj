package xslt_processor.xpath

import std.collection.*
import std.math.*
import xslt_processor.xml.*

/**
 * 取得一个节点在指定 XPath 轴上的候选节点。
 *
 * 本函数只负责“往哪个方向找”，不判断名称，也不执行方括号谓词。
 * 反向轴保持轴顺序：ancestor 从父节点开始，preceding 从最近节点开始。
 */
public func xpathSelectAxis(node: XmlNode, axis: XPathAxis): Array<XmlNode> {
    func isDescendant(ancestor: XmlNode, descendant: XmlNode): Bool {
        var cur = descendant
        var foundAncestor = false
        while (!foundAncestor) {
            match (cur.parentNode) {
                case Some(p) =>
                    if (p.id == ancestor.id) {
                        return true
                    }
                    cur = p
                case None => foundAncestor = true
            }
        }
        return false
    }

    var root = node
    var rootDone = false
    while (!rootDone) {
        match (root.parentNode) {
            case Some(p) => root = p
            case None => rootDone = true
        }
    }

    let preorder = ArrayList<XmlNode>()
    func preorderDfs(n: XmlNode): Unit {
        preorder.add(n)
        for (child in n.childNodes) {
            preorderDfs(child)
        }
    }
    preorderDfs(root)

    var nodeIdx = 0
    for (i in 0..preorder.size) {
        if (preorder[i].id == node.id) {
            nodeIdx = i
            break
        }
    }

    let result = ArrayList<XmlNode>()
    match (axis) {
        case Child =>
            for (child in node.childNodes) {
                result.add(child)
            }
        case Attribute =>
            for (attr in node.attributes) {
                result.add(attr)
            }
        case Parent =>
            match (node.parentNode) {
                case Some(p) => result.add(p)
                case None => ()
            }
        case Self =>
            result.add(node)
        case Descendant =>
            func dfsDesc(n: XmlNode): Unit {
                for (child in n.childNodes) {
                    result.add(child)
                    dfsDesc(child)
                }
            }
            dfsDesc(node)
        case DescendantOrSelf =>
            result.add(node)
            func dfsDescSelf(n: XmlNode): Unit {
                for (child in n.childNodes) {
                    result.add(child)
                    dfsDescSelf(child)
                }
            }
            dfsDescSelf(node)
        case Ancestor =>
            var cur = node
            var ancDone = false
            while (!ancDone) {
                match (cur.parentNode) {
                    case Some(p) =>
                        result.add(p)
                        cur = p
                    case None => ancDone = true
                }
            }
        case AncestorOrSelf =>
            result.add(node)
            var cur = node
            var ancSelfDone = false
            while (!ancSelfDone) {
                match (cur.parentNode) {
                    case Some(p) =>
                        result.add(p)
                        cur = p
                    case None => ancSelfDone = true
                }
            }
        case FollowingSibling =>
            match (node.parentNode) {
                case Some(parent) =>
                    var idx = 0
                    for (i in 0..parent.childNodes.size) {
                        if (parent.childNodes[i].id == node.id) {
                            idx = i
                            break
                        }
                    }
                    for (i in (idx + 1)..parent.childNodes.size) {
                        result.add(parent.childNodes[i])
                    }
                case None => ()
            }
        case PrecedingSibling =>
            match (node.parentNode) {
                case Some(parent) =>
                    var idx = 0
                    for (i in 0..parent.childNodes.size) {
                        if (parent.childNodes[i].id == node.id) {
                            idx = i
                            break
                        }
                    }
                    var i = idx - 1
                    while (i >= 0) {
                        result.add(parent.childNodes[i])
                        i--
                    }
                case None => ()
            }
        case Following =>
            var i = nodeIdx + 1
            while (i < preorder.size) {
                let candidate = preorder[i]
                if (!isDescendant(node, candidate)) {
                    result.add(candidate)
                }
                i++
            }
        case Preceding =>
            var i = nodeIdx - 1
            while (i >= 0) {
                let candidate = preorder[i]
                if (!isDescendant(candidate, node)) {
                    result.add(candidate)
                }
                i--
            }
        case Namespace =>
            for (attr in node.attributes) {
                let name = attr.nodeName
                if (name == "xmlns" || name.startsWith("xmlns:")) {
                    result.add(attr)
                }
            }
    }
    return result.toArray()
}

/**
 * 执行一条 LocationPath。
 *
 * 每一步依次完成：轴查找、节点测试、谓词过滤；本函数负责合并、去重和
 * 文档顺序，具体规则复用前三个路径模块。
 */
public func xpathEvaluateLocationPath(absolute: Bool, steps: Array<XPathStep>, context: ExprContext, evaluator: (XPathExpression, ExprContext) -> XPathValue): XPathValue {
    func isAttributeNode(node: XmlNode): Bool {
        match (node.nodeType) {
            case NodeType.Attribute => true
            case _ => false
        }
    }

    func isElementNode(node: XmlNode): Bool {
        match (node.nodeType) {
            case NodeType.Element => true
            case _ => false
        }
    }

    func isDocumentNode(node: XmlNode): Bool {
        match (node.nodeType) {
            case NodeType.Document => true
            case _ => false
        }
    }

    func isChildAxis(axis: XPathAxis): Bool {
        match (axis) {
            case XPathAxis.Child => true
            case _ => false
        }
    }

    func containsNode(nodes: ArrayList<XmlNode>, target: XmlNode): Bool {
        for (node in nodes) {
            if (node.id == target.id) {
                return true
            }
        }
        return false
    }

    func appendUnique(nodes: ArrayList<XmlNode>, node: XmlNode): Unit {
        if (!containsNode(nodes, node)) {
            nodes.add(node)
        }
    }

    func collectOrder(node: XmlNode, order: ArrayList<XmlNode>): Unit {
        order.add(node)
        for (child in node.childNodes) {
            collectOrder(child, order)
        }
    }

    func buildOrder(): Array<XmlNode> {
        var orderList = ArrayList<XmlNode>()
        match (context.root) {
            case Some(root) => collectOrder(root, orderList)
            case None => ()
        }
        return orderList.toArray()
    }

    func firstElementChild(node: XmlNode): Option<XmlNode> {
        for (child in node.childNodes) {
            if (isElementNode(child)) {
                return Some(child)
            }
        }
        return None
    }

    func orderNodes(nodes: ArrayList<XmlNode>, order: Array<XmlNode>): ArrayList<XmlNode> {
        var attrs = ArrayList<XmlNode>()
        var nonAttrs = ArrayList<XmlNode>()
        for (node in nodes) {
            if (isAttributeNode(node)) {
                attrs.add(node)
            } else {
                nonAttrs.add(node)
            }
        }
        var result = ArrayList<XmlNode>()
        for (node in order) {
            if (containsNode(nonAttrs, node)) {
                result.add(node)
            }
        }
        for (node in attrs) {
            result.add(node)
        }
        return result
    }

    func evaluateFrom(initialNodes: ArrayList<XmlNode>, firstStepOnly: Bool, order: Array<XmlNode>): ArrayList<XmlNode> {
        var current = initialNodes
        for (step in steps) {
            var merged = ArrayList<XmlNode>()
            for (start in current) {
                let candidates = xpathSelectAxis(start, step.axis)
                var matched = ArrayList<XmlNode>()
                for (candidate in candidates) {
                    if (xpathMatchesNodeTest(candidate, step.nodeTest, step.axis, context)) {
                        matched.add(candidate)
                    }
                }
                let after = xpathApplyPredicates(matched.toArray(), step.predicates.toArray(), context, evaluator)
                for (node in after) {
                    appendUnique(merged, node)
                }
            }
            current = orderNodes(merged, order)
            if (firstStepOnly || current.size == 0) {
                break
            }
        }
        return current
    }

    let startOption = if (absolute) { context.root } else { context.currentNode() }
    var initialNodes = ArrayList<XmlNode>()
    var initialOption: Option<XmlNode> = None
    match (startOption) {
        case Some(node) =>
            initialOption = Some(node)
            initialNodes.add(node)
        case None =>
            return NodeSetValue(ArrayList<XmlNode>().toArray())
    }

    if (steps.size == 0) {
        return NodeSetValue(initialNodes.toArray())
    }

    let order = buildOrder()
    var result = evaluateFrom(initialNodes, false, order)

    if (!absolute && steps.size > 0 && isChildAxis(steps[0].axis)) {
        match (initialOption) {
            case Some(doc) =>
                if (isDocumentNode(doc)) {
                    let firstStepResult = evaluateFrom(initialNodes, true, order)
                    if (firstStepResult.size == 0) {
                        match (firstElementChild(doc)) {
                            case Some(child) =>
                                var retryNodes = ArrayList<XmlNode>()
                                retryNodes.add(child)
                                result = evaluateFrom(retryNodes, false, order)
                            case None => ()
                        }
                    }
                }
            case None => ()
        }
    }

    if (context.returnOnFirstMatch && result.size > 0) {
        var first = ArrayList<XmlNode>()
        for (node in result) {
            first.add(node)
            break
        }
        result = first
    }

    return NodeSetValue(result.toArray())
}

/**
 * XPath 表达式统一求值入口。
 *
 * 本函数递归解释 XPathExpression，把表达式树转换成 XPathValue。
 */
public func evaluateXPath(expression: XPathExpression, context: ExprContext): XPathValue {
    match (expression) {
        case Literal(value) => XPathValue.StringValue(value)
        case Number(value) => XPathValue.NumberValue(value)
        case Variable(name) =>
            let variable = context.getVariable(name)
            match (variable) {
                case Some(value) => value
                case None => throw IllegalArgumentException("Unknown XPath variable: ${name}.")
            }
        case UnaryMinus(value) =>
            let result = evaluateXPath(value, context)
            XPathValue.NumberValue(-result.numberValue())
        case Binary(op, left, right) =>
            match (op) {
                case XPathBinaryOperator.Or =>
                    let leftValue = evaluateXPath(left, context)
                    if (leftValue.booleanValue()) {
                        XPathValue.BooleanValue(true)
                    } else {
                        let rightValue = evaluateXPath(right, context)
                        XPathValue.BooleanValue(rightValue.booleanValue())
                    }
                case XPathBinaryOperator.And =>
                    let leftValue = evaluateXPath(left, context)
                    if (!leftValue.booleanValue()) {
                        XPathValue.BooleanValue(false)
                    } else {
                        let rightValue = evaluateXPath(right, context)
                        XPathValue.BooleanValue(rightValue.booleanValue())
                    }
                case _ =>
                    let leftValue = evaluateXPath(left, context)
                    let rightValue = evaluateXPath(right, context)
                    xpathEvaluateBinary(op, leftValue, rightValue)
            }
        case FunctionCall(name, arguments) =>
            let values = ArrayList<XPathValue>()
            for (argument in arguments) {
                values.add(evaluateXPath(argument, context))
            }
            callXPathFunction(name, values.toArray(), context)
        case LocationPath(absolute, steps) =>
            xpathEvaluateLocationPath(absolute, steps, context, evaluateXPath)
        case Filter(base, predicates) =>
            // FilterExpr in the upstream evaluator always materializes its base set.
            // A positional predicate cannot be evaluated correctly from a truncated set.
            let baseContext = context.clone()
            baseContext.returnOnFirstMatch = false
            let baseValue = evaluateXPath(base, baseContext)
            match (baseValue) {
                case NodeSetValue(nodes) =>
                    let filteredNodes = xpathApplyPredicates(nodes, predicates, context, evaluateXPath)
                    XPathValue.NodeSetValue(filteredNodes)
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
        case Union(left, right) =>
            let leftValue = evaluateXPath(left, context)
            let rightValue = evaluateXPath(right, context)
            match (leftValue) {
                case NodeSetValue(leftNodes) =>
                    match (rightValue) {
                        case NodeSetValue(rightNodes) =>
                            let merged = ArrayList<XmlNode>()
                            for (node in leftNodes) {
                                var exists = false
                                for (current in merged) {
                                    if (current.id == node.id) {
                                        exists = true
                                        break
                                    }
                                }
                                if (!exists) {
                                    merged.add(node)
                                }
                            }
                            for (node in rightNodes) {
                                var exists = false
                                for (current in merged) {
                                    if (current.id == node.id) {
                                        exists = true
                                        break
                                    }
                                }
                                if (!exists) {
                                    merged.add(node)
                                }
                            }
                            XPathValue.NodeSetValue(merged.toArray())
                        case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
                    }
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
        case Path(left, right) =>
            let leftValue = evaluateXPath(left, context)
            match (leftValue) {
                case NodeSetValue(nodes) =>
                    let merged = ArrayList<XmlNode>()
                    for (node in nodes) {
                        let childContext = context.createChild([node])
                        let rightValue = evaluateXPath(right, childContext)
                        match (rightValue) {
                            case NodeSetValue(rightNodes) =>
                                if (context.returnOnFirstMatch && rightNodes.size > 0) {
                                    return XPathValue.NodeSetValue(rightNodes)
                                }
                                for (rightNode in rightNodes) {
                                    merged.add(rightNode)
                                }
                            case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
                        }
                    }
                    XPathValue.NodeSetValue(merged.toArray())
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
    }
}

/**
 * 判断一个轴候选节点是否符合 XPath 节点测试。
 *
 * 这里处理 `*`、名称、命名空间和 text()/comment()/node() 等测试，
 * 不负责沿 XML 树查找节点。
 */
public func xpathMatchesNodeTest(node: XmlNode, nodeTest: XPathNodeTest, axis: XPathAxis, context: ExprContext): Bool {
    match (nodeTest) {
        case AnyName =>
            match (axis) {
                case Attribute => node.nodeType == NodeType.Attribute
                case Namespace => node.nodeType == NodeType.Attribute
                case _ => node.nodeType == NodeType.Element
            }
        case AnyNode => true
        case Text =>
            node.nodeType == NodeType.Text || node.nodeType == NodeType.CDataSection
        case Comment =>
            node.nodeType == NodeType.Comment
        case ProcessingInstruction(target) =>
            if (node.nodeType != NodeType.ProcessingInstruction) {
                false
            } else {
                match (target) {
                    case None => true
                    case Some(t) => node.nodeName == t
                }
            }
        case NamespacePrefix(prefix) =>
            match (context.resolveNamespace(prefix)) {
                case Some(uri) =>
                    match (node.namespaceUri) {
                        case Some(nodeUri) => nodeUri == uri
                        case None => false
                    }
                case None => false
            }
        case Name(name) =>
            let parts = name.split(":")
            if (parts.size == 1) {
                match (node.namespaceUri) {
                    case None =>
                        let actual = if (context.caseInsensitive) {
                            node.localName.toAsciiLower()
                        } else {
                            node.localName
                        }
                        let expected = if (context.caseInsensitive) {
                            name.toAsciiLower()
                        } else {
                            name
                        }
                        actual == expected
                    case Some(_) => false
                }
            } else {
                match (context.resolveNamespace(parts[0])) {
                    case Some(uri) =>
                        match (node.namespaceUri) {
                            case Some(nodeUri) =>
                                let actual = if (context.caseInsensitive) {
                                    node.localName.toAsciiLower()
                                } else {
                                    node.localName
                                }
                                let expected = if (context.caseInsensitive) {
                                    parts[1].toAsciiLower()
                                } else {
                                    parts[1]
                                }
                                nodeUri == uri && actual == expected
                            case None => false
                        }
                    case None => false
                }
            }
    }
}

/**
 * 比较两个 XPath 值。
 *
 * 这里单独处理节点集合参与比较时的类型转换和“任意一对满足即可”规则。
 */
public func xpathCompareValues(binaryOperator: XPathBinaryOperator, left: XPathValue, right: XPathValue): Bool {
    func isBoolean(value: XPathValue): Bool {
        var result = false
        match (value) {
            case BooleanValue(_) =>
                result = true
            case _ =>
                result = false
        }
        return result
    }

    func isNumber(value: XPathValue): Bool {
        var result = false
        match (value) {
            case NumberValue(_) =>
                result = true
            case _ =>
                result = false
        }
        return result
    }

    func toNumberList(value: XPathValue): ArrayList<Float64> {
        let result = ArrayList<Float64>()
        match (value) {
            case NodeSetValue(nodes) =>
                for (node in nodes) {
                    result.add(NodeSetValue([node]).numberValue())
                }
            case _ =>
                result.add(value.numberValue())
        }
        return result
    }

    func toStringList(value: XPathValue): ArrayList<String> {
        let result = ArrayList<String>()
        match (value) {
            case NodeSetValue(nodes) =>
                for (node in nodes) {
                    result.add(NodeSetValue([node]).stringValue())
                }
            case _ =>
                result.add(value.stringValue())
        }
        return result
    }

    func compareNumbers(lhs: ArrayList<Float64>, rhs: ArrayList<Float64>, op: XPathBinaryOperator): Bool {
        for (l in lhs) {
            for (r in rhs) {
                var matched = false
                match (op) {
                    case Equal =>
                        matched = (l == r)
                    case NotEqual =>
                        matched = (l != r)
                    case Less =>
                        matched = (l < r)
                    case LessOrEqual =>
                        matched = (l <= r)
                    case Greater =>
                        matched = (l > r)
                    case GreaterOrEqual =>
                        matched = (l >= r)
                    case _ =>
                        matched = false
                }
                if (matched) {
                    return true
                }
            }
        }
        return false
    }

    func compareStrings(lhs: ArrayList<String>, rhs: ArrayList<String>, op: XPathBinaryOperator): Bool {
        for (l in lhs) {
            for (r in rhs) {
                var matched = false
                match (op) {
                    case Equal =>
                        matched = (l == r)
                    case NotEqual =>
                        matched = (l != r)
                    case _ =>
                        matched = false
                }
                if (matched) {
                    return true
                }
            }
        }
        return false
    }

    match (binaryOperator) {
        case Equal =>
            if (isBoolean(left) || isBoolean(right)) {
                let lb = left.booleanValue()
                let rb = right.booleanValue()
                return lb == rb
            }
            if (isNumber(left) || isNumber(right)) {
                return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
            }
            return compareStrings(toStringList(left), toStringList(right), binaryOperator)
        case NotEqual =>
            if (isBoolean(left) || isBoolean(right)) {
                let lb = left.booleanValue()
                let rb = right.booleanValue()
                return lb != rb
            }
            if (isNumber(left) || isNumber(right)) {
                return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
            }
            return compareStrings(toStringList(left), toStringList(right), binaryOperator)
        case Less =>
            return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
        case LessOrEqual =>
            return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
        case Greater =>
            return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
        case GreaterOrEqual =>
            return compareNumbers(toNumberList(left), toNumberList(right), binaryOperator)
        case _ =>
            return false
    }
}

/**
 * 执行 XPath 二元运算。
 *
 * 这里处理逻辑和算术，把六种比较交给 xpathCompareValues。
 */
public func xpathEvaluateBinary(binaryOperator: XPathBinaryOperator, left: XPathValue, right: XPathValue): XPathValue {
    match (binaryOperator) {
        case XPathBinaryOperator.Or =>
            BooleanValue(left.booleanValue() || right.booleanValue())
        case XPathBinaryOperator.And =>
            BooleanValue(left.booleanValue() && right.booleanValue())
        case XPathBinaryOperator.Add =>
            NumberValue(left.numberValue() + right.numberValue())
        case XPathBinaryOperator.Subtract =>
            NumberValue(left.numberValue() - right.numberValue())
        case XPathBinaryOperator.Multiply =>
            NumberValue(left.numberValue() * right.numberValue())
        case XPathBinaryOperator.Divide =>
            NumberValue(left.numberValue() / right.numberValue())
        case XPathBinaryOperator.Modulo =>
            let a = left.numberValue()
            let b = right.numberValue()
            if (a.isNaN() || a.isInf() || b == 0.0) {
                NumberValue(Float64.NaN)
            } else if (b.isInf()) {
                NumberValue(a)
            } else {
                let quotient = a / b
                let truncated = if (quotient >= 0.0) {
                    floor(quotient)
                } else {
                    ceil(quotient)
                }
                NumberValue(a - b * truncated)
            }
        case _ =>
            BooleanValue(xpathCompareValues(binaryOperator, left, right))
    }
}

/**
 * 按顺序执行一组 XPath 方括号谓词。
 *
 * evaluator 参数用于递归计算谓词，避免本模块反向依赖统一求值入口。
 */
public func xpathApplyPredicates(
    nodes: Array<XmlNode>,
    predicates: Array<XPathExpression>,
    context: ExprContext,
    evaluator: (XPathExpression, ExprContext) -> XPathValue
): Array<XmlNode> {
    if (predicates.size == 0) {
        let copy = ArrayList<XmlNode>()
        for (node in nodes) {
            copy.add(node)
        }
        return copy.toArray()
    }

    var unique = ArrayList<XmlNode>()
    for (node in nodes) {
        var exists = false
        for (old in unique) {
            if (old.id == node.id) {
                exists = true
                break
            }
        }
        if (!exists) {
            unique.add(node)
        }
    }
    var currentNodes = unique.toArray()

    for (predicate in predicates) {
        var filtered = ArrayList<XmlNode>()
        var index = 0
        for (node in currentNodes) {
            let childContext = context.createChild(currentNodes, position: index)
            let value = evaluator(predicate, childContext)
            var keep = false

            match (value) {
                case NumberValue(number) =>
                    keep = number == Float64(childContext.xpathPosition())
                case _ =>
                    keep = value.booleanValue()
            }

            if (keep) {
                var exists = false
                for (old in filtered) {
                    if (old.id == node.id) {
                        exists = true
                        break
                    }
                }
                if (!exists) {
                    filtered.add(node)
                }
            }
            index++
        }
        currentNodes = filtered.toArray()
    }

    return currentNodes
}
