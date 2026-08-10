package xslt_processor.xpath

import std.collection.*
import xslt_processor.xml.*

/**
 * 一个 xsl:key 的查询索引。
 *
 * 外层由 key 名称找到本对象，本对象再由计算后的字符串值找到对应节点。
 * 例如 key("bookById", "1001") 最终返回登记在 "1001" 下的所有 book。
 */
public class XPathKeyIndex {
    private let values = HashMap<String, ArrayList<XmlNode>>()

    public init() {}

    /** 同一节点不会在同一个索引值下重复登记。 */
    public func add(value: String, node: XmlNode): Unit {
        match (values.get(value)) {
            case Some(nodes) =>
                for (current in nodes) {
                    if (current.id == node.id) {
                        return
                    }
                }
                nodes.add(node)
            case None =>
                let nodes = ArrayList<XmlNode>()
                nodes.add(node)
                values.add(value, nodes)
        }
    }

    /** 未找到时返回空数组，调用方可以直接作为空节点集合使用。 */
    public func lookup(value: String): Array<XmlNode> {
        match (values.get(value)) {
            case Some(nodes) => nodes.toArray()
            case None => []
        }
    }

    /** 复制索引容器；XML 节点本身不会被复制。 */
    public func copy(): XPathKeyIndex {
        let result = XPathKeyIndex()
        for ((value, nodes) in values) {
            for (node in nodes) {
                result.add(value, node)
            }
        }
        result
    }
}

/**
 * XPath 表达式求值上下文。
 *
 * 它只保存一次求值所需的状态：
 * - nodeList 和 position 决定当前节点、position() 与 last()；
 * - variables、namespaces 和 keys 提供名称查询；
 * - root 表示本次查询的文档根；
 * - initialCurrentNode 为 XSLT current() 保留最初的当前节点。
 *
 * XPathExpression 描述“计算什么”，XPathEvaluator 负责“怎样计算”；
 * ExprContext 本身不解析表达式，也不执行运算符。
 */
public class ExprContext {
    /** 当前参与计算的节点集合。position 使用从 0 开始的内部下标。 */
    public var nodeList: Array<XmlNode>
    public var position: Int64

    /** 文档根、XSLT current() 的稳定节点和可选的父级作用域。 */
    public let root: ?XmlNode
    public let initialCurrentNode: ?XmlNode
    public let parent: ?ExprContext

    /** 找到第一个结果后是否允许提前停止。只能用于不需要完整节点集的查找。 */
    public var returnOnFirstMatch: Bool = false

    /** HTML 风格查询时忽略元素名和属性名的 ASCII 大小写。 */
    public var caseInsensitive: Bool = false

    /** 为 true 时，求值器可以忽略值为空字符串的属性。 */
    public var ignoreEmptyAttributes: Bool = false

    /** XSLT 2.0/3.0 扩展函数据此检查样式表版本。 */
    public var xsltVersion: String = "1.0"

    /** format-number() 使用的有效默认 decimal-format。 */
    public var decimalFormatSettings: XPathDecimalFormatSettings = XPathDecimalFormatSettings()

    private let variables = HashMap<String, XPathValue>()
    private let namespaces = HashMap<String, String>()
    private let keys = HashMap<String, XPathKeyIndex>()

    public init(
        nodeList: Array<XmlNode>,
        position!: Int64 = 0,
        root!: ?XmlNode = None,
        initialCurrentNode!: ?XmlNode = None,
        parent!: ?ExprContext = None
    ) {
        this.nodeList = nodeList
        this.position = position
        this.parent = parent

        this.root = match (root) {
            case Some(node) => Some(node)
            case None =>
                if (nodeList.isEmpty()) {
                    None
                } else {
                    Some(findContextRoot(nodeList[0]))
                }
        }

        this.initialCurrentNode = match (initialCurrentNode) {
            case Some(node) => Some(node)
            case None => nodeAt(nodeList, position)
        }

        // 这两个前缀由 XML 规范预先定义，不要求文档再次声明。
        namespaces.add("xml", XML_NAMESPACE_URI)
        namespaces.add("xmlns", XMLNS_NAMESPACE_URI)
    }

    /** 返回当前节点；空节点集或位置越界时返回 None。 */
    public func currentNode(): ?XmlNode {
        nodeAt(nodeList, position)
    }

    /** 当前节点集大小，供 XPath last() 使用。 */
    public func size(): Int64 {
        nodeList.size
    }

