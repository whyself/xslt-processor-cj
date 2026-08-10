package xslt_processor_tests

import xslt_processor.*

private func testAdvancedStylesheet(body: String): String {
    "<xsl:stylesheet version='1.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" + body + "</xsl:stylesheet>"
}

private func testTemplateExample(
    subnode: String,
    outputA: String,
    outputBAttribute!: String = " foo='bar'"
): String {
    let input = "<root><typeA/><typeB/></root>"
    let body = "<xsl:output method='xml' version='1.0' encoding='utf-8' indent='yes'/>" +
        "<xsl:template match='*|/*'><outputUnknown original-name='{name(.)}'>${subnode}" +
        "<xsl:apply-templates select='*'/></outputUnknown></xsl:template>" +
        "<xsl:template match='typeA'>${outputA}</xsl:template>" +
        "<xsl:template match='/*/typeB'><outputB${outputBAttribute}>I have text!</outputB></xsl:template>"
    processXslt(input, testAdvancedStylesheet(body))
}

@Test
class XsltTests {
    @TestCase
    func templateTrivial() {
        let actual = testTemplateExample("", "<outputA/>", outputBAttribute: "")
        @Expect(actual,
            "<outputUnknown original-name=\"root\"><outputA/>" +
                "<outputB>I have text!</outputB></outputUnknown>")
    }

    @TestCase
    func templateMarcoExample1() {
        let actual = testTemplateExample("<subnode>Custom text</subnode>", "<outputA><yep/></outputA>")
        @Expect(actual,
            "<outputUnknown original-name=\"root\"><subnode>Custom text</subnode>" +
                "<outputA><yep/></outputA><outputB foo=\"bar\">I have text!</outputB></outputUnknown>")
    }

    @TestCase
    func templateMarcoExample2() {
        let actual = testTemplateExample("", "<outputA><yep/></outputA>")
        @Expect(actual,
            "<outputUnknown original-name=\"root\"><outputA><yep/></outputA>" +
                "<outputB foo=\"bar\">I have text!</outputB></outputUnknown>")
    }

    @TestCase
    func templateMarcoExample3() {
        let actual = testTemplateExample("", "<outputA/>")
        @Expect(actual,
            "<outputUnknown original-name=\"root\"><outputA/>" +
                "<outputB foo=\"bar\">I have text!</outputB></outputUnknown>")
    }

    @TestCase
    @Skip
    func disableOutputEscapingLiteralDoctypeSkip() {
        // 原始 DOCTYPE 不能直接放入 xsl:text。
    }

    @TestCase
    func disableOutputEscapingEntities() {
        let body = "<xsl:output method='html' indent='yes'/><xsl:template match='/'>" +
            "<xsl:text disable-output-escaping='yes'>&lt;!DOCTYPE html&gt;</xsl:text></xsl:template>"
        @Expect(processXslt("<anything/>", testAdvancedStylesheet(body)), "<!DOCTYPE html>")
    }

    @TestCase
    func cdataAsJavaScript() {
        let input = #"<XampleXml xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
            xmlns:xsd="http://www.w3.org/2001/XMLSchema">
            <ReportName>My first transformation in js</ReportName>
            <GenerationDate>01/06/2024</GenerationDate></XampleXml>"#
        let stylesheet = #"<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="1.0">
                <xsl:output method="html" version="4.0" encoding="utf-8" omit-xml-declaration="yes" />
                <xsl:template match="/">
                    <html>
                        <head>
                            <script type="text/javascript">
                                <xsl:text disable-output-escaping="yes">
                                    <![CDATA[
                                        if (1 < 2) {}
                                    ]]>
                                </xsl:text>
                            </script>
                        </head>
                        <body>
                            <h1>
                                <xsl:value-of select="ReportName"/>
                            </h1>
                            <p>
                                <xsl:value-of select="GenerationDate"/>
                            </p>
                        </body>
                    </html>
                </xsl:template>
                </xsl:stylesheet>"#
        @Expect(
            processXslt(input, stylesheet),
            "<html><head><script type=\"text/javascript\">\n                                    \n" +
                "                                        if (1 < 2) {}\n                                    \n" +
                "                                </script></head><body><h1>My first transformation in js</h1>" +
                "<p>01/06/2024</p></body></html>"
        )
    }

    @TestCase
    func appliesTemplates() {
        let input = "<all><item type='X'>A</item><item type='Y'>B</item><item type='X'>C</item></all>"
        let body = "<xsl:template match='/'><xsl:apply-templates select='//item'/></xsl:template>" +
            "<xsl:template match=\"item[@type='X']\"><xsl:value-of select='.'/></xsl:template>" +
            "<xsl:template match=\"item[@type='Y']\"><xsl:value-of select='.'/></xsl:template>"
        @Expect(processXslt(input, testAdvancedStylesheet(body)), "ABC")
    }

    @TestCase
    func handlesGlobalVariables() {
        let input = "<all><item pos='2'>A</item><item pos='3'>B</item><item pos='1'>C</item></all>"
        let body = "<xsl:variable name='x' select=\"'x'\"/><xsl:variable name='y' select=\"'y'\"/>" +
            "<xsl:variable name='z'><xsl:text>z</xsl:text></xsl:variable>" +
            "<xsl:template match='/'><xsl:value-of select='$x'/><xsl:value-of select='$z'/>" +
            "<xsl:for-each select='//item'><xsl:value-of select='$y'/></xsl:for-each></xsl:template>"
        @Expect(processXslt(input, testAdvancedStylesheet(body)), "xzyyy")
    }

    @TestCase
    func handlesTopLevelOutput() {
        let body = "<xsl:template match='/'><xsl:element name='x'><xsl:attribute name='y'>" +
            "<xsl:text>z</xsl:text></xsl:attribute><xsl:text>k</xsl:text></xsl:element></xsl:template>"
        @Expect(processXslt("<all/>", testAdvancedStylesheet(body)), "<x y=\"z\">k</x>")
    }

    @TestCase
    func handlesCopy() {
        let input = "<all><item pos='2'>A</item><item pos='3'>B</item><item pos='1'>C</item></all>"
        let body = "<xsl:template match='/'><xsl:for-each select='//item'><xsl:copy>" +
            "<xsl:for-each select='@*|node()'><xsl:copy/></xsl:for-each>" + "</xsl:copy></xsl:for-each></xsl:template>"
        @Expect(processXslt(input, testAdvancedStylesheet(body)),
            "<item pos=\"2\">A</item><item pos=\"3\">B</item><item pos=\"1\">C</item>")
    }

}

@Test
class ApplyTemplateTests {
    @TestCase
    @Skip
    func applyTemplateInsideTextIssue108Skip() {}

    @TestCase
    @Skip
    func templateWithTextOnBothSidesSkip() {}

    @TestCase
    @Skip
    func textOutputIssue110Skip() {}
}
