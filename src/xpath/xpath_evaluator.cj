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
        case Child => for (child in node.childNodes) {
            result.add(child)
        }
        case Attribute => for (attr in node.attributes) {
            result.add(attr)
        }
        case Parent => match (node.parentNode) {
            case Some(p) => result.add(p)
            case None => ()
        }
        case Self => result.add(node)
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
        case FollowingSibling => match (node.parentNode) {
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
        case PrecedingSibling => match (node.parentNode) {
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
        case Namespace => for (attr in node.attributes) {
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
public func xpathEvaluateLocationPath(absolute: Bool, steps: Array<XPathStep>, context: ExprContext,
    evaluator: (XPathExpression, ExprContext) -> XPathValue): XPathValue {
    func limited(nodes: Array<XmlNode>): Array<XmlNode> {
        if (context.returnOnFirstMatch && !nodes.isEmpty()) {
            [nodes[0]]
        } else {
            nodes
        }
    }
    func preorderCollect(node: XmlNode, list: ArrayList<XmlNode>): Unit {
        list.add(node)
        for (child in node.childNodes) {
            preorderCollect(child, list)
        }
    }
    let preorderList = ArrayList<XmlNode>()
    match (context.root) {
        case Some(root) => preorderCollect(root, preorderList)
        case None => ()
    }
    func sortNodes(nodes: ArrayList<XmlNode>): Unit {
        if (nodes.size <= 1) {
            return
        }
        var attrs = ArrayList<XmlNode>()
        var nonAttrs = ArrayList<XmlNode>()
        for (n in nodes) {
            if (n.nodeType == NodeType.Attribute) {
                attrs.add(n)
            } else {
                nonAttrs.add(n)
            }
        }
        let indexMap = HashMap<Int64, Int64>()
        var idx: Int64 = 0
        for (pn in preorderList) {
            indexMap[pn.id] = idx
            idx++
        }
        var i = 0
        while (i < nonAttrs.size - 1) {
            var j = 0
            while (j < nonAttrs.size - 1 - i) {
                let leftIdx = indexMap.get(nonAttrs[j].id).getOrThrow()
                let rightIdx = indexMap.get(nonAttrs[j + 1].id).getOrThrow()
                if (leftIdx > rightIdx) {
                    let tmp = nonAttrs[j]
                    nonAttrs[j] = nonAttrs[j + 1]
                    nonAttrs[j + 1] = tmp
                }
                j++
            }
            i++
        }
        nodes.clear()
        for (n in nonAttrs) {
            nodes.add(n)
        }
        for (a in attrs) {
            nodes.add(a)
        }
    }
    var currentNodes = ArrayList<XmlNode>()
    let src = if (absolute) {
        context.root
    } else {
        context.currentNode()
    }
    match (src) {
        case Some(node) => currentNodes.add(node)
        case None => ()
    }
    if (steps.size == 0) {
        return NodeSetValue(limited(currentNodes.toArray()))
    }
    for (step in steps) {
        var merged = ArrayList<XmlNode>()
        let seen = HashSet<Int64>()
        for (start in currentNodes) {
            let axisNodes = xpathSelectAxis(start, step.axis)
            var tested = ArrayList<XmlNode>()
            for (cand in axisNodes) {
                if (xpathMatchesNodeTest(cand, step.nodeTest, step.axis, context)) {
                    tested.add(cand)
                }
            }
            let predicatesArr = step.predicates.toArray()
            let afterPredicates = xpathApplyPredicates(tested.toArray(), predicatesArr, context, evaluator)
            for (node in afterPredicates) {
                if (!seen.contains(node.id)) {
                    seen.add(node.id)
                    merged.add(node)
                }
            }
        }
        sortNodes(merged)
        currentNodes = merged
    }
    // 文档上下文中的短 child 路径可以从根元素继续求值；attribute 路径不回退。
    let allowsDocumentElementFallback = match (steps[0].axis) {
        case XPathAxis.Child => true
        case _ => false
    }
    if (currentNodes.isEmpty() && !absolute && allowsDocumentElementFallback) {
        match (src) {
            case Some(document) =>
                if (document.nodeType == NodeType.Document) {
                    for (rootElement in document.childNodes) {
                        if (rootElement.nodeType == NodeType.Element) {
                            let rootContext = context.clone(nodeList: Some([rootElement]), position: Some(0))
                            return xpathEvaluateLocationPath(false, steps, rootContext, evaluator)
                        }
                    }
                }
            case None => ()
        }
    }
    return NodeSetValue(limited(currentNodes.toArray()))
}

/**
 * XPath 表达式统一求值入口。
 *
 * 本函数递归解释 XPathExpression，把表达式树转换成 XPathValue。
 */
public func evaluateXPath(expression: XPathExpression, context: ExprContext): XPathValue {
    func getDocumentOrder(root: XmlNode): ArrayList<XmlNode> {
        let order = ArrayList<XmlNode>()
        func traverse(node: XmlNode): Unit {
            order.add(node)
            for (attr in node.attributes) {
                order.add(attr)
            }
            for (child in node.childNodes) {
                traverse(child)
            }
        }
        traverse(root)
        return order
    }

    match (expression) {
        case Literal(value) => StringValue(value)
        case Number(value) => NumberValue(value)
        case Variable(name) =>
            let opt = context.getVariable(name)
            match (opt) {
                case Some(v) => v
                case None => throw IllegalArgumentException("Unknown XPath variable: ${name}.")
            }
        case UnaryMinus(value) =>
            let val = evaluateXPath(value, context)
            let num = val.numberValue()
            NumberValue(-num)
        case Binary(op, left, right) => match (op) {
            case Or =>
                let lv = evaluateXPath(left, context)
                if (lv.booleanValue()) {
                    BooleanValue(true)
                } else {
                    let rv = evaluateXPath(right, context)
                    BooleanValue(rv.booleanValue())
                }
            case And =>
                let lv = evaluateXPath(left, context)
                if (!lv.booleanValue()) {
                    BooleanValue(false)
                } else {
                    let rv = evaluateXPath(right, context)
                    BooleanValue(rv.booleanValue())
                }
            case _ =>
                let lv = evaluateXPath(left, context)
                let rv = evaluateXPath(right, context)
                xpathEvaluateBinary(op, lv, rv)
        }
        case FunctionCall(name, args) =>
            let values = ArrayList<XPathValue>()
            for (arg in args) {
                values.add(evaluateXPath(arg, context))
            }
            callXPathFunction(name, values.toArray(), context)
        case LocationPath(absolute, steps) => xpathEvaluateLocationPath(absolute, steps, context, evaluateXPath)
        case Filter(base, predicates) =>
            // 位置过滤必须先看到完整的基础节点集；过滤完成后才允许
            // returnOnFirstMatch 截断最终结果。
            let baseContext = context.clone()
            baseContext.returnOnFirstMatch = false
            let baseVal = evaluateXPath(base, baseContext)
            let nodes = match (baseVal) {
                case NodeSetValue(ns) => ns
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
            let filtered = xpathApplyPredicates(nodes, predicates, context, evaluateXPath)
            if (context.returnOnFirstMatch && !filtered.isEmpty()) {
                NodeSetValue([filtered[0]])
            } else {
                NodeSetValue(filtered)
            }
        case Union(left, right) =>
            let leftResult = evaluateXPath(left, context)
            let rightResult = evaluateXPath(right, context)
            let leftSet = match (leftResult) {
                case NodeSetValue(ns) => ns
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
            let rightSet = match (rightResult) {
                case NodeSetValue(ns) => ns
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
            var collected = ArrayList<XmlNode>()
            for (node in leftSet) {
                var found = false
                for (n in collected) {
                    if (n.id == node.id) {
                        found = true
                        break
                    }
                }
                if (!found) {
                    collected.add(node)
                }
            }
            for (node in rightSet) {
                var found = false
                for (n in collected) {
                    if (n.id == node.id) {
                        found = true
                        break
                    }
                }
                if (!found) {
                    collected.add(node)
                }
            }
            let root = context.root.getOrThrow({=> IllegalArgumentException("No root node")})
            let docOrder = getDocumentOrder(root)
            let resultNodes = ArrayList<XmlNode>()
            for (n in docOrder) {
                for (c in collected) {
                    if (c.id == n.id) {
                        resultNodes.add(c)
                        break
                    }
                }
            }
            if (context.returnOnFirstMatch && !resultNodes.isEmpty()) {
                NodeSetValue([resultNodes[0]])
            } else {
                NodeSetValue(resultNodes.toArray())
            }
        case Path(left, right) =>
            let leftResult = evaluateXPath(left, context)
            let leftSet = match (leftResult) {
                case NodeSetValue(ns) => ns
                case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
            }
            var collected = ArrayList<XmlNode>()
            for (node in leftSet) {
                let childContext = context.createChild([node])
                let rightResult = evaluateXPath(right, childContext)
                let rightSet = match (rightResult) {
                    case NodeSetValue(ns) => ns
                    case _ => throw IllegalArgumentException("XPath expression did not return a node set.")
                }
                for (n in rightSet) {
                    var found = false
                    for (c in collected) {
                        if (c.id == n.id) {
                            found = true
                            break
                        }
                    }
                    if (!found) {
                        collected.add(n)
                    }
                }
            }
            let root = context.root.getOrThrow({=> IllegalArgumentException("No root node")})
            let docOrder = getDocumentOrder(root)
            let resultNodes = ArrayList<XmlNode>()
            for (n in docOrder) {
                for (c in collected) {
                    if (c.id == n.id) {
                        resultNodes.add(c)
                        break
                    }
                }
            }
            if (context.returnOnFirstMatch && !resultNodes.isEmpty()) {
                NodeSetValue([resultNodes[0]])
            } else {
                NodeSetValue(resultNodes.toArray())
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
        case AnyName => match (axis) {
            case Attribute | Namespace => node.nodeType == NodeType.Attribute
            case _ => node.nodeType == NodeType.Element
        }
        case AnyNode => true
        case Text => node.nodeType == NodeType.Text || node.nodeType == NodeType.CDataSection
        case Comment => node.nodeType == NodeType.Comment
        case ProcessingInstruction(maybeTarget) =>
            if (node.nodeType != NodeType.ProcessingInstruction) {
                false
            } else {
                match (maybeTarget) {
                    case None => true
                    case Some(target) => node.nodeName == target
                }
            }
        case NamespacePrefix(prefix) => match (context.resolveNamespace(prefix)) {
            case None => false
            case Some(uri) => node.namespaceUri == uri
        }
        case Name(name) =>
            if (name.contains(":")) {
                let parts = name.split(":")
                let prefix = parts[0]
                let localName = parts[1]
                match (context.resolveNamespace(prefix)) {
                    case None => false
                    case Some(uri) =>
                        if (node.namespaceUri != uri) {
                            false
                        } else {
                            if (context.caseInsensitive) {
                                node.localName.toAsciiLower() == localName.toAsciiLower()
                            } else {
                                node.localName == localName
                            }
                        }
                }
            } else {
                if (node.namespaceUri != None) {
                    false
                } else {
                    if (context.caseInsensitive) {
                        node.localName.toAsciiLower() == name.toAsciiLower()
                    } else {
                        node.localName == name
                    }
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
    let isEqual = match (binaryOperator) {
        case Equal => true
        case _ => false
    }

    func toNumbers(val: XPathValue): ArrayList<Float64> {
        match (val) {
            case NumberValue(n) =>
                let list = ArrayList<Float64>()
                list.add(n)
                return list
            case StringValue(s) =>
                let list = ArrayList<Float64>()
                list.add(val.numberValue())
                return list
            case NodeSetValue(nodes) =>
                let list = ArrayList<Float64>()
                for (node in nodes) {
                    let singleSet = NodeSetValue([node])
                    let num = singleSet.numberValue()
                    list.add(num)
                }
                return list
            case _ => return ArrayList<Float64>()
        }
    }

    func toStrings(val: XPathValue): ArrayList<String> {
        match (val) {
            case StringValue(s) =>
                let list = ArrayList<String>()
                list.add(s)
                return list
            case NumberValue(n) =>
                let list = ArrayList<String>()
                list.add(val.stringValue())
                return list
            case NodeSetValue(nodes) =>
                let list = ArrayList<String>()
                for (node in nodes) {
                    let singleSet = NodeSetValue([node])
                    let str = singleSet.stringValue()
                    list.add(str)
                }
                return list
            case _ => return ArrayList<String>()
        }
    }

    func comparePair<T>(leftList: ArrayList<T>, rightList: ArrayList<T>, op: (T, T) -> Bool): Bool {
        for (l in leftList) {
            for (r in rightList) {
                if (op(l, r)) {
                    return true
                }
            }
        }
        return false
    }

    match (binaryOperator) {
        case Equal | NotEqual =>
            let leftIsBool = match (left) {
                case BooleanValue(_) => true;
                case _ => false
            }
            let rightIsBool = match (right) {
                case BooleanValue(_) => true;
                case _ => false
            }
            if (leftIsBool || rightIsBool) {
                let lv = left.booleanValue()
                let rv = right.booleanValue()
                if (isEqual) {
                    return lv == rv
                } else {
                    return lv != rv
                }
            }

            let leftIsNum = match (left) {
                case NumberValue(_) => true;
                case _ => false
            }
            let rightIsNum = match (right) {
                case NumberValue(_) => true;
                case _ => false
            }
            if (leftIsNum || rightIsNum) {
                let leftVals = toNumbers(left)
                let rightVals = toNumbers(right)
                if (isEqual) {
                    return comparePair(leftVals, rightVals, {a, b => a == b})
                } else {
                    return comparePair(leftVals, rightVals, {a, b => a != b})
                }
            }

            let leftStrs = toStrings(left)
            let rightStrs = toStrings(right)
            if (isEqual) {
                return comparePair(leftStrs, rightStrs, {a, b => a == b})
            } else {
                return comparePair(leftStrs, rightStrs, {a, b => a != b})
            }

        case Less =>
            let leftNums = toNumbers(left)
            let rightNums = toNumbers(right)
            return comparePair(leftNums, rightNums, {a, b => a < b})

        case LessOrEqual =>
            let leftNums = toNumbers(left)
            let rightNums = toNumbers(right)
            return comparePair(leftNums, rightNums, {a, b => a <= b})

        case Greater =>
            let leftNums = toNumbers(left)
            let rightNums = toNumbers(right)
            return comparePair(leftNums, rightNums, {a, b => a > b})

        case GreaterOrEqual =>
            let leftNums = toNumbers(left)
            let rightNums = toNumbers(right)
            return comparePair(leftNums, rightNums, {a, b => a >= b})

        case _ => false
    }
}

/**
 * 执行 XPath 二元运算。
 *
 * 这里处理逻辑和算术，把六种比较交给 xpathCompareValues。
 */
public func xpathEvaluateBinary(binaryOperator: XPathBinaryOperator, left: XPathValue, right: XPathValue): XPathValue {
    match (binaryOperator) {
        case Or =>
            let lv = left.booleanValue()
            let rv = right.booleanValue()
            BooleanValue(lv || rv)
        case And =>
            let lv = left.booleanValue()
            let rv = right.booleanValue()
            BooleanValue(lv && rv)
        case Add =>
            let a = left.numberValue()
            let b = right.numberValue()
            NumberValue(a + b)
        case Subtract =>
            let a = left.numberValue()
            let b = right.numberValue()
            NumberValue(a - b)
        case Multiply =>
            let a = left.numberValue()
            let b = right.numberValue()
            NumberValue(a * b)
        case Divide =>
            let a = left.numberValue()
            let b = right.numberValue()
            NumberValue(a / b)
        case Modulo =>
            let a = left.numberValue()
            let b = right.numberValue()
            // XPath 余数的符号跟随被除数。
            if (a.isNaN() || b.isNaN() || a.isInf() || b == 0.0) {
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
        case Equal =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
        case NotEqual =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
        case Less =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
        case LessOrEqual =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
        case Greater =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
        case GreaterOrEqual =>
            let result = xpathCompareValues(binaryOperator, left, right)
            BooleanValue(result)
    }
}

/**
 * 按顺序执行一组 XPath 方括号谓词。
 *
 * evaluator 参数用于递归计算谓词，避免本模块反向依赖统一求值入口。
 */
public func xpathApplyPredicates(nodes: Array<XmlNode>, predicates: Array<XPathExpression>, context: ExprContext,
    evaluator: (XPathExpression, ExprContext) -> XPathValue): Array<XmlNode> {
    if (predicates.size == 0) {
        return Array<XmlNode>(nodes.size) {i => nodes[i]}
    }
    var currentNodes = ArrayList<XmlNode>()
    for (node in nodes) {
        currentNodes.add(node)
    }
    for (predicate in predicates) {
        var filtered = ArrayList<XmlNode>()
        let currentArr = currentNodes.toArray()
        for (index in 0..currentArr.size) {
            let node = currentArr[index]
            let childContext = context.createChild(currentArr, position: index)
            let value = evaluator(predicate, childContext)
            var keep = false
            match (value) {
                case NumberValue(number) =>
                    if (number == Float64(childContext.xpathPosition())) {
                        keep = true
                    }
                case _ => keep = value.booleanValue()
            }
            if (keep) {
                var duplicate = false
                for (n in filtered) {
                    if (n.id == node.id) {
                        duplicate = true
                        break
                    }
                }
                if (!duplicate) {
                    filtered.add(node)
                }
            }
        }
        currentNodes = filtered
    }
    return currentNodes.toArray()
}
