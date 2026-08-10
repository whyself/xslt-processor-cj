package xslt_processor

import std.collection.*
import xslt_processor.xpath.*

private let UPSTREAM_XSLT_NAMESPACE = "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"

private func upstreamTransform(
    input: String,
    body: String,
    version!: String = "1.0",
    parameters!: Array<(String, XPathValue)> = []
): String {
    processXslt(
        input,
        "<xsl:stylesheet version='${version}' ${UPSTREAM_XSLT_NAMESPACE}>" +
            body + "</xsl:stylesheet>",
        parameters: parameters
    )
}

@Test
func upstreamSimpleAndTemplatePrecedenceCompatibilityTest() {
    let input = "<root><test name='test1'/><test name='test2'/><test name='test3'/><test name='test4'/></root>"
    let simple = upstreamTransform(
        input,
        "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
            "<xsl:template match='/'><div><xsl:apply-templates select='//test'/></div></xsl:template>"
    )
    let precedence = upstreamTransform(
        input,
        "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
            "<xsl:template match=\"test[@name='test1']\"><span>another name</span></xsl:template>" +
            "<xsl:template match='/'><div><xsl:apply-templates select='//test'/></div></xsl:template>"
    )

    @Expect(simple, "<div><span>test1</span><span>test2</span><span>test3</span><span>test4</span></div>")
    @Expect(precedence, "<div><span>another name</span><span>test2</span><span>test3</span><span>test4</span></div>")
}

@Test
func upstreamXPath20FunctionsCompatibilityTest() {
    let upper = upstreamTransform(
        "<root><name>Lily</name></root>",
        "<xsl:output method='text'/>" +
            "<xsl:template match='/'><xsl:value-of select='upper-case(root/name)'/></xsl:template>",
        version: "2.0"
    )
    let lower = upstreamTransform(
        "<root><name>Lily</name></root>",
        "<xsl:output method='text'/>" +
            "<xsl:template match='/'><xsl:value-of select='lower-case(root/name)'/></xsl:template>",
        version: "2.0"
    )
    let replaced = upstreamTransform(
        "<root><name>Lily</name></root>",
        "<xsl:output method='text'/>" +
            "<xsl:template match='/'><xsl:value-of select=\"replace(root/name, 'Li', '*')\"/></xsl:template>",
        version: "2.0"
    )

    @Expect(upper, "LILY")
    @Expect(lower, "lily")
    @Expect(replaced, "*ly")
}

@Test
func upstreamXmlToJsonCompatibilityTest() {
    let result = upstreamTransform(
        "<root><test name='test1'>test</test><test name='test2'>123</test>" +
            "<test name='test3'>{hugo}</test><test name='test4'/></root>",
        "<xsl:template match='test'><span><xsl:value-of select='xml-to-json(.)'/></span></xsl:template>" +
            "<xsl:template match='root'><xsl:element name='{local-name()}'>" +
            "<xsl:apply-templates select='test'/></xsl:element></xsl:template>" +
            "<xsl:template match='/'><xsl:apply-templates select='root'/></xsl:template>"
    )

    @Expect(result, "<root><span>\"test\"</span><span>\"123\"</span>" +
        "<span>\"{hugo}\"</span><span>\"\"</span></root>")
}

@Test
func upstreamKeyCompatibilityTest() {
    let result = upstreamTransform(
        "<people><person id='1'><name>Tarzan</name></person></people>",
        "<xsl:key name='person-by-id' match='person' use='@id'/>" +
            "<xsl:template match='/'><html><body><p>Name: " +
            "<xsl:value-of select=\"key('person-by-id', '1')/name\"/>" +
            "</p></body></html></xsl:template>"
    )

    @Expect(result, "<html><body><p>Name: Tarzan</p></body></html>")
}

@Test
func upstreamExternalStringParameterCompatibilityTest() {
    let result = upstreamTransform(
        "<root/>",
        "<xsl:param name='test'/>" +
            "<xsl:template match='/'><value><xsl:value-of select='$test'/></value></xsl:template>",
        parameters: [("test", XPathValue.StringValue("hugo"))]
    )

    @Expect(result, "<value>hugo</value>")
}

@Test
func upstreamNamespacePerNodeCompatibilityTest() {
    let result = processXslt(
        "<ClinicalDocument xmlns='http://testnamespace'><test name='test1'/>" +
            "<test name='test2'/><test name='test3'/><test name='test5'/></ClinicalDocument>",
        "<xsl:stylesheet version='1.0' ${UPSTREAM_XSLT_NAMESPACE} xmlns:n='http://testnamespace'>" +
            "<xsl:template match='/'><xsl:copy-of select='n:ClinicalDocument/n:test'/></xsl:template>" +
            "</xsl:stylesheet>"
    )

    @Expect(result, "<test xmlns=\"http://testnamespace\" name=\"test1\"/>" +
        "<test xmlns=\"http://testnamespace\" name=\"test2\"/>" +
        "<test xmlns=\"http://testnamespace\" name=\"test3\"/>" +
        "<test xmlns=\"http://testnamespace\" name=\"test5\"/>")
}

@Test
func upstreamStylesheetCommentsAreIgnoredCompatibilityTest() {
    let result = upstreamTransform(
        "<root/>",
        "<xsl:template match='/'><!--not result data--><result/></xsl:template>"
    )

    @Expect(result, "<result/>")
}
