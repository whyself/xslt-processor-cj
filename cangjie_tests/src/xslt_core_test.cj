package xslt_processor_tests

import xslt_processor.*
import xslt_processor.xpath.*

private let TEST_XSL_NAMESPACE = "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"

private func testStylesheet(body: String, version!: String = "1.0"): String {
    "<xsl:stylesheet version='${version}' ${TEST_XSL_NAMESPACE}>${body}</xsl:stylesheet>"
}

private func testFourTestsInput(): String {
    "<root><test name='test1'/><test name='test2'/><test name='test3'/><test name='test4'/></root>"
}

private func testFourTestsTemplates(rootMatch: String, dynamicRoot: Bool): String {
    let rootStart = if (dynamicRoot) {
        "<xsl:element name='{local-name()}'>"
    } else {
        "<div>"
    }
    let rootEnd = if (dynamicRoot) {
        "</xsl:element>"
    } else {
        "</div>"
    }
    "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
        "<xsl:template match='${rootMatch}'>${rootStart}<xsl:apply-templates select='test'/>${rootEnd}</xsl:template>"
}

@Test
class SimpleTests {
    @TestCase
    func simpleTransformation() {
        let body = "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
            "<xsl:template match='/'><div><xsl:apply-templates select='//test'/></div></xsl:template>"
        @Expect(processXslt(testFourTestsInput(), testStylesheet(body)),
            "<div><span>test1</span><span>test2</span><span>test3</span><span>test4</span></div>")
    }
}

@Test
class RootElementTests {
    @TestCase
    func selectsRootElement() {
        let body = "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
            "<xsl:template match='/root'><div><xsl:apply-templates select='test'/></div></xsl:template>"
        @Expect(processXslt(testFourTestsInput(), testStylesheet(body)),
            "<div><span>test1</span><span>test2</span><span>test3</span><span>test4</span></div>")
    }
}

@Test
class LocalNameTests {
    @TestCase
    func localNameWithoutNamespace() {
        let body = testFourTestsTemplates("root", true) +
            "<xsl:template match='/'><xsl:apply-templates select='root'/></xsl:template>"
        @Expect(processXslt(testFourTestsInput(), testStylesheet(body)),
            "<root><span>test1</span><span>test2</span><span>test3</span><span>test4</span></root>")
    }

    @TestCase
    func localNameWithNamespace() {
        let input = "<xhtml:root xmlns:xhtml='http://www.w3.org/1999/xhtml'>" +
            "<test name='test1'/><test name='test2'/><test name='test3'/><test name='test4'/></xhtml:root>"
        let stylesheet = "<xsl:stylesheet version='1.0' ${TEST_XSL_NAMESPACE} " +
            "xmlns:xhtml='http://www.w3.org/1999/xhtml'>" + testFourTestsTemplates("xhtml:root", true) +
            "<xsl:template match='/'><xsl:apply-templates select='xhtml:root'/></xsl:template></xsl:stylesheet>"
        @Expect(processXslt(input, stylesheet),
            "<root><span>test1</span><span>test2</span><span>test3</span><span>test4</span></root>")
    }
}

@Test
class TemplatePrecedenceTests {
    @TestCase
    func laterMatchingTemplateWinsApplyTemplates() {
        let body = "<xsl:template match='test'><span><xsl:value-of select='@name'/></span></xsl:template>" +
            "<xsl:template match=\"test[@name='test1']\"><span>another name</span></xsl:template>" +
            "<xsl:template match='/'><div><xsl:apply-templates select='//test'/></div></xsl:template>"
        @Expect(processXslt(testFourTestsInput(), testStylesheet(body)),
            "<div><span>another name</span><span>test2</span><span>test3</span><span>test4</span></div>")
    }
}

@Test
class ParametersTests {
    @TestCase
    func externalStringVariable() {
        let body = "<xsl:template match='test'><span><xsl:value-of select='$test'/></span></xsl:template>" +
            "<xsl:template match='root'><xsl:element name='{local-name()}'>" +
            "<xsl:apply-templates select='test'/></xsl:element></xsl:template>" +
            "<xsl:template match='/'><xsl:apply-templates select='root'/></xsl:template>"
        @Expect(
            processXslt("<root><test name='test1'/></root>", testStylesheet(body),
                parameters: [("test", XPathValue.StringValue("hugo"))]),
            "<root><span>hugo</span></root>"
        )
    }
}

@Test
class NamespacesTests {
    @TestCase
    func nonXslPrefixInStylesheet() {
        let stylesheet = "<abc:stylesheet version='1.0' " + "xmlns:abc='http://www.w3.org/1999/XSL/Transform'>" +
            "<abc:template match='test'><span><abc:value-of select='@name'/></span></abc:template>" +
            "<abc:template match='/'><div><abc:apply-templates select='//test'/></div></abc:template>" +
            "</abc:stylesheet>"
        @Expect(processXslt(testFourTestsInput(), stylesheet),
            "<div><span>test1</span><span>test2</span><span>test3</span><span>test4</span></div>")
    }

    @TestCase
    @Skip
    func namespaceUriSkip() {
        // 该用例没有可验证的有效断言。
    }

