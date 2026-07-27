package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*

private func isXsltResourceElement(node: XmlNode, localName: String): Bool {
    if (node.nodeType != NodeType.Element || node.localName != localName) {
        return false
    }
    match (node.namespaceUri) {
        case Some(uri) => uri == XSLT_NAMESPACE_URI
        case None => node.prefix == Some("xsl")
    }
}

private func requiredStylesheetHref(node: XmlNode): String {
    match (node.getAttribute("href")) {
        case Some(href) =>
            if (href.isEmpty()) {
                throw IllegalArgumentException("xsl:${node.localName} requires attribute href.")
            }
            href
        case None => throw IllegalArgumentException("xsl:${node.localName} requires attribute href.")
    }
}

private func activeStylesheetContains(activeHrefs: ArrayList<String>, href: String): Bool {
    for (active in activeHrefs) {
        if (active == href) {
            return true
        }
    }
    false
}

private func mergeStylesheetNamespaces(destination: XmlNode, source: XmlNode): Unit {
    for (attribute in source.attributes) {
        let namespaceDeclaration = attribute.nodeName == "xmlns" || attribute.prefix == Some("xmlns")
        if (!namespaceDeclaration) {
            continue
        }
        match (destination.getAttribute(attribute.nodeName)) {
            case Some(value) =>
                if (value != attribute.nodeValue) {
                    throw IllegalArgumentException(
                        "Conflicting stylesheet namespace declaration: ${attribute.nodeName}.")
                }
            case None => destination.setAttributeNode(attribute.cloneNode(deep: false))
        }
    }
}

private func loadedStylesheetRoot(document: XmlDocument, href: String): XmlNode {
    match (document.documentElement()) {
        case Some(root) =>
            if (isXsltResourceElement(root, "stylesheet")) {
                root
            } else if (isXsltResourceElement(root, "transform")) {
                root
            } else {
                throw IllegalArgumentException("Loaded resource is not an XSLT stylesheet: ${href}.")
            }
        case None => throw IllegalArgumentException("Loaded stylesheet has no root element: ${href}.")
    }
}

private func hasTopLevelTemplate(root: XmlNode): Bool {
    for (child in root.childNodes) {
        if (isXsltResourceElement(child, "template")) {
            return true
        }
    }
    false
}

private func expandStylesheetDocument(
    document: XmlDocument,
    referenceName: String,
    readResource: (String) -> String,
    activeHrefs: ArrayList<String>
): Unit {
    let root = loadedStylesheetRoot(document, referenceName)
    let originalChildren = root.childNodes.toArray()
    var templateSeen = false

    for (child in originalChildren) {
        let includeReference = isXsltResourceElement(child, "include")
        let importReference = isXsltResourceElement(child, "import")
        if (!includeReference && !importReference) {
            if (isXsltResourceElement(child, "template")) {
                templateSeen = true
            }
            continue
        }
        if (importReference && templateSeen) {
            throw IllegalArgumentException("xsl:import must appear before the first xsl:template declaration.")
        }

        let href = requiredStylesheetHref(child)
        if (activeStylesheetContains(activeHrefs, href)) {
            throw IllegalStateException("Circular stylesheet reference: ${href}.")
        }

        activeHrefs.add(href)
        let includedDocument: XmlDocument
        try {
            includedDocument = parseXml(readResource(href))
            expandStylesheetDocument(includedDocument, href, readResource, activeHrefs)
            activeHrefs.remove(at: activeHrefs.size - 1)
        } catch (error: Exception) {
            activeHrefs.remove(at: activeHrefs.size - 1)
            throw error
        }

        let includedRoot = loadedStylesheetRoot(includedDocument, href)
        mergeStylesheetNamespaces(root, includedRoot)
        if (hasTopLevelTemplate(includedRoot)) {
            templateSeen = true
        }
        let includedChildren = includedRoot.childNodes.toArray()
        for (includedChild in includedChildren) {
            if (!root.insertBefore(includedChild, child)) {
                throw IllegalStateException("Failed to expand stylesheet reference: ${href}.")
            }
        }
        if (!root.removeChild(child)) {
            throw IllegalStateException("Failed to remove stylesheet reference: ${href}.")
        }
    }
}

private func cloneStylesheetDocument(document: XmlDocument): XmlDocument {
    let copied = XmlDocument()
    for (child in document.childNodes) {
        copied.appendChild(child.cloneNode())
    }
    copied
}

/**
 * 递归展开 include/import，返回不修改输入 document 的新 XML 树。
 *
 * readResource 接收未经组合或改写的原始 href，并返回对应的 XSLT 文本。
 */
public func expandStylesheetResources(
    document: XmlDocument,
    readResource: (String) -> String
): XmlDocument {
    let copied = cloneStylesheetDocument(document)
    expandStylesheetDocument(copied, "(root)", readResource, ArrayList<String>())
    copied
}

/** 展开外部样式表并建立规则表。 */
public func loadStylesheet(
    source: String,
    readResource: (String) -> String
): Stylesheet {
    let document = parseXml(source)
    analyzeStylesheetDocument(expandStylesheetResources(document, readResource))
}
