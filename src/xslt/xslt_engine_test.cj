package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func transformSources(
    inputSource: String,
    stylesheetSource: String,
    parameters!: Array<(String, XPathValue)> = []
): XmlDocument {
    xsltTransformDocument(
        parseXml(inputSource),
        analyzeStylesheetDocument(parseXml(stylesheetSource)),
        parameters
    )
}

private func engineXml(document: XmlDocument): String {
    let options = XmlSerializerOptions()
    options.omitXmlDeclaration = true
    XmlSerializer(options: options).xml(document)
}

@Test
func xsltEngineTransformsRootTemplateTest() {
    let output = transformSources(
        "<catalog><book><title>CJ</title></book></catalog>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='/'>" + "<result><xsl:value-of select='catalog/book/title'/></result>" +
            "</xsl:template></xsl:stylesheet>"
    )

    @Expect(engineXml(output), "<result>CJ</result>")
}

@Test
func xsltEnginePreservesExternalParameterTest() {
    let output = transformSources(
        "<root/>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:param name='label' select=\"'default'\"/>" + "<xsl:template match='/'>" +
            "<result><xsl:value-of select='$label'/></result>" + "</xsl:template></xsl:stylesheet>",
        parameters: [("label", XPathValue.StringValue("external"))]
    )

    @Expect(engineXml(output), "<result>external</result>")
}

@Test
func xsltEngineExecutesGlobalBindingsInDeclarationOrderTest() {
    let output = transformSources(
        "<root/>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:variable name='first' select=\"'A'\"/>" + "<xsl:variable name='second'>" +
            "<xsl:value-of select='$first'/><xsl:text>B</xsl:text>" + "</xsl:variable><xsl:template match='/'>" +
            "<result><xsl:value-of select='$second'/></result>" + "</xsl:template></xsl:stylesheet>"
    )

    @Expect(engineXml(output), "<result>AB</result>")
}

@Test
func xsltEngineReturnsEmptyDocumentWithoutRootMatchTest() {
    let output = transformSources(
        "<root/>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='missing'><result/></xsl:template>" + "</xsl:stylesheet>"
    )

    @Expect(output.childNodes.isEmpty(), true)
}

@Test
func xsltEngineRejectsUnloadedStylesheetReferenceTest() {
    var rejected = false
    try {
        transformSources(
            "<root/>",
            "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
                "<xsl:include href='common.xsl'/>" + "</xsl:stylesheet>"
        )
    } catch (error: IllegalStateException) {
        rejected = error.message == "External stylesheet references must be loaded before transform."
    } catch (_: Exception) {
        rejected = false
    }

    @Expect(rejected, true)
}
