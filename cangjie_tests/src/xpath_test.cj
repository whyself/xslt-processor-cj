package xslt_processor_tests

import std.collection.*
import xslt_processor.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

private let TEST_XPATH_PARSE_EXPRESSIONS = #"
@*
@*|node()
/descendant-or-self::div
/div
//div
/descendant-or-self::node()/child::para
substring('12345', 0, 3)
//title | //link
$x//title
id('a')//title
//*[@about]
count(descendant::*)
count(descendant::*) + count(ancestor::*)
concat(substring-before(@image,'marker'),'icon',substring-after(@image,'marker'))
@*|text()
*|/
source|destination
$page != 'to' and $page != 'from'
substring-after(icon/@image, '/mapfiles/marker')
substring-before($str, $c)
$page = 'from'
segments/@time
child::para
child::*
child::text()
child::node()
attribute::name
attribute::*
descendant::para
ancestor::div
ancestor-or-self::div
descendant-or-self::para
self::para
child::chapter/descendant::para
child::*/child::para
/
/descendant::para
/descendant::olist/child::item
child::para[position()=1]
child::para[position()=last()]
child::para[position()=last()-1]
child::para[position()>1]
following-sibling::chapter[position()=1]
preceding-sibling::chapter[position()=1]
/descendant::figure[position()=42]
/child::doc/child::chapter[position()=5]/child::section[position()=2]
child::para[attribute::type='warning']
child::para[attribute::type='warning'][position()=5]
child::para[position()=5][attribute::type='warning']
child::chapter[child::title='Introduction']
child::chapter[child::title]
child::*[self::chapter or self::appendix]
child::*[self::chapter or self::appendix][position()=last()]
count(//*[id='u1']|//*[id='u2'])
count(//*[id='u1']|//*[class='u'])
count(//*[class='u']|//*[class='u'])
count(//*[class='u']|//*[id='u1'])
count(//*[@id='self']/ancestor-or-self::*)
count(//*[@id='self']/ancestor::*)
count(//*[@id='self']/attribute::*)
count(//*[@id='self']/child::*)
count(//*[@id='self']/descendant-or-self::*)
count(//*[@id='self']/descendant::*)
count(//*[@id='self']/following-sibling::*)
count(//*[@id='self']/following::*)
//*[@id='self']/parent::*/@id
count(//*[@id='self']/preceding-sibling::*)
count(//*[@id='self']/preceding::*)
//*[@id='self']/self::*/@id
/descendant-or-self::部分
//部分
substring('１２３４５', 0, 3)
//タイトル | //リンク
$謎//タイトル
//*[@デスティネイション]
concat(substring-before(@イメージ,'目印'),'アイコン',substring-after(@イメージ,'目印'))
ソース|デスティネイション
$ページ != 'まで' and $ページ != 'から'
substring-after(アイコン/@イメージ, '/地図ファイル/目印')
substring-before($文字列, $文字)
$ページ = 'から'
セグメント/@時刻
child::段落
attribute::名前
descendant::段落
ancestor::部分
ancestor-or-self::部分
descendant-or-self::段落
self::段落
child::章/descendant::段落
child::*/child::段落
/descendant::段落
/descendant::順序リスト/child::項目
child::段落[position()=1]
child::段落[position()=last()]
child::段落[position()=last()-1]
child::段落[position()>1]
following-sibling::章[position()=1]
preceding-sibling::章[position()=1]
/descendant::図表[position()=42]
/child::文書/child::章[position()=5]/child::節[position()=2]
child::段落[attribute::タイプ='警告']
child::段落[attribute::タイプ='警告'][position()=5]
child::段落[position()=5][attribute::タイプ='警告']
child::章[child::タイトル='はじめに']
child::章[child::タイトル]
child::*[self::章 or self::付録]
child::*[self::章 or self::付録][position()=last()]
id('nested1')/div[1]//input[2]
id('foo')//div[contains(@id, 'useful')]//input
(//table[@class='stylee'])//th[text()='theHeaderText']/../td
$address
$address=string(/page/user/defaultlocation)
$count-of-snippet-of-url = 0
$daddr
$form
$form = 'from'
$form = 'to'
$form='near'
$home
$i
$i > $page and $i < $page + $range
$i < $page and $i >= $page - $range
$i < @max
$i <= $page
$i + 1
$i = $page
$i = 1
$info = position() or (not($info) and position() = 1)
$is-first-order
$is-first-order and $snippets-exist
$more
$more > 0
$near-point
$page
$page != 'from'
$page != 'to'
$page != 'to' and $page != 'from'
$page > 1
$page = 'basics'
$page = 'details'
$page = 'from'
$page = 'to'
$page='from'
$page='to'
$r >= 0.5
$r >= 1
$r - 0
$r - 1
$r - 2
$r - 3
$r - 4
$saddr
$sources
$sources[position() < $details]
$src
$str
"'"
(//location[string(info/references/reference[1]/url)=string($current-url)]/info/references/reference[1])[1]
(not($count-of-snippet-of-url = 0) and (position() = 1) or not($current-url = //locations/location[position() = $last-pos]//reference[1]/url))
(not($info) and position() = 1) or $info = position()
.
../@arg0
../@filterpng
/page/@filterpng
4
@attribution
@id
@max > @num
@meters > 16093
@name
@start div @num + 1
@url
ad
address/line
adsmessage
attr
boolean(location[@id='near'][icon/@image])
bubble/node()
calltoaction/node()
category
contains($str, $c)
count(//location[string(info/references/reference[1]/url)=string($current-url)]//snippet)
count(//snippet)
count(attr)
count(location)
count(structured/source) > 1
description/node()
destination
destinationAddress
domain
false()
icon/@class != 'noicon'
icon/@image
info
info/address/line
info/distance
info/distance and $near-point
info/distance and info/phone and $near-point
info/distance or info/phone
info/panel/node()
info/phone
info/references/reference[1]
info/references/reference[1]/snippet
info/references/reference[1]/url
info/title
info/title/node()
line
location
location[@id!='near']
location[@id='near'][icon/@image]
location[position() > $numlocations div 2]
location[position() <= $numlocations div 2]
locations
locations/location
near
node()
not($count-of-snippets = 0)
not($form = 'from')
not($form = 'near')
not($form = 'to')
not(../@page)
not(structured/source)
notice
number(../@info)
number(../@items)
number(/page/@linewidth)
page/ads
page/directions
page/error
page/overlay
page/overlay/locations/location
page/refinements
page/request/canonicalnear
page/request/near
page/request/query
page/spelling/suggestion
page/user/defaultlocation
phone
position()
position() != 1
position() != last()
position() > 1
position() < $details
position()-1
query
references/@total
references/reference
references/reference/domain
references/reference/url
reviews/@positive div (reviews/@positive + reviews/@negative) * 5
reviews/@positive div (reviews/@positive + reviews/@negative) * (5)
reviews/@total
reviews/@total > 1
reviews/@total > 5
reviews/@total = 1
segments/@distance
segments/@time
segments/segment
shorttitle/node()
snippet
snippet/node()
source
sourceAddress
sourceAddress and destinationAddress
string(../@daddr)
string(../@form)
string(../@page)
string(../@saddr)
string(info/title)
string(page/request/canonicalnear) != ''
string(page/request/near) != ''
string-length($address) > $linewidth
structured/@total - $details
structured/source
structured/source[@name]
substring($address, 1, $linewidth - 3)
substring-after($str, $c)
substring-after(icon/@image, '/mapfiles/marker')
substring-before($str, $c)
tagline/node()
targetedlocation
title
title/node()
true()
url
visibleurl"#

private func testEvaluate(source: String, context: ExprContext): XPathValue {
    evaluateXPath(parseXPath(source), context)
}

private func testNodeSet(source: String, context: ExprContext): Array<XmlNode> {
    testEvaluate(source, context).nodeSetValue()
}

private func testSetVariable(context: ExprContext, name: String, value: XPathValue): Unit {
    context.setVariable(name, value)
}

private func testExpectNumber(source: String, expected: Float64, context: ExprContext): Unit {
    @Expect(testEvaluate(source, context).numberValue(), expected)
}

private func testExpectString(source: String, expected: String, context: ExprContext): Unit {
    @Expect(testEvaluate(source, context).stringValue(), expected)
}

private func testExpectBoolean(source: String, expected: Bool, context: ExprContext): Unit {
    @Expect(testEvaluate(source, context).booleanValue(), expected)
}

private func testEvalDom(
    xml: String,
    page: String,
    location: String,
    latitude: String,
    latitudeValue: String,
    longitude: String,
    longitudeValue: String
): Unit {
    let document = parseXml(xml)
    let context = ExprContext([document], root: Some(document))
    let pagePath = "/${page}"
    let latitudePath = "/${page}/${location}/@${latitude}"
    let longitudePath = "/${page}/${location}/@${longitude}"

    @Expect(testNodeSet(page, context).size, 1)
    @Expect(testNodeSet(pagePath, context).size, 1)
    @Expect(testNodeSet("/", context).size, 1)
    @Expect(testNodeSet("/", context)[0].nodeName, "#document")
    @Expect(testNodeSet(pagePath, context)[0].nodeName, page)
    let lat = testNodeSet(latitudePath, context)[0]
    @Expect(lat.nodeName, latitude)
    @Expect(lat.nodeValue, latitudeValue)
    let lon = testNodeSet(longitudePath, context)[0]
    @Expect(lon.nodeName, longitude)
    @Expect(lon.nodeValue, longitudeValue)
}

private func testExpressionReturnsNumber(expression: XPathExpression): Bool {
    match (expression) {
        case Number(_) | UnaryMinus(_) => true
        case Binary(op, _, _) => match (op) {
            case XPathBinaryOperator.Add | XPathBinaryOperator.Subtract | XPathBinaryOperator.Multiply
                | XPathBinaryOperator.Divide | XPathBinaryOperator.Modulo => true
            case _ => false
        }
        case FunctionCall(name, _) => name == "last" || name == "position" || name == "count" ||
            name == "string-length" || name == "number" || name == "sum" || name == "floor" ||
            name == "ceiling" || name == "round"
        case _ => false
    }
}

private func testPredicateHasPositionalSelector(expression: XPathExpression, recursive: Bool): Bool {
    if (!recursive && testExpressionReturnsNumber(expression)) {
        return true
    }
    match (expression) {
        case FunctionCall(name, _) => name == "last" || name == "position"
        case Binary(_, left, right) => testPredicateHasPositionalSelector(left, true) ||
            testPredicateHasPositionalSelector(right, true)
        case _ => false
    }
}

private func testStepHasPositionalPredicate(step: XPathStep): Bool {
    for (predicate in step.predicates) {
        if (testPredicateHasPositionalSelector(predicate, false)) {
            return true
        }
    }
    false
}

private func testHasPositionalPredicate(expression: XPathExpression): Bool {
    match (expression) {
        case LocationPath(_, steps) =>
            for (step in steps) {
                if (testStepHasPositionalPredicate(step)) {
                    return true
                }
            }
            false
        case Path(left, right) => testHasPositionalPredicate(left) || testHasPositionalPredicate(right)
        case Union(left, right) => testHasPositionalPredicate(left) || testHasPositionalPredicate(right)
        case Filter(_, predicates) =>
            for (predicate in predicates) {
                if (testPredicateHasPositionalSelector(predicate, false)) {
                    return true
                }
            }
            false
        case _ => false
    }
}

@Test
class XPathTests {
    @TestCase
    func canParseAllTestExpressions() {
        let failures = ArrayList<String>()
        let sources = TEST_XPATH_PARSE_EXPRESSIONS.trimAscii().split("\n")
        @Expect(sources.size, 287)
        for (source in sources) {
            try {
                parseXPath(source)
            } catch (error: Exception) {
                failures.add("${source}: ${error.message}")
            }
        }
        if (!failures.isEmpty()) {
            let message = StringBuilder()
            message.append("XPath parser rejected ${failures.size} test expressions:\n")
            for (failure in failures) {
                message.append(failure)
                message.append("\n")
            }
            @Fail(message.toString())
        }
    }

    @TestCase
    func evaluatesVariablesFunctionsAndUnions() {
        let document = parseXml(
            #"<body><div id="test1"></div><div id="testid">test1</div>
            <a id="jshref" href="javascript:doFoo('a', 'b')">javascript href with spaces</a>
            <span id="u1" class="u"></span><span id="u2" class="u"></span>
            <span id="u3" class="u"></span><span style="visibility: visible">do not squint!</span></body>"#)
        let context = ExprContext([document], root: Some(document))
        context.setCaseInsensitive(true)

        testExpectNumber("1+1", 2.0, context)
        testExpectNumber("floor( -3.1415 )", -4.0, context)
        testExpectNumber("-5 mod -2", -1.0, context)
        testExpectNumber("-5 mod 2", -1.0, context)
        testExpectNumber("5 mod -2", 1.0, context)
        testExpectNumber("5 mod 2", 1.0, context)
        testExpectNumber("ceiling( 3.1415 )", 4.0, context)
        testExpectNumber("floor( 3.1415 )", 3.0, context)
        testExpectNumber("ceiling( -3.1415 )", -3.0, context)

        testExpectString("substring('12345', -42, 1 div 0)", "12345", context)
        testExpectString("normalize-space( '  qwerty ' )", "qwerty", context)
        testExpectBoolean("contains('1234567890','9')", true, context)
        testExpectBoolean("contains('1234567890','1')", true, context)
        testExpectString("'Hello World!'", "Hello World!", context)
        testExpectString("substring('12345', 1.5, 2.6)", "234", context)
        testExpectString("substring('12345', 0, 3)", "12", context)
        testExpectBoolean("ends-with('foo', '')", true, context)
        testExpectBoolean("ends-with('', 'foo')", false, context)
        testExpectBoolean("ends-with('foo', 'foo')", true, context)
        testExpectBoolean("ends-with('bar', 'foo')", false, context)
        testExpectBoolean("ends-with('foobar', 'foo')", false, context)
        testExpectBoolean("ends-with('barfoo', 'foo')", true, context)
        testExpectBoolean(#"ends-with('foo\$+', '\$+')"#, true, context)
        testExpectBoolean("matches('ajaxslt', 'xsl')", true, context)
        testExpectBoolean("matches('ajaxslt', 'lt$')", true, context)
        testExpectBoolean("matches('ajaxslt', '[pqr]')", false, context)
        testExpectBoolean("matches('ajaxslt', '^AJAX')", false, context)
        testExpectBoolean("matches('ajaxslt', '^AJAX', 'i')", true, context)

        let invalidFlag = @AssertThrows[IllegalArgumentException](testEvaluate("matches('ajaxslt', 'a', 'z')", context))
        @Expect(invalidFlag.message, "Invalid regular expression syntax: z")
        let invalidPattern = @AssertThrows[IllegalArgumentException](testEvaluate("matches('ajaxslt', '?')", context))
        @Expect(invalidPattern.message, "Invalid matches argument: ?")

        testExpectString("substring('あいうえお', -42, 1 div 0)", "あいうえお", context)
        testExpectString("normalize-space( '  いろはにほへと ' )", "いろはにほへと", context)
        testExpectBoolean("contains('南無妙法連華経','経')", true, context)
        testExpectBoolean("contains('南無妙法連華経','南')", true, context)
        testExpectString("'こんにちは、世界！'", "こんにちは、世界！", context)
        testExpectString("substring('１２３４５', 1.5, 2.6)", "２３４", context)
        testExpectString("substring('１２３４５', 0, 3)", "１２", context)
        testExpectNumber(#"count(//a[@href="javascript:doFoo('a', 'b')"])"#, 1.0, context)

        testSetVariable(context, "foo", XPathValue.StringValue("bar"))
        testExpectString("$foo", "bar", context)
        testSetVariable(context, "foo", XPathValue.NumberValue(100.0))
        testExpectNumber("$foo", 100.0, context)
        testSetVariable(context, "foo", XPathValue.BooleanValue(true))
        testExpectBoolean("$foo", true, context)
        testSetVariable(context, "foo", XPathValue.NumberValue(100.0))
        testExpectNumber("$foo + 1", 101.0, context)
        testSetVariable(context, "ほげ", XPathValue.StringValue("ほえ"))
        testExpectString("$ほげ", "ほえ", context)
        testSetVariable(context, "ほげ", XPathValue.NumberValue(100.0))
        testExpectNumber("$ほげ", 100.0, context)
        testSetVariable(context, "ほげ", XPathValue.BooleanValue(true))
        testExpectBoolean("$ほげ", true, context)
        testSetVariable(context, "ほげ", XPathValue.NumberValue(100.0))
        testExpectNumber("$ほげ + 1", 101.0, context)

        testExpectNumber("count(id('test1'))", 1.0, context)
        testExpectNumber("count(id(//*[@id='testid']))", 1.0, context)
        testExpectNumber("count(//*[@id='u1'])", 1.0, context)
        testExpectNumber("count(//*[@class='u'])", 3.0, context)
        testExpectNumber("count(//*[@id='u1']|//*[@id='u2'])", 2.0, context)
        testExpectNumber("count(//*[@id='u1']|//*[@class='u'])", 3.0, context)
        testExpectNumber("count(//*[@class='u']|//*[@class='u'])", 3.0, context)
        testExpectNumber("count(//*[@class='u']|//*[@id='u1'])", 3.0, context)
        testExpectNumber("count(//*[contains(@style, 'visible')])", 1.0, context)
    }

    @TestCase
    func evaluatesAxes() {
        let document = parseXml(
            "<page><p/><list id='parent'><item/><item id='self'><d><d/></d></item>" +
                "<item/><item/><item/></list><f/></page>")
        let context = ExprContext([document], root: Some(document))
        testExpectNumber("count(//*[@id='self']/ancestor-or-self::*)", 3.0, context)
        testExpectNumber("count(//*[@id='self']/ancestor::*)", 2.0, context)
        testExpectNumber("count(//*[@id='self']/attribute::node())", 1.0, context)
        testExpectNumber("count(//*[@id='self']/child::*)", 1.0, context)
        testExpectNumber("count(//*[@id='self']/descendant-or-self::*)", 3.0, context)
        testExpectNumber("count(//*[@id='self']/descendant::*)", 2.0, context)
        testExpectNumber("count(//*[@id='self']/following-sibling::*)", 3.0, context)
        testExpectNumber("count(//*[@id='self']/@*/following-sibling::*)", 0.0, context)
        testExpectNumber("count(//*[@id='self']/following::*)", 4.0, context)
        testExpectString("//*[@id='self']/parent::*/@id", "parent", context)
        testExpectNumber("count(/parent::*)", 0.0, context)
        testExpectNumber("count(//*[@id='self']/preceding-sibling::*)", 1.0, context)
        testExpectNumber("count(//*[@id='self']/@*/preceding-sibling::*)", 0.0, context)
        testExpectNumber("count(//*[@id='self']/preceding::*)", 2.0, context)
        testExpectString("//*[@id='self']/self::*/@id", "self", context)
    }

    @TestCase
    func handlesAttributeAsterisk() {
        let document = parseXml("<x a='1' b='1'><y><z/></y></x>")
        let context = ExprContext([document], root: Some(document))
        testExpectNumber("count(/x/@*)", 2.0, context)
    }

    @TestCase
    func evaluatesDom() {
        testEvalDom(
            "<page><request><q>new york</q></request><location lat='100' lon='200'/></page>",
            "page",
            "location",
            "lat",
            "100",
            "lon",
            "200"
        )
    }

    @TestCase
    func evaluatesJapaneseDom() {
        testEvalDom(
            "<ページ><リクエスト><クエリ>東京</クエリ></リクエスト>" +
                "<位置 緯度='三十五' 経度='百四十'/></ページ>",
            "ページ",
            "位置",
            "緯度",
            "三十五",
            "経度",
            "百四十"
        )
    }

    @TestCase
    func handlesWhitespaceStringValue() {
        let document = parseXml(
            "<div><p> Here is some <strong>funky </strong> text" +
                "<ul> <li>that contains</li> <li> spaces and stuff</li> </ul></p></div>")
        @Expect(XPathValue.NodeSetValue([document]).stringValue(),
            " Here is some funky  text that contains  spaces and stuff ")
    }

    @TestCase
    func marksPositionalPredicates() {
        let positive = ["//a[1]", "//a[1][@foo]", "//a[last()]", "//a[position()=1]",
            "//a[@foo and position()=2]", "//a[(@foo or position()=2)]", "//a[@foo][2]",
            "//a[0+1]", "//a[(0+1)]", "//a[string-length('bar')]",
            "//a[b[@baz='1'] and position()=2]"]
        let negative = ["//a", "//a[@foo]", "//a[@foo='1']", "//a[b[1]]",
            "//a[b[position()=1][2]]"]
        for (source in positive) {
            @Expect(testHasPositionalPredicate(parseXPath(source)), true)
        }
        for (source in negative) {
            @Expect(testHasPositionalPredicate(parseXPath(source)), false)
        }
    }

    @TestCase
    func returnsOnFirstMatch() {
        let document = parseXml(
            ##"<body><a href="#">top</a><div>
            <a href="http://code.google.com/p/ajaxslt">ajaxslt</a><p>
            <a href="http://sourceforge.net/projects/goog-ajaxslt/">old site</a></p></div></body>"##)
        let context = ExprContext([document], root: Some(document))
        let cases = [("//a", 3), ("//a[contains(@href, 'ajaxslt')]", 2), ("//div/descendant::a", 2),
            ("(//div | //p)/a", 2), ("(//a)[2]", 1)]
        for ((source, expectedSize) in cases) {
            context.returnOnFirstMatch = false
            let normal = testNodeSet(source, context)
            @Expect(normal.size, expectedSize)
            context.returnOnFirstMatch = true
            let first = testNodeSet(source, context)
            @Expect(first.size, 1)
            @Expect(first[0].id, normal[0].id)
        }
    }
}
