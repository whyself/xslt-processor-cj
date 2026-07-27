package xslt_processor.xml

import std.collection.*

/** XML 规范保留的命名空间标识符。 */
public let XML_NAMESPACE_URI: String = "http://www.w3.org/XML/1998/namespace" // cjlint-ignore !G.OTH.03 protocol identifier
/** Namespaces in XML 规范保留的声明命名空间标识符。 */
public let XMLNS_NAMESPACE_URI: String = "http://www.w3.org/2000/xmlns/" // cjlint-ignore !G.OTH.03 protocol identifier

/** XML 中可能出现的节点种类，数字与标准 DOM 保持一致。 */
public enum NodeType <: Equatable<NodeType> {
    | Element
    | Attribute
    | Text
    | CDataSection
    | EntityReference
    | Entity
    | ProcessingInstruction
    | Comment
    | Document
    | DocumentType
    | DocumentFragment
    | Notation

    public func toDomCode(): Int64 {
        match (this) {
            case Element => 1
            case Attribute => 2
            case Text => 3
            case CDataSection => 4
            case EntityReference => 5
            case Entity => 6
            case ProcessingInstruction => 7
            case Comment => 8
            case Document => 9
            case DocumentType => 10
            case DocumentFragment => 11
            case Notation => 12
        }
    }

    public override operator func ==(other: NodeType): Bool {
        toDomCode() == other.toDomCode()
    }
}

private var nextXmlNodeId: Int64 = 1

private func newXmlNodeId(): Int64 {
    let value = nextXmlNodeId
    nextXmlNodeId++
    value
}

/**
 * XML 树的通用节点。
 *
 * - childNodes 保存真正的子节点；
 * - attributes 单独保存属性；
 * - parentNode 和 ownerDocument 用来向上查找。
 *
 * 这些集合公开是为了让后续 XPath、XSLT 代码直接遍历。新增、移动或删除
 * 子节点时仍应使用本类方法，以便同步 parentNode。
 */
public open class XmlNode {
    public let id: Int64 = newXmlNodeId()
    public let nodeType: NodeType
    public let nodeName: String
    public var nodeValue: String
    public let namespaceUri: ?String
    public let prefix: ?String
    public let localName: String

    public var ownerDocument: ?XmlDocument
    public var parentNode: ?XmlNode = None
    public var escape: Bool = true

    public let childNodes: ArrayList<XmlNode> = ArrayList<XmlNode>()
    public let attributes: ArrayList<XmlNode> = ArrayList<XmlNode>()

    public init(
        nodeType: NodeType,
        nodeName: String,
        nodeValue!: String = "",
        ownerDocument!: ?XmlDocument = None,
        namespaceUri!: ?String = None
    ) {
        this.nodeType = nodeType
        this.nodeName = nodeName
        this.nodeValue = nodeValue
        this.ownerDocument = ownerDocument
        this.namespaceUri = namespaceUri

        let parts = nodeName.split(":")
        if (parts.size > 1) {
            this.prefix = Some(parts[0])
            this.localName = parts[1]
        } else {
            this.prefix = None
            this.localName = nodeName
        }
    }

    public func firstChild(): ?XmlNode {
        if (childNodes.isEmpty()) {
            None
        } else {
            Some(childNodes[0])
        }
    }

    public func lastChild(): ?XmlNode {
        if (childNodes.isEmpty()) {
            None
        } else {
            Some(childNodes[childNodes.size - 1])
        }
    }

    public func previousSibling(): ?XmlNode {
        match (parentNode) {
            case Some(parent) =>
                let index = parent.childIndex(this)
                if (index > 0) {
                    Some(parent.childNodes[index - 1])
                } else {
                    None
                }
            case None => None
        }
    }

    public func nextSibling(): ?XmlNode {
        match (parentNode) {
            case Some(parent) =>
                let index = parent.childIndex(this)
                if (index >= 0 && index + 1 < parent.childNodes.size) {
                    Some(parent.childNodes[index + 1])
                } else {
                    None
                }
            case None => None
        }
    }

    /** 节点已有父节点时，先从旧位置移出，再追加到当前节点。 */
    public func appendChild(node: XmlNode): Unit {
        detach(node)
        childNodes.add(node)
        node.parentNode = Some(this)
        node.changeOwner(effectiveDocument())
    }

    public func insertBefore(node: XmlNode, reference: XmlNode): Bool {
        if (refEq(node, reference)) {
            return childIndex(reference) >= 0
        }
        if (childIndex(reference) < 0) {
            return false
        }
        detach(node)
        let index = childIndex(reference)
        childNodes.add(node, at: index)
        node.parentNode = Some(this)
        node.changeOwner(effectiveDocument())
        true
    }

    public func replaceChild(node: XmlNode, oldNode: XmlNode): Bool {
        if (refEq(node, oldNode)) {
            return childIndex(oldNode) >= 0
        }
        if (childIndex(oldNode) < 0) {
            return false
        }
        detach(node)
        let index = childIndex(oldNode)
        childNodes[index] = node
        oldNode.parentNode = None
        node.parentNode = Some(this)
        node.changeOwner(effectiveDocument())
        true
    }

    public func removeChild(node: XmlNode): Bool {
        let index = childIndex(node)
        if (index < 0) {
            return false
        }
        childNodes.remove(at: index)
        node.parentNode = None
        true
    }

    public func setAttribute(name: String, value: String): Unit {
        for (attribute in attributes) {
            if (attribute.nodeName == name) {
                attribute.nodeValue = value
                return
            }
        }
        setAttributeNode(
            XmlNode(
                NodeType.Attribute,
                name,
                nodeValue: value,
                ownerDocument: effectiveDocument()
            )
        )
    }

