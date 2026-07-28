package xslt_processor

private func testEvaluateWithValueOf(
    select: String,
    input!: String = "<root/>",
    version!: String = "1.0"
): String {
    let stylesheet = "<xsl:stylesheet xmlns:xsl='http://www.w3.org/1999/XSL/Transform' " +
        "version='${version}'><xsl:template match='/'><xsl:value-of select=\"${select}\"/>" +
        "</xsl:template></xsl:stylesheet>"
    processXslt(input, stylesheet)
}

@Test
class XPathFunctionsTests {
    @TestCase
    func currentFunction() {
        @Expect(testEvaluateWithValueOf("current()", input: "<root>test</root>"), "test")
    }

    @TestCase
    func formatNumberTrivial() {
        @Expect(testEvaluateWithValueOf("format-number(500100, '#')"), "500100")
    }

    @TestCase
    func formatNumberIntegerPartOnly() {
        @Expect(testEvaluateWithValueOf("format-number(500100.20, '#')"), "500100")
    }

    @TestCase
    func formatNumberDecimal() {
        @Expect(testEvaluateWithValueOf("format-number(500100.20, '#.#')"), "500100.2")
    }

    @TestCase
    func formatNumberThousandsSeparator() {
        @Expect(testEvaluateWithValueOf("format-number(500100.20, '###,###.#')"), "500,100.2")
    }

    @TestCase
    func formatNumberZeroFill() {
        @Expect(testEvaluateWithValueOf("format-number(500100.20, '#.000')"), "500100.200")
    }

    @TestCase
    func formatNumberNaN() {
        @Expect(testEvaluateWithValueOf("format-number('test', '#')"), "NaN")
    }

    @TestCase
    func namedDecimalFormatIsExplicitlyRejected() {
        let error = @AssertThrows[IllegalArgumentException](
            testEvaluateWithValueOf("format-number(1234.5, '#,##0.00', 'euro')")
        )
        @Expect(error.message, "Unknown XPath decimal format: euro.")
    }

    @TestCase
    func decimalFormatCustomNaN() {
        let stylesheet = #"<xsl:stylesheet version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
            <xsl:decimal-format NaN="不是数字"/>
            <xsl:template match="/">
                <xsl:value-of select="format-number('x', '#')"/>
            </xsl:template>
        </xsl:stylesheet>"#
        @Expect(processXslt("<root/>", stylesheet), "不是数字")
    }

    @TestCase
    func decimalFormatCustomSeparators() {
        let stylesheet = #"<xsl:stylesheet version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
            <xsl:decimal-format decimal-separator="," grouping-separator="."/>
            <xsl:template match="/">
                <xsl:value-of select="format-number(1234.5, '#,##0.00')"/>
            </xsl:template>
        </xsl:stylesheet>"#
        @Expect(processXslt("<root/>", stylesheet), "1.234,50")
    }

    @TestCase
    func decimalFormatMergesUnnamedDeclarationsInOrder() {
        let stylesheet = #"<xsl:stylesheet version="1.0"
            xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
            <xsl:decimal-format decimal-separator=","/>
            <xsl:decimal-format grouping-separator="."/>
            <xsl:template match="/">
                <xsl:value-of select="format-number(1234.5, '#,##0.00')"/>
            </xsl:template>
        </xsl:stylesheet>"#
        @Expect(processXslt("<root/>", stylesheet), "1.234,50")
    }

    @TestCase
    @Skip
    func generateIdTrivialSkip() {
        let stylesheet = #"<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="1.0">
            <xsl:template match="/"><xsl:attribute name="uid">
            <xsl:value-of select="generate-id(.)"/></xsl:attribute></xsl:template></xsl:stylesheet>"#
        @Expect(processXslt("<root/>", stylesheet).isEmpty(), false)
    }

    @TestCase
    @Skip
    func generateIdCompleteSkip() {
        let stylesheet = #"<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="1.0">
            <xsl:output method="xml" omit-xml-declaration="yes"/>
            <xsl:template match="chapter | sect1 | sect2"><xsl:copy><xsl:attribute name="uid">
            <xsl:value-of select="generate-id(.)"/></xsl:attribute>
            <xsl:apply-templates select="@*|node()"/></xsl:copy></xsl:template>
            <xsl:template match="@*|node()"><xsl:copy><xsl:apply-templates select="@*|node()"/>
            </xsl:copy></xsl:template></xsl:stylesheet>"#
        let input = #"<chapter><para>Then with expanded wings he steers his flight</para>
            <sect1><para>That felt unusual weight</para><sect2><para>With solid fire</para></sect2>
            </sect1></chapter>"#
        @Expect(processXslt(input, stylesheet).isEmpty(), true)
    }

    @TestCase
    func translateMissingNodeIsEmpty() {
        let stylesheet = #"<xsl:template match="/">
            <xsl:variable name="smallcase" select="'abcdefghijklmnopqrstuvwxyz'"/>
            <xsl:variable name="uppercase" select="'ABCDEFGHIJKLMNOPQRSTUVWXYZ'"/>
            <xsl:value-of select="translate(DELETED, $smallcase, $uppercase)"/>
            </xsl:template>"#
        @Expect(processXslt("<root><typeA/><typeB/></root>", stylesheet).isEmpty(), true)
    }

    @TestCase
    func upperCase20() {
        @Expect(testEvaluateWithValueOf("upper-case('Lily')", version: "2.0"), "LILY")
    }

    @TestCase
    func lowerCase20() {
        @Expect(testEvaluateWithValueOf("lower-case('Lily')", version: "2.0"), "lily")
    }

    @TestCase
    func replaceSimpleText20() {
        @Expect(testEvaluateWithValueOf("replace('Lily','Li','*')", version: "2.0"), "*ly")
    }

    @TestCase
    func replaceRegexText20() {
        @Expect(
            testEvaluateWithValueOf(
                #"replace('This is some 123 text 456 with 789 numbers.', '[^\d]+', '')"#,
                version: "2.0"
            ),
            "123456789"
        )
    }
}
