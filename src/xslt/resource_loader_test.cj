package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*

private let RESOURCE_XSLT_NAMESPACE = "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"

private func memoryStylesheet(resources: HashMap<String, String>, href: String): String {
    match (resources.get(href)) {
        case Some(source) => source
        case None => throw IllegalArgumentException("Missing stylesheet resource: ${href}.")
    }
}

private func resourceLoaderRejectsImportOrder(): Bool {
    let resources = HashMap<String, String>()
    resources.add(
        "base.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" + "<xsl:template name='base'/></xsl:stylesheet>"
    )
    try {
        loadStylesheet(
            "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" +
                "<xsl:template name='local'/><xsl:import href='base.xsl'/>" + "</xsl:stylesheet>",
            {href: String => memoryStylesheet(resources, href)}
        )
        false
    } catch (error: IllegalArgumentException) {
        error.message == "xsl:import must appear before the first xsl:template declaration."
    } catch (_: Exception) {
        false
    }
}

private func resourceLoaderRejectsCycle(): Bool {
    let resources = HashMap<String, String>()
    resources.add(
        "a.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" + "<xsl:include href='b.xsl'/></xsl:stylesheet>"
    )
    resources.add(
        "b.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" + "<xsl:include href='a.xsl'/></xsl:stylesheet>"
    )
    try {
        loadStylesheet(
            "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" + "<xsl:include href='a.xsl'/></xsl:stylesheet>",
            {href: String => memoryStylesheet(resources, href)}
        )
        false
    } catch (error: IllegalStateException) {
        error.message == "Circular stylesheet reference: a.xsl."
    } catch (_: Exception) {
        false
    }
}

@Test
func resourceLoaderExpandsRawNestedHrefsTest() {
    let resources = HashMap<String, String>()
    resources.add(
        "common.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE} xmlns:ex='urn:example'>" +
            "<xsl:include href='nested.xsl'/>" + "<xsl:template name='common'/></xsl:stylesheet>"
    )
    resources.add(
        "nested.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" +
            "<xsl:template match='/' name='nested'><result/></xsl:template>" + "</xsl:stylesheet>"
    )
    let requested = ArrayList<String>()
    let stylesheet = loadStylesheet(
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" + "<xsl:include href='common.xsl'/>" +
            "<xsl:template name='local'/></xsl:stylesheet>",
        {
            href: String =>
                requested.add(href)
                memoryStylesheet(resources, href)
        }
    )

    @Expect(requested.size, 2)
    @Expect(requested[0], "common.xsl")
    @Expect(requested[1], "nested.xsl")
    @Expect(stylesheet.references.isEmpty(), true)
    @Expect(stylesheet.templates.size, 3)
    @Expect(stylesheet.templates[0].name, Some("nested"))
    @Expect(stylesheet.templates[1].name, Some("common"))
    @Expect(stylesheet.templates[2].name, Some("local"))
    @Expect(stylesheet.namespaceUri("ex"), Some("urn:example"))

    let output = xsltTransformDocument(parseXml("<input/>"), stylesheet, [])
    @Expect(output.getElementsByTagName("result").size, 1)
}

@Test
func resourceLoaderPreservesInputAndAllowsOutputBeforeImportTest() {
    let resources = HashMap<String, String>()
    resources.add(
        "base.xsl",
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" +
            "<xsl:template match='/' name='base'><base/></xsl:template>" + "</xsl:stylesheet>"
    )
    let original = parseXml(
        "<xsl:stylesheet version='1.0' ${RESOURCE_XSLT_NAMESPACE}>" +
            "<xsl:output method='html'/><xsl:import href='base.xsl'/>" + "</xsl:stylesheet>")
    let originalRoot = original.documentElement().getOrThrow()
    let expanded = expandStylesheetResources(
        original,
        {href: String => memoryStylesheet(resources, href)}
    )

    @Expect(originalRoot.childNodes.size, 2)
    @Expect(expanded.documentElement().getOrThrow().childNodes.size, 2)
    let stylesheet = analyzeStylesheetDocument(expanded)
    @Expect(stylesheet.references.isEmpty(), true)
    @Expect(stylesheet.templates.size, 1)
}

@Test
func resourceLoaderRejectsInvalidSchedulingTest() {
    @Expect(resourceLoaderRejectsImportOrder(), true)
    @Expect(resourceLoaderRejectsCycle(), true)
}