    public func setAttributeNS(namespaceUri: String, name: String, value: String): Unit {
        let parts = name.split(":")
        let wantedLocalName = if (parts.size > 1) {
            parts[1]
        } else {
            name
        }
        for (attribute in attributes) {
            if (attribute.namespaceUri == Some(namespaceUri) && attribute.localName == wantedLocalName) {
                attribute.nodeValue = value
                return
            }
        }
        setAttributeNode(
            XmlNode(
                NodeType.Attribute,
                name,
                nodeValue: value,
                ownerDocument: effectiveDocument(),
                namespaceUri: Some(namespaceUri)
            )
        )
    }

    /** 供 XML 解析器挂载 createAttribute 创建的属性节点。 */
    public func setAttributeNode(attribute: XmlNode): Unit {
        if (attribute.nodeType != NodeType.Attribute) {
            throw IllegalArgumentException("The node is not an XML attribute")
        }
        attribute.parentNode = Some(this)
        attribute.changeOwner(effectiveDocument())
        attributes.add(attribute)
    }

    public func getAttribute(name: String): ?String {
        for (attribute in attributes) {
            if (attribute.nodeName == name) {
                return Some(attribute.nodeValue)
            }
        }
        None
    }

    public func getAttributeNS(namespaceUri: String, localName: String): ?String {
        for (attribute in attributes) {
            if (attribute.namespaceUri == Some(namespaceUri) && attribute.localName == localName) {
                return Some(attribute.nodeValue)
            }
        }
        None
    }

    public func hasAttribute(name: String): Bool {
        match (getAttribute(name)) {
            case Some(_) => true
            case None => false
        }
    }

    public func removeAttribute(name: String): Bool {
        var index: Int64 = 0
        while (index < attributes.size) {
            if (attributes[index].nodeName == name) {
                attributes[index].parentNode = None
                attributes.remove(at: index)
                return true
            }
            index++
        }
        false
    }

    /** 查找全部后代元素；"*" 表示任意标签名。 */
    public func getElementsByTagName(name: String): Array<XmlNode> {
        let result = ArrayList<XmlNode>()
        collectByTagName(name, result)
        result.toArray()
    }

    /** 两个参数均支持 "*" 通配符。 */
    public func getElementsByTagNameNS(
        namespaceUri: String,
        localName: String
    ): Array<XmlNode> {
        let result = ArrayList<XmlNode>()
        collectByNamespace(namespaceUri, localName, result)
        result.toArray()
    }

    public func getElementById(wantedId: String): ?XmlNode {
        for (child in childNodes) {
            if (child.nodeType == NodeType.Element) {
                match (child.getAttribute("id")) {
                    case Some(value) =>
                        if (value == wantedId) {
                            return Some(child)
                        }
                    case None => ()
                }
                match (child.getElementById(wantedId)) {
                    case Some(found) => return Some(found)
                    case None => ()
                }
            }
        }
        None
    }

    public func getAncestorByLocalName(name: String): ?XmlNode {
        var current = parentNode
        while (true) {
            match (current) {
                case Some(node) =>
                    if (node.localName == name) {
                        return Some(node)
                    }
                    current = node.parentNode
                case None => return None
            }
        }
        None
    }

    /** 递归复制节点、属性和子节点；新树使用新的节点 ID。 */
    public func cloneNode(deep!: Bool = true): XmlNode {
        let copy: XmlNode = if (nodeType == NodeType.Document) {
            XmlDocument()
        } else {
            XmlNode(
                nodeType,
                nodeName,
                nodeValue: nodeValue,
                ownerDocument: ownerDocument,
                namespaceUri: namespaceUri
            )
        }
        copy.escape = escape
        for (attribute in attributes) {
            copy.setAttributeNode(attribute.cloneNode(deep: false))
        }
        if (deep) {
            for (child in childNodes) {
                copy.appendChild(child.cloneNode())
            }
        }
        copy
    }

    private func collectByTagName(name: String, result: ArrayList<XmlNode>): Unit {
        for (child in childNodes) {
            if (child.nodeType == NodeType.Element) {
                if (name == "*" || child.nodeName == name) {
                    result.add(child)
                }
                child.collectByTagName(name, result)
            }
        }
    }

    private func collectByNamespace(
        namespaceUri: String,
        localName: String,
        result: ArrayList<XmlNode>
    ): Unit {
        for (child in childNodes) {
            if (child.nodeType == NodeType.Element) {
                let namespaceMatches = namespaceUri == "*" || child.namespaceUri == Some(namespaceUri)
                let nameMatches = localName == "*" || child.localName == localName
                if (namespaceMatches && nameMatches) {
                    result.add(child)
                }
                child.collectByNamespace(namespaceUri, localName, result)
            }
        }
    }

    private func childIndex(wanted: XmlNode): Int64 {
        var index: Int64 = 0
        while (index < childNodes.size) {
            if (refEq(childNodes[index], wanted)) {
                return index
            }
            index++
        }
        -1
    }

    private func detach(node: XmlNode): Unit {
        match (node.parentNode) {
            case Some(parent) => parent.removeChild(node)
            case None => ()
        }
    }

    private func effectiveDocument(): ?XmlDocument {
        match (this as XmlDocument) {
            case Some(document) => Some(document)
            case None => ownerDocument
        }
    }

    private func changeOwner(document: ?XmlDocument): Unit {
        ownerDocument = if (nodeType == NodeType.Document) {
            None
        } else {
            document
        }
        for (attribute in attributes) {
            attribute.changeOwner(document)
        }
        for (child in childNodes) {
            child.changeOwner(document)
        }
    }
}
