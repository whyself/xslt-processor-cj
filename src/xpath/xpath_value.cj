package xslt_processor.xpath

import std.collection.*
import std.convert.*
import xslt_processor.xml.*

/**
 * XPath 计算结果。
 *
 * XPath 1.0 只有字符串、数字、布尔值和节点集合四种基本结果，因此使用一个
 * 枚举即可，不需要像上游一样为每种结果建立一个类。
 */
public enum XPathValue {
    | StringValue(String)
    | NumberValue(Float64)
    | BooleanValue(Bool)
    | NodeSetValue(Array<XmlNode>)

    public func stringValue(): String {
        match (this) {
            case StringValue(value) => value
            case NumberValue(value) => "${value}"
            case BooleanValue(value) =>
                if (value) {
                    "true"
                } else {
                    "false"
                }
            case NodeSetValue(nodes) =>
                if (nodes.isEmpty()) {
                    ""
                } else {
                    xmlNodeStringValue(nodes[0])
                }
        }
    }

    public func numberValue(): Float64 {
        match (this) {
            case NumberValue(value) => value
            case BooleanValue(value) =>
                if (value) {
                    1.0
                } else {
                    0.0
                }
            case _ => try {
                Float64.parse(stringValue().trimAscii())
            } catch (_: IllegalArgumentException) {
                Float64.NaN
            }
        }
    }

    public func booleanValue(): Bool {
        match (this) {
            case BooleanValue(value) => value
            case StringValue(value) => !value.isEmpty()
            case NumberValue(value) => value != 0.0 && !value.isNaN()
            case NodeSetValue(nodes) => !nodes.isEmpty()
        }
    }

    public func nodeSetValue(): Array<XmlNode> {
        match (this) {
            case NodeSetValue(nodes) => nodes
            case _ => throw IllegalStateException("This XPath value is not a node set")
        }
    }
}

/** XPath 中元素和文档的字符串值，是其全部后代文本的连接结果。 */
private func xmlNodeStringValue(node: XmlNode): String {
    if (node.nodeType == NodeType.Attribute || node.nodeType == NodeType.Text || node.nodeType == NodeType.CDataSection) {
        return node.nodeValue
    }

    let result = StringBuilder()
    appendText(node, result)
    result.toString()
}

private func appendText(node: XmlNode, result: StringBuilder): Unit {
    for (child in node.childNodes) {
        if (child.nodeType == NodeType.Text || child.nodeType == NodeType.CDataSection) {
            result.append(child.nodeValue)
        } else if (child.nodeType == NodeType.Element || child.nodeType == NodeType.Document || child.nodeType == NodeType
            .DocumentFragment) {
            appendText(child, result)
        }
    }
}
