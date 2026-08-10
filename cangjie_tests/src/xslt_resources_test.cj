package xslt_processor_tests

import xslt_processor.*

private let TEST_HEAD_XSL = ##"<xsl:stylesheet version="2.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:fo="http://www.w3.org/1999/XSL/Format">
    <xsl:output method="html" indent="yes"/>
    <xsl:template match="/"><html><head>
        <link rel="stylesheet" type="text/css" href="style.css"/><title/>
        </head><body><div id="container"><div id="header"><div id="menu"><ul>
        <li><a href="#" class="active">Home</a></li><li><a href="#">about</a></li>
        </ul></div></div></div></body></html></xsl:template>
    </xsl:stylesheet>"##
private let TEST_HEAD_EXPECTED = "<html><head><link rel=\"stylesheet\" type=\"text/css\" " +
    "href=\"style.css\"><title/></head><body><div id=\"container\"><div id=\"header\">" +
    "<div id=\"menu\"><ul><li><a href=\"#\" class=\"active\">Home</a></li>" +
    "<li><a href=\"#\">about</a></li></ul></div></div></div></body></html>"

private func testReferencedStylesheet(kind: String, beforeReference!: String = ""): String {
    "<xsl:stylesheet version='2.0' xmlns:xsl='http://www.w3.org/1999/XSL/Transform' " +
        "xmlns:fo='http://www.w3.org/1999/XSL/Format'><xsl:output method='html' indent='yes'/>" + beforeReference +
        "<xsl:${kind} href='https://raw.githubusercontent.com/DesignLiquido/" +
        "xslt-processor/main/examples/head.xsl'/></xsl:stylesheet>"
}

private func testReadHead(href: String): String {
    @Expect(
        href,
        "https://raw.githubusercontent.com/DesignLiquido/xslt-processor/main/examples/head.xsl"
    )
    TEST_HEAD_XSL
}

@Test
class IncludeTests {
    @TestCase
    func includesStylesheet() {
        @Expect(
            processXsltWithResources("<html></html>", testReferencedStylesheet("include"), testReadHead),
            TEST_HEAD_EXPECTED
        )
    }
}

@Test
class ImportTests {
    @TestCase
    func importsStylesheet() {
        @Expect(
            processXsltWithResources("<html></html>", testReferencedStylesheet("import"), testReadHead),
            TEST_HEAD_EXPECTED
        )
    }

    @TestCase
    func importAfterTemplateIsRejected() {
        let stylesheet = testReferencedStylesheet(
            "import",
            beforeReference: "<xsl:template match='/'>Anything</xsl:template>"
        )
        @AssertThrows[IllegalArgumentException](
            processXsltWithResources("<html></html>", stylesheet, testReadHead)
        )
    }
}

@Test
class KeyTests {
    @TestCase
    func resolvesDeclaredKey() {
        let input = "<persons><person name='Tarzan' id='050676'/>" +
            "<person name='Donald' id='070754'/><person name='Dolly' id='231256'/></persons>"
        let stylesheet = "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:key name='preg' match='person' use='@id'/><xsl:template match='/'>" +
            "<html><body><xsl:for-each select=\"key('preg','050676')\">" +
            "<p>Name: <xsl:value-of select='@name'/></p></xsl:for-each></body></html>" +
            "</xsl:template></xsl:stylesheet>"
        @Expect(processXslt(input, stylesheet), "<html><body><p>Name: Tarzan</p></body></html>")
    }
}