    @TestCase
    func namespacePerNode() {
        let input = "<ClinicalDocument xmlns='http://testnamespace'><test name='test1'/>" +
            "<test name='test2'/><test name='test3'/><test name='test5'/></ClinicalDocument>"
        let stylesheet = "<xsl:stylesheet version='1.0' ${TEST_XSL_NAMESPACE} " +
            "xmlns:n='http://testnamespace'><xsl:template match='/'>" +
            "<xsl:copy-of select='n:ClinicalDocument/n:test'/></xsl:template></xsl:stylesheet>"
        @Expect(processXslt(input, stylesheet),
            "<test xmlns=\"http://testnamespace\" name=\"test1\"/>" +
                "<test xmlns=\"http://testnamespace\" name=\"test2\"/>" +
                "<test xmlns=\"http://testnamespace\" name=\"test3\"/>" +
                "<test xmlns=\"http://testnamespace\" name=\"test5\"/>")
    }
}

@Test
class ChooseTests {
    @TestCase
    func choosesWhenAndOtherwise() {
        let input = "<products><product><product_id>ABC</product_id></product>" +
            "<product><product_id>ABB</product_id></product></products>"
        let stylesheet = testStylesheet(
            "<xsl:output method='xml' indent='yes'/><xsl:template match='/products'><products>" +
                "<xsl:for-each select='product'><product><xsl:choose>" +
                "<xsl:when test=\"product_id = 'ABB'\"><xsl:text>Yes</xsl:text></xsl:when>" +
                "<xsl:otherwise><xsl:text>No</xsl:text></xsl:otherwise>" +
                "</xsl:choose></product></xsl:for-each></products></xsl:template>",
            version: "2.0"
        )
        @Expect(processXslt(input, stylesheet), "<products><product>No</product><product>Yes</product></products>")
    }

    @TestCase
    func issue92NamedTemplateAndChoose() {
        let input = "<sign gloss='simple'><hamnosys_sign><sign2><minitialconfig2><handconfig2>" +
            "<handshape2><handshape1 handshapeclass='ham_flathand'/></handshape2>" +
            "</handconfig2></minitialconfig2></sign2></hamnosys_sign></sign>"
        let body = #"<xsl:output method="xml" omit-xml-declaration="yes" indent="yes" encoding="UTF-8"/>
            <xsl:template name="handShapeValue"><xsl:variable name="hs" select="@handshapeclass"/>
            <xsl:value-of select="substring-after(concat(substring-before($hs,'hand'),$hs[not(contains(.,'hand'))]),'ham_')"/>
            <xsl:if test="$hs='ham_flathand'"><xsl:value-of select="'flat'"/></xsl:if>
            <xsl:if test="$hs!='ham_flathand'"><xsl:value-of select="substring-after($hs,'ham_')"/></xsl:if>
            <xsl:choose><xsl:when test="$hs='ham_flathand'"><xsl:value-of select="'flat'"/></xsl:when>
            <xsl:otherwise><xsl:value-of select="substring-after($hs,'ham_')"/></xsl:otherwise></xsl:choose>
            <xsl:choose><xsl:when test="$hs='ham_flathand'"><xsl:value-of select="'flat'"/></xsl:when></xsl:choose>
            </xsl:template><xsl:template match="/"><xsl:element name="hamgestural_sign">
            <xsl:if test="@gloss"><xsl:attribute name="gloss"><xsl:value-of select="@gloss"/></xsl:attribute></xsl:if>
            <xsl:element name="sign_manual"><xsl:apply-templates select="sign/hamnosys_sign/sign2/minitialconfig2/handconfig2/handshape2/handshape1"/>
            </xsl:element></xsl:element></xsl:template>"#
        @Expect(processXslt(input, testStylesheet(body)),
            "<hamgestural_sign><sign_manual/></hamgestural_sign>")
    }

    @TestCase
    @Skip
    func issue107MalformedSourceSkip() {
        // 测试输入包含 Markdown 链接形式的非法 XML 标签。
    }
}

@Test
class CopyOfTests {
    @TestCase
    func copiesSelectedNodes() {
        let input = "<test><A><B><D><![CDATA[Hello]]></D></B><C><D><![CDATA[World]]></D></C></A></test>"
        let body = "<xsl:output method='html' version='4.0' encoding='utf-8' omit-xml-declaration='yes'/>" +
            "<xsl:template match='/test'><xsl:variable name='varA' select='A/B/D'/>" +
            "<xsl:variable name='varB' select='A/C/D'/><h1><xsl:copy-of select='$varA'/>-" +
            "<xsl:copy-of select='$varB'/></h1></xsl:template>"
        @Expect(processXslt(input, testStylesheet(body)), "<h1><D>Hello</D>-<D>World</D></h1>")
    }
}

@Test
class ForEachTests {
    private let input = "<all><item pos='2'>A</item><item pos='3'>B</item><item pos='1'>C</item></all>"

    private func sorted(select: String, order!: ?String = None): String {
        let orderAttribute = match (order) {
            case Some(value) => " order='${value}'"
            case None => ""
        }
        let body = "<xsl:template match='/'><xsl:for-each select='//item'>" +
            "<xsl:sort select='${select}'${orderAttribute}/><xsl:value-of select='.'/>" +
            "</xsl:for-each></xsl:template>"
        processXslt(input, testStylesheet(body))
    }

    @TestCase
    func sortsByAttribute() {
        @Expect(sorted("@pos"), "CAB")
    }

    @TestCase
    func sortsAscending() {
        @Expect(sorted(".", order: Some("ascending")), "ABC")
    }

    @TestCase
    func sortsDescending() {
        @Expect(sorted(".", order: Some("descending")), "CBA")
    }
}
