package xslt_processor

import std.collection.*
import xslt_processor.xpath.*

private let PROCESSOR_XSLT_NAMESPACE = "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"

private func processorResource(resources: HashMap<String, String>, href: String): String {
    match (resources.get(href)) {
        case Some(source) => source
        case None => throw IllegalArgumentException("Missing processor resource: ${href}.")
    }
}

@Test
func processXsltTransformsParametersAndXmlOutputTest() {
    let result = processXslt(
        "<root/>",
        "<xsl:stylesheet version='1.0' ${PROCESSOR_XSLT_NAMESPACE}>" +
            "<xsl:output method='xml' omit-xml-declaration='yes'/>" + "<xsl:param name='label' select=\"'default'\"/>" +
            "<xsl:template match='/'><result><xsl:value-of select='$label'/></result></xsl:template>" +
            "</xsl:stylesheet>",
        parameters: [("label", XPathValue.StringValue("external"))]
    )

    @Expect(result, "<result>external</result>")
}

@Test
func processXsltSelectsHtmlAndTextSerializersTest() {
    let html = processXslt(
        "<root/>",
        "<xsl:stylesheet version='1.0' ${PROCESSOR_XSLT_NAMESPACE}>" +
            "<xsl:output method='html'/><xsl:template match='/'>" +
            "<html><head><meta/></head><body><p>ok</p></body></html>" + "</xsl:template></xsl:stylesheet>"
    )
    let text = processXslt(
        "<root/>",
        "<xsl:stylesheet version='1.0' ${PROCESSOR_XSLT_NAMESPACE}>" +
            "<xsl:output method='text'/><xsl:template match='/'>" + "<ignored><xsl:text>plain</xsl:text></ignored>" +
            "</xsl:template></xsl:stylesheet>"
    )

    @Expect(html, "<html><head><meta></head><body><p>ok</p></body></html>")
    @Expect(text, "plain")
}

@Test
func processXsltWithResourcesUsesRawHrefTest() {
    let resources = HashMap<String, String>()
    resources.add(
        "https://example.test/common.xsl",
        "<xsl:stylesheet version='1.0' ${PROCESSOR_XSLT_NAMESPACE}>" +
            "<xsl:template match='/'><included/></xsl:template>" + "</xsl:stylesheet>"
    )
    let requested = ArrayList<String>()
    let result = processXsltWithResources(
        "<root/>",
        "<xsl:stylesheet version='1.0' ${PROCESSOR_XSLT_NAMESPACE}>" + "<xsl:output omit-xml-declaration='yes'/>" +
            "<xsl:include href='https://example.test/common.xsl'/>" + "</xsl:stylesheet>",
        {
            href: String =>
                requested.add(href)
                processorResource(resources, href)
        }
    )

    @Expect(requested.size, 1)
    @Expect(requested[0], "https://example.test/common.xsl")
    @Expect(result, "<included/>")
}
