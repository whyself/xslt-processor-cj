package xslt_processor_tests

import xslt_processor.*
import xslt_processor.xml.*

private func testXmlText(
    source: String,
    html!: Bool = false,
    selfClosingTags!: Bool = true
): String {
    let options = XmlSerializerOptions()
    options.omitXmlDeclaration = true
    options.selfCloseEmptyElements = selfClosingTags
    let serializer = XmlSerializer(options: options)
    let document = parseXml(source)
    if (html) {
        serializer.html(document)
    } else {
        serializer.xml(document)
    }
}

private func testRequireNode(node: ?XmlNode): XmlNode {
    match (node) {
        case Some(value) => value
        case None => throw IllegalStateException("Expected XML node")
    }
}

private func testIsNoNode(node: ?XmlNode): Bool {
    match (node) {
        case Some(_) => false
        case None => true
    }
}

private func testCheckEquivalentDocuments(left: XmlDocument, right: XmlDocument): Unit {
    @Expect(
        XmlSerializer(options: XmlSerializerOptions()).text(left),
        XmlSerializer(options: XmlSerializerOptions()).text(right)
    )
    @Expect(left.nodeName, right.nodeName)

    let leftRoot = testRequireNode(left.documentElement())
    let rightRoot = testRequireNode(right.documentElement())
    @Expect(refEq(leftRoot, testRequireNode(left.firstChild())), true)
    @Expect(refEq(rightRoot, testRequireNode(right.firstChild())), true)
    @Expect(testIsNoNode(left.parentNode), true)
    @Expect(testIsNoNode(right.parentNode), true)
    @Expect(refEq(testRequireNode(leftRoot.parentNode), left), true)
    @Expect(refEq(testRequireNode(rightRoot.parentNode), right), true)
    @Expect(leftRoot.nodeName, rightRoot.nodeName)
    @Expect(left.childNodes.size, right.childNodes.size)
    @Expect(leftRoot.childNodes.size, rightRoot.childNodes.size)
}

@Test
class DomTests {
    @TestCase
    func canParseXml() {
        let xml = "<page>     <request>         <q id=\"q\">new york</q>     </request>" +
            "     <location lat=\"100\" lon=\"200\" /> </page>"
        let dom10 = parseXml("<?xml version=\"1.0\"?>" + xml)
        let dom11 = parseXml("<?xml version='1.1'?>" + xml)
        testCheckEquivalentDocuments(dom10, dom11)

        let location10 = dom10.getElementsByTagName("location")[0]
        let location11 = dom11.getElementsByTagName("location")[0]
        @Expect(location10.attributes.size, location11.attributes.size)
        @Expect(location10.attributes.size, 2)

        let byTag = dom10.getElementsByTagName("q")
        @Expect(byTag.size, 1)
        @Expect(byTag[0].nodeName, "q")
        let byId = testRequireNode(dom10.getElementById("q"))
        @Expect(byId.getAttribute("id"), Some("q"))
    }

    @TestCase
    func canParseWeirdXml() {
        let xml = "<_><_.:-><:>!\"#$%&'()*+,-./:;&lt;=&gt;?[\\]^_`{|}~</:>" + "</_.:-><:-_. _=\".-\" :=\"-.\"/></_>"
        let dom10 = parseXml("<?xml version=\"1.0\"?>" + xml)
        let dom11 = parseXml("<?xml version='1.1'?>" + xml)
        testCheckEquivalentDocuments(dom10, dom11)
        let element10 = dom10.getElementsByTagName(":-_.")[0]
        let element11 = dom11.getElementsByTagName(":-_.")[0]
        @Expect(element10.attributes.size, element11.attributes.size)
        @Expect(element10.attributes.size, 2)
    }

    @TestCase
    func canParseJapaneseXml() {
        let xml = "<ページ><リクエスト><クエリ>東京</クエリ></リクエスト>" +
            "<位置 緯度=\"三十五\" 経度='百四十'/></ページ>"
        let dom10 = parseXml("<?xml version=\"1.0\"?>" + xml)
        let dom11 = parseXml("<?xml version='1.1'?>" + xml)
        testCheckEquivalentDocuments(dom10, dom11)
        let location10 = dom10.getElementsByTagName("位置")[0]
        let location11 = dom11.getElementsByTagName("位置")[0]
        @Expect(location10.attributes.size, location11.attributes.size)
        @Expect(location10.attributes.size, 2)
    }

