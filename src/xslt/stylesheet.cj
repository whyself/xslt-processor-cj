package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

/** XSLT 规范命名空间标识符。 */
public let XSLT_NAMESPACE_URI: String = "http://www.w3.org/1999/XSL/Transform" // cjlint-ignore !G.OTH.03 protocol identifier

/** xsl:output 的输出方式。Custom 用于扩展的限定名称。 */
public enum StylesheetOutputMethod {
    | Xml
    | Html
    | Text
    | Custom(String)
}

/** xsl:include 与 xsl:import 的区别由引用类型表示。 */
public enum StylesheetReferenceKind {
    | Include
    | Import
}

/** 样式表中声明的一个前缀与命名空间地址。 */
public class StylesheetNamespace {
    public let prefix: String
    public let uri: String

    public init(prefix: String, uri: String) {
        this.prefix = prefix
        this.uri = uri
    }
}

/** 分析 xsl:output 后得到的输出配置。 */
public class StylesheetOutput <: XmlSerializerOptions {
    public var method: StylesheetOutputMethod = StylesheetOutputMethod.Xml
    public var mediaType: ?String = None

    public init() {
        super()
    }
}

/**
 * 一条模板规则。
 *
 * sourceNode 保存原始 xsl:template 节点及其指令子树；其他字段保存分析后经常
 * 使用的数据，避免模板匹配时反复读取 XML 属性。
 */
public class XsltTemplateRule {
    public let sourceNode: XmlNode
    public let matchPattern: ?XPathExpression
    public let name: ?String
    public let mode: ?String
    public let declarationOrder: Int64
    public let parameters: ArrayList<XsltBinding> = ArrayList<XsltBinding>()

    public init(
        sourceNode: XmlNode,
        matchPattern!: ?XPathExpression = None,
        name!: ?String = None,
        mode!: ?String = None,
        declarationOrder!: Int64 = 0
    ) {
        this.sourceNode = sourceNode
        this.matchPattern = matchPattern
        this.name = name
        this.mode = mode
        this.declarationOrder = declarationOrder
    }
}

/** 全局或模板内的 xsl:variable / xsl:param 声明。 */
public class XsltBinding {
    public let sourceNode: XmlNode
    public let name: String
    public let namespaceUri: ?String
    public let select: ?XPathExpression
    public let isParameter: Bool

    public init(
        sourceNode: XmlNode,
        name: String,
        namespaceUri!: ?String = None,
        select!: ?XPathExpression = None,
        isParameter!: Bool = false
    ) {
        this.sourceNode = sourceNode
        this.name = name
        this.namespaceUri = namespaceUri
        this.select = select
        this.isParameter = isParameter
    }
}

/** xsl:key 声明，供 XPath key() 函数建立索引。 */
public class XsltKeyDeclaration {
    public let sourceNode: XmlNode
    public let name: String
    public let matchPattern: XPathExpression
    public let use: XPathExpression

    public init(
        sourceNode: XmlNode,
        name: String,
        matchPattern: XPathExpression,
        use: XPathExpression
    ) {
        this.sourceNode = sourceNode
        this.name = name
        this.matchPattern = matchPattern
        this.use = use
    }
}

/** 一次转换前按 xsl:key 声明展开出的索引项。 */
public class XsltKeyEntry {
    public let name: String
    public let value: String
    public let node: XmlNode

    public init(name: String, value: String, node: XmlNode) {
        this.name = name
        this.value = value
        this.node = node
    }
}

/** 外部样式表引用；加载完成后 stylesheet 保存分析结果。 */
public class StylesheetReference {
    public let sourceNode: XmlNode
    public let href: String
    public let kind: StylesheetReferenceKind
    public var stylesheet: ?Stylesheet = None

    public init(
        sourceNode: XmlNode,
        href: String,
        kind: StylesheetReferenceKind
    ) {
        this.sourceNode = sourceNode
        this.href = href
        this.kind = kind
    }
}

/** 一条 xsl:decimal-format 声明；None 表示对应属性未出现。 */
public class XsltDecimalFormat {
    public let name: ?String
    public var decimalSeparator: ?String = None
    public var groupingSeparator: ?String = None
    public var infinity: ?String = None
    public var minusSign: ?String = None
    public var nan: ?String = None
    public var percent: ?String = None
    public var perMille: ?String = None
    public var zeroDigit: ?String = None
    public var digit: ?String = None
    public var patternSeparator: ?String = None

    public init(name!: ?String = None) {
        this.name = name
    }
}

/**
 * 分析完成后的 XSLT 样式表。
 *
 * 这里只保存规则，不负责解析 XML、选择模板或执行指令。
 */
public class Stylesheet {
    public let sourceDocument: XmlDocument
    public let version: String
    public let output: StylesheetOutput = StylesheetOutput()
    public let templates: ArrayList<XsltTemplateRule> = ArrayList<XsltTemplateRule>()
    public let globalBindings: ArrayList<XsltBinding> = ArrayList<XsltBinding>()
    public let keys: ArrayList<XsltKeyDeclaration> = ArrayList<XsltKeyDeclaration>()
    public let preparedKeyEntries: ArrayList<XsltKeyEntry> = ArrayList<XsltKeyEntry>()
    public let references: ArrayList<StylesheetReference> = ArrayList<StylesheetReference>()
    public let decimalFormats: ArrayList<XsltDecimalFormat> = ArrayList<XsltDecimalFormat>()
    public let namespaces: ArrayList<StylesheetNamespace> = ArrayList<StylesheetNamespace>()

    public init(sourceDocument: XmlDocument, version!: String = "1.0") {
        this.sourceDocument = sourceDocument
        this.version = version
    }

    public func addNamespace(prefix: String, uri: String): Unit {
        namespaces.add(StylesheetNamespace(prefix, uri))
    }

    public func namespaceUri(prefix: String): ?String {
        for (namespace in namespaces) {
            if (namespace.prefix == prefix) {
                return Some(namespace.uri)
            }
        }
        None
    }

    public func addTemplate(template: XsltTemplateRule): Unit {
        templates.add(template)
    }

    public func findNamedTemplate(name: String): ?XsltTemplateRule {
        for (template in templates) {
            match (template.name) {
                case Some(templateName) =>
                    if (templateName == name) {
                        return Some(template)
                    }
                case None => ()
            }
        }
        None
    }

    public func addGlobalBinding(binding: XsltBinding): Unit {
        globalBindings.add(binding)
    }

    public func findGlobalBinding(name: String): ?XsltBinding {
        for (binding in globalBindings) {
            if (binding.name == name) {
                return Some(binding)
            }
        }
        None
    }

    public func addKey(key: XsltKeyDeclaration): Unit {
        keys.add(key)
    }

    public func findKey(name: String): ?XsltKeyDeclaration {
        for (key in keys) {
            if (key.name == name) {
                return Some(key)
            }
        }
        None
    }

    public func addReference(reference: StylesheetReference): Unit {
        references.add(reference)
    }
}