    /** XPath position() 使用从 1 开始的位置。无有效当前节点时返回 0。 */
    public func xpathPosition(): Int64 {
        if (currentNode().isNone()) {
            0
        } else {
            position + 1
        }
    }

    public func setVariable(name: String, value: XPathValue): Unit {
        variables.add(name, value)
    }

    /** 先查当前上下文，找不到时沿 parent 向外查找。 */
    public func getVariable(name: String): ?XPathValue {
        match (variables.get(name)) {
            case Some(value) => Some(value)
            case None =>
                match (parent) {
                    case Some(outer) => outer.getVariable(name)
                    case None => None
                }
        }
    }

    public func setNamespace(prefix: String, uri: String): Unit {
        namespaces.add(prefix, uri)
    }

    /** 空字符串前缀表示默认命名空间。 */
    public func resolveNamespace(prefix: String): ?String {
        match (namespaces.get(prefix)) {
            case Some(uri) => Some(uri)
            case None =>
                match (parent) {
                    case Some(outer) => outer.resolveNamespace(prefix)
                    case None => None
                }
        }
    }

    public func registerKey(
        name: String,
        value: String,
        node: XmlNode
    ): Unit {
        match (keys.get(name)) {
            case Some(index) => index.add(value, node)
            case None =>
                let index = XPathKeyIndex()
                index.add(value, node)
                keys.add(name, index)
        }
    }

    /** 当前上下文没有该 key 名称时继续向父级查找。 */
    public func lookupKey(name: String, value: String): Array<XmlNode> {
        match (keys.get(name)) {
            case Some(index) => index.lookup(value)
            case None =>
                match (parent) {
                    case Some(outer) => outer.lookupKey(name, value)
                    case None => []
                }
        }
    }

    public func setCaseInsensitive(value: Bool): Unit {
        caseInsensitive = value
    }

    /**
     * 复制当前求值状态，并可替换节点集合和位置。
     *
     * variables、namespaces 和 key 索引会复制到新的容器；XmlNode 只共享引用，
     * 不复制 XML 子树。修改复制结果中的变量或命名空间不会影响原上下文。
     */
    public func clone(
        nodeList!: ?Array<XmlNode> = None,
        position!: ?Int64 = None
    ): ExprContext {
        let copiedNodes = match (nodeList) {
            case Some(nodes) => nodes
            case None => this.nodeList
        }
        let copiedPosition = match (position) {
            case Some(index) => index
            case None => this.position
        }

        let result = ExprContext(
            copiedNodes,
            position: copiedPosition,
            root: root,
            initialCurrentNode: initialCurrentNode,
            parent: parent
        )
        copyLocalStateTo(result)
        result
    }

    /**
     * 创建子求值上下文。
     *
     * 子上下文拥有自己的变量和命名空间表；本地找不到名称时通过 parent
     * 回到当前上下文，因此适合谓词、函数调用和模板内部的临时求值。
     */
    public func createChild(
        nodeList: Array<XmlNode>,
        position!: Int64 = 0
    ): ExprContext {
        let result = ExprContext(
            nodeList,
            position: position,
            root: root,
            initialCurrentNode: initialCurrentNode,
            parent: Some(this)
        )
        result.returnOnFirstMatch = returnOnFirstMatch
        result.caseInsensitive = caseInsensitive
        result.ignoreEmptyAttributes = ignoreEmptyAttributes
        result.xsltVersion = xsltVersion
        result.decimalFormatSettings = decimalFormatSettings.copy()
        result
    }

    private func copyLocalStateTo(target: ExprContext): Unit {
        for ((name, value) in variables) {
            target.variables.add(name, value)
        }
        for ((prefix, uri) in namespaces) {
            target.namespaces.add(prefix, uri)
        }
        for ((name, index) in keys) {
            target.keys.add(name, index.copy())
        }
        target.returnOnFirstMatch = returnOnFirstMatch
        target.caseInsensitive = caseInsensitive
        target.ignoreEmptyAttributes = ignoreEmptyAttributes
        target.xsltVersion = xsltVersion
        target.decimalFormatSettings = decimalFormatSettings.copy()
    }
}

private func nodeAt(nodes: Array<XmlNode>, position: Int64): ?XmlNode {
    if (position < 0 || position >= nodes.size) {
        None
    } else {
        Some(nodes[position])
    }
}

private func findContextRoot(node: XmlNode): XmlNode {
    var current = node
    var searching = true
    while (searching) {
        match (current.parentNode) {
            case Some(parent) => current = parent
            case None => searching = false
        }
    }
    current
}
