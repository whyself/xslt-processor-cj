package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func executeStylesheet(
    inputSource: String,
    stylesheetSource: String
): XmlDocument {
    let input = parseXml(inputSource)
    let stylesheetDocument = parseXml(stylesheetSource)
    let stylesheet = analyzeStylesheetDocument(stylesheetDocument)
    let output = XmlDocument()
    let context = XsltContext(
        stylesheet,
        ExprContext([input]),
        output
    )
    if (!stylesheet.templates.isEmpty()) {
        executeXsltTemplate(stylesheet.templates[0], context)
    }
    output
}

private func executorXml(document: XmlDocument): String {
    let options = XmlSerializerOptions()
    options.omitXmlDeclaration = true
    XmlSerializer(options: options).xml(document)
}

private func executorRejectsUnsupported(): Bool {
    try {
        executeStylesheet(
            "<root/>",
            "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
                "<xsl:template match='/'><xsl:number/></xsl:template>" + "</xsl:stylesheet>"
        )
        false
    } catch (error: IllegalStateException) {
        error.message == "Unsupported XSLT instruction: number."
    } catch (_: Exception) {
        false
    }
}

@Test
func instructionExecutorWritesLiteralValueTextAndIfTest() {
    let output = executeStylesheet(
        "<catalog><book id='b1'><title>CJ</title></book></catalog>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='/'>" + "<result class='item-{catalog/book/@id}'>" +
            "<xsl:value-of select='catalog/book/title'/>" + "<xsl:if test=\"catalog/book/@id = 'b1'\"><ok/></xsl:if>" +
            "<xsl:text>!</xsl:text>" + "</result>" + "</xsl:template>" + "</xsl:stylesheet>"
    )

    @Expect(
        executorXml(output),
        "<result class=\"item-b1\">CJ<ok/>!</result>"
    )
}

@Test
func instructionExecutorAppliesModesAndCallsNamedTemplateTest() {
    let output = executeStylesheet(
        "<catalog><book id='1'/><book id='2'/></catalog>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='/'>" + "<out>" + "<xsl:apply-templates select='catalog/book' mode='summary'/>" +
            "<xsl:call-template name='footer'>" + "<xsl:with-param name='label' select=\"'done'\"/>" +
            "</xsl:call-template>" + "</out>" + "</xsl:template>" + "<xsl:template match='book' mode='summary'>" +
            "<item><xsl:value-of select='@id'/></item>" + "</xsl:template>" +
            "<xsl:template match='book'><ignored/></xsl:template>" + "<xsl:template name='footer'>" +
            "<xsl:param name='label' select=\"'default'\"/>" + "<end><xsl:value-of select='$label'/></end>" +
            "</xsl:template>" + "</xsl:stylesheet>"
    )

    @Expect(
        executorXml(output),
        "<out><item>1</item><item>2</item><end>done</end></out>"
    )
}

@Test
func instructionExecutorScopesChoosesAndSortsForEachTest() {
    let output = executeStylesheet(
        "<catalog><book id='1'/><book id='2'/></catalog>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='/'>" + "<xsl:variable name='prefix' select=\"'B'\"/>" + "<xsl:choose>" +
            "<xsl:when test='count(catalog/book) = 2'>" + "<list><xsl:for-each select='catalog/book'>" +
            "<xsl:sort select='@id' data-type='number' order='descending'/>" +
            "<xsl:value-of select='$prefix'/><xsl:value-of select='@id'/>" + "</xsl:for-each></list>" + "</xsl:when>" +
            "<xsl:otherwise><wrong/></xsl:otherwise>" + "</xsl:choose>" + "</xsl:template>" + "</xsl:stylesheet>"
    )

    @Expect(executorXml(output), "<list>B2B1</list>")
}

@Test
func instructionExecutorCopiesBuildsAttributesAndCommentsTest() {
    let output = executeStylesheet(
        "<catalog><book id='b1'><title>CJ</title></book></catalog>",
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:template match='/'>" + "<out>" + "<xsl:copy-of select='catalog/book'/>" +
            "<xsl:apply-templates select='catalog/book' mode='copy'/>" +
            "<xsl:comment><xsl:text>note</xsl:text></xsl:comment>" + "<xsl:element name='dynamic'>" +
            "<xsl:attribute name='kind'>result</xsl:attribute>" + "<xsl:text>ok</xsl:text>" + "</xsl:element>" + "</out>" +
            "</xsl:template>" + "<xsl:template match='book' mode='copy'>" +
            "<xsl:copy><xsl:attribute name='copied'>yes</xsl:attribute>" + "<xsl:value-of select='title'/></xsl:copy>" +
            "</xsl:template>" + "</xsl:stylesheet>"
    )

    @Expect(
        executorXml(output),
        "<out><book id=\"b1\"><title>CJ</title></book>" +
            "<book copied=\"yes\">CJ</book>" +
            "<!--note--><dynamic kind=\"result\">ok</dynamic></out>"
    )
}

@Test
func instructionExecutorRejectsUnsupportedInstructionTest() {
    @Expect(executorRejectsUnsupported(), true)
}
