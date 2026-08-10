package xslt_processor.xml

/**
 * 一棵 XML 树的入口。
 *
 * XmlDocument 自身也是节点，因此查找、遍历和克隆都复用 XmlNode；
 * 额外提供 create... 工厂，保证新节点自动记录所属文档。
 */
public class XmlDocument <: XmlNode {
    public init() {
        super(NodeType.Document, "#document")
    }

    /** 返回文档根元素；注释和 DTD 不会被误认为根元素。 */
    public func documentElement(): ?XmlNode {
        for (child in childNodes) {
            if (child.nodeType == NodeType.Element) {
                return Some(child)
            }
        }
        None
    }

    public func createElement(name: String): XmlNode {
        XmlNode(NodeType.Element, name, ownerDocument: Some(this))
    }

    public func createElementNS(namespaceUri: String, name: String): XmlNode {
        XmlNode(
            NodeType.Element,
            name,
            ownerDocument: Some(this),
            namespaceUri: Some(namespaceUri)
        )
    }

    public func createDocumentFragment(): XmlNode {
        XmlNode(
            NodeType.DocumentFragment,
            "#document-fragment",
            ownerDocument: Some(this)
        )
    }

    public func createTextNode(value: String): XmlNode {
        XmlNode(
            NodeType.Text,
            "#text",
            nodeValue: value,
            ownerDocument: Some(this)
        )
    }

    /** 与上游同名；仓颉版不再维护第二套 transformedNodeValue。 */
    public func createTransformedTextNode(value: String): XmlNode {
        createTextNode(value)
    }

    public func createAttribute(name: String): XmlNode {
        XmlNode(NodeType.Attribute, name, ownerDocument: Some(this))
    }

    public func createAttributeNS(namespaceUri: String, name: String): XmlNode {
        XmlNode(
            NodeType.Attribute,
            name,
            ownerDocument: Some(this),
            namespaceUri: Some(namespaceUri)
        )
    }

    public func createComment(data: String): XmlNode {
        XmlNode(
            NodeType.Comment,
            "#comment",
            nodeValue: data,
            ownerDocument: Some(this)
        )
    }

    public func createCDATASection(data: String): XmlNode {
        XmlNode(
            NodeType.CDataSection,
            "#cdata-section",
            nodeValue: data,
            ownerDocument: Some(this)
        )
    }

    public func createDTDSection(data: String): XmlNode {
        XmlNode(
            NodeType.DocumentType,
            "#dtd-section",
            nodeValue: data,
            ownerDocument: Some(this)
        )
    }

    public func createProcessingInstruction(
        target: String,
        data: String
    ): XmlNode {
        XmlNode(
            NodeType.ProcessingInstruction,
            target,
            nodeValue: data,
            ownerDocument: Some(this)
        )
    }
}
