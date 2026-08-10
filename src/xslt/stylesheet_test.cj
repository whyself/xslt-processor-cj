package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func hasNamedTemplate(value: ?XsltTemplateRule, expected: XsltTemplateRule): Bool {
    match (value) {
        case Some(template) => refEq(template, expected)
        case None => false
    }
}

private func hasBinding(value: ?XsltBinding, expected: XsltBinding): Bool {
    match (value) {
        case Some(binding) => refEq(binding, expected)
        case None => false
    }
}

@Test
func stylesheetModelTest() {
    let document = XmlDocument()
    let stylesheetNode = document.createElementNS(
        "http://www.w3.org/1999/XSL/Transform",
        "xsl:stylesheet"
    )
    document.appendChild(stylesheetNode)

    let stylesheet = Stylesheet(document)
    stylesheet.addNamespace(
        "xsl",
        "http://www.w3.org/1999/XSL/Transform"
    )
    stylesheet.output.method = StylesheetOutputMethod.Html
    stylesheet.output.omitXmlDeclaration = true

    let templateNode = document.createElementNS(
        "http://www.w3.org/1999/XSL/Transform",
        "xsl:template"
    )
    let template = XsltTemplateRule(
        templateNode,
        name: Some("show-book"),
        declarationOrder: 1
    )
    stylesheet.addTemplate(template)

    let bindingNode = document.createElementNS(
        "http://www.w3.org/1999/XSL/Transform",
        "xsl:param"
    )
    let binding = XsltBinding(
        bindingNode,
        "language",
        select: Some(XPathExpression.Literal("zh")),
        isParameter: true
    )
    stylesheet.addGlobalBinding(binding)

    @Expect(
        stylesheet.namespaceUri("xsl"),
        Some("http://www.w3.org/1999/XSL/Transform")
    )
    @Expect(hasNamedTemplate(stylesheet.findNamedTemplate("show-book"), template), true)
    @Expect(hasBinding(stylesheet.findGlobalBinding("language"), binding), true)
    @Expect(stylesheet.output.omitXmlDeclaration, true)
}

@Test
func stylesheetDeclarationCollectionTest() {
    let document = XmlDocument()
    let source = document.createElement("xsl:key")
    let stylesheet = Stylesheet(document)
    let key = XsltKeyDeclaration(
        source,
        "by-id",
        XPathExpression.LocationPath(false, []),
        XPathExpression.LocationPath(false, [])
    )
    stylesheet.addKey(key)
    stylesheet.addReference(StylesheetReference(source, "common.xsl", StylesheetReferenceKind.Include))
    stylesheet.decimalFormats.add(XsltDecimalFormat(name: Some("money")))

    @Expect(stylesheet.keys.size, 1)
    @Expect(stylesheet.references.size, 1)
    @Expect(stylesheet.decimalFormats.size, 1)
}