    @TestCase
    func canResolveEntities() {
        @Expect(decodeEntities("&quot;;&quot;"), "\";\"")
    }
}

@Test
class XmlEscapeTests {
    @TestCase
    func acceptsAlreadyEscapedAmpersand() {
        @Expect(testXmlText("<root>Fish&amp;pie</root>"), "<root>Fish&amp;pie</root>")
    }

    @TestCase
    func escapesNonEscapedAmpersand() {
        @Expect(testXmlText("<root>Fish&pie</root>"), "<root>Fish&amp;pie</root>")
    }

    @TestCase
    func acceptsGreaterThanBetweenElements() {
        @Expect(testXmlText("<root>Fish>pie</root>"), "<root>Fish&gt;pie</root>")
    }

    @TestCase
    func acceptsApostropheBetweenElements() {
        @Expect(testXmlText("<root>Fish'pie</root>"), "<root>Fish'pie</root>")
    }

    @TestCase
    func acceptsQuoteBetweenElements() {
        @Expect(testXmlText("<root>Fish\"pie</root>"), "<root>Fish\"pie</root>")
    }

    @TestCase
    func escapesGreaterThanInAttributes() {
        @Expect(
            testXmlText("<root dish=\"eat>hunger\">Fish</root>"),
            "<root dish=\"eat&gt;hunger\">Fish</root>"
        )
    }

    @TestCase
    func acceptsApostropheInAttributes() {
        @Expect(
            testXmlText("<root dish=\"eat'hunger\">Fish</root>"),
            "<root dish=\"eat'hunger\">Fish</root>"
        )
    }

    @TestCase
    func escapesQuoteInAttributes() {
        @Expect(
            testXmlText("<root dish='eat\"hunger'>Fish</root>"),
            "<root dish=\"eat&quot;hunger\">Fish</root>"
        )
    }
}

@Test
class XmlSerializerTests {
    @TestCase
    func selfClosingTagsDisabled() {
        @Expect(
            testXmlText("<root><typeA/><typeB/></root>", selfClosingTags: false),
            "<root><typeA></typeA><typeB></typeB></root>"
        )
    }

    @TestCase
    func htmlOutputIsProduced() {
        let html = #"<!DOCTYPE html><html lang="en"><head><title>About</title>
            <link href="css/bootstrap.min.css" rel="stylesheet"></head><body>
            <nav class="navbar"><div class="container"><a href="index.html">Simple Blog</a></div></nav>
            <div class="container"><h1>About</h1><hr><p>Lorem ipsum dolor sit amet.</p></div>
            <footer><p>Copyright &amp;copy; Your Website 2014</p></footer></body></html>"#
        @Expect(testXmlText(html, html: true).isEmpty(), false)
    }
}

@Test
class XmlXsltTests {
    @TestCase
    func xmlToHtmlIssue74() {
        let xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><problem/>"
        let stylesheet = #"<?xml version="1.0" encoding="utf-8"?>
            <xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
              <xsl:template match="/problem">
                <div><div><table><tr><th>A</th><th>B</th><th>C</th></tr>
                <tr><td>AA</td><td>BB</td><td>CC</td></tr></table></div></div>
                <div><div>should be below table rite??!</div></div>
              </xsl:template>
            </xsl:stylesheet>"#
        @Expect(
            processXslt(xml, stylesheet),
            "<div><div><table><tr><th>A</th><th>B</th><th>C</th></tr>" +
                "<tr><td>AA</td><td>BB</td><td>CC</td></tr></table></div></div>" +
                "<div><div>should be below table rite??!</div></div>"
        )
    }

    @TestCase
    func xmlToJsonWithoutNamespace() {
        let xml = "<root><test name='test1'>test</test><test name='test2'>123</test>" +
            "<test name='test3'>{hugo}</test><test name='test4'/></root>"
        let stylesheet = #"<xsl:stylesheet version="1.0">
            <xsl:template match="test"><span><xsl:value-of select="xml-to-json(.)"/></span></xsl:template>
            <xsl:template match="root"><xsl:element name="{local-name()}">
              <xsl:apply-templates select="test"/></xsl:element></xsl:template>
            <xsl:template match="/"><xsl:apply-templates select="root"/></xsl:template>
            </xsl:stylesheet>"#
        @Expect(
            processXslt(xml, stylesheet),
            "<root><span>\"test\"</span><span>\"123\"</span>" +
                "<span>\"{hugo}\"</span><span>\"\"</span></root>"
        )
    }
}
