package xslt_processor_tests

import std.regex.*
import xslt_processor.*
import xslt_processor.xml.*

private func testRegexMatchesWhole(pattern: String, token: String): Bool {
    match (Regex(pattern).find(token)) {
        case Some(value) => value.matchString() == token
        case None => false
    }
}

private func testNameAccepted(pattern: String, token: String): Bool {
    if (pattern == XML_NC_NAME) {
        for (rune in token.toRuneArray()) {
            if (rune == r':') {
                return false
            }
        }
    }
    let version = if (pattern == XML11_NAME) { "1.1" } else { "1.0" }
    try {
        let document = parseXml("<?xml version='${version}'?><${token}/>")
        match (document.documentElement()) {
            case Some(element) => element.nodeName == token
            case None => false
        }
    } catch (_: Exception) {
        false
    }
}

private func testEntityReferenceAccepted(pattern: String, token: String): Bool {
    let runes = token.toRuneArray()
    if (runes.size < 3 || runes[0] != r'&' || runes[runes.size - 1] != r';') {
        return false
    }
    let name = xmlRuneSlice(runes, 1, runes.size - 1)
    let namePattern = if (pattern == XML11_ENTITY_REF) { XML11_NAME } else { XML10_NAME }
    testNameAccepted(namePattern, name)
}

private func testReferenceAccepted(version11: Bool, token: String): Bool {
    if (testRegexMatchesWhole(XML_CHAR_REF, token)) {
        return true
    }
    let entityPattern = if (version11) { XML11_ENTITY_REF } else { XML10_ENTITY_REF }
    testEntityReferenceAccepted(entityPattern, token)
}

private func testAttributeValueAccepted(pattern: String, token: String): Bool {
    let runes = token.toRuneArray()
    if (runes.size < 2 || (runes[0] != r'\'' && runes[0] != r'"') || runes[runes.size - 1] != runes[0]) {
        return false
    }
    let quoteRune = runes[0]
    let version11 = pattern == XML11_ATT_VALUE
    var i: Int64 = 1
    while (i < runes.size - 1) {
        if (runes[i] == quoteRune || runes[i] == r'<') {
            return false
        }
        if (runes[i] == r'&') {
            var end = i + 1
            while (end < runes.size - 1 && runes[end] != r';') {
                end++
            }
            if (end >= runes.size - 1) {
                return false
            }
            let reference = xmlRuneSlice(runes, i, end + 1)
            if (!testReferenceAccepted(version11, reference)) {
                return false
            }
            i = end + 1
        } else {
            i++
        }
    }
    true
}

private func testTokenAccepted(pattern: String, token: String): Bool {
    if (pattern == XML10_NAME || pattern == XML11_NAME || pattern == XML_NC_NAME) {
        testNameAccepted(pattern, token)
    } else if (pattern == XML10_ENTITY_REF || pattern == XML11_ENTITY_REF) {
        testEntityReferenceAccepted(pattern, token)
    } else if (pattern == XML10_ATT_VALUE || pattern == XML11_ATT_VALUE) {
        testAttributeValueAccepted(pattern, token)
    } else {
        testRegexMatchesWhole(pattern, token)
    }
}

private func testExpectTokenOk(pattern: String, source: String, expected: String): Unit {
    @Expect(testTokenAccepted(pattern, expected), true)
    if (source != expected) {
        @Expect(testTokenAccepted(pattern, source), false)
    }
}

private func testExpectTokenNg(pattern: String, source: String): Unit {
    @Expect(testTokenAccepted(pattern, source), false)
}

private func testXmlName(
    pattern: String,
    okFirstChars: Array<String>,
    ngFirstChars: Array<String>,
    okSecondChars: Array<String>,
    ngSecondChars: Array<String>
): Unit {
    let okSecondString = String.join(okSecondChars)
    for (i in 0..okFirstChars.size) {
        testExpectTokenOk(pattern, okFirstChars[i], okFirstChars[i])
        testExpectTokenOk(pattern, okFirstChars[i] + okSecondString, okFirstChars[i] + okSecondString)
        for (j in 0..okSecondChars.size) {
            let prefix = okFirstChars[i] + okSecondChars[j]
            testExpectTokenOk(pattern, prefix, prefix)
            testExpectTokenOk(pattern, prefix + okSecondString, prefix + okSecondString)
            let k = (i + j) % ngSecondChars.size
            testExpectTokenOk(pattern, prefix + ngSecondChars[k], prefix)
        }
        let j = i % ngSecondChars.size
        testExpectTokenOk(pattern, okFirstChars[i] + ngSecondChars[j], okFirstChars[i])
        testExpectTokenOk(pattern, okFirstChars[i] + okSecondString + ngSecondChars[j], okFirstChars[i] + okSecondString)
    }
    for (i in 0..ngFirstChars.size) {
        testExpectTokenNg(pattern, ngFirstChars[i])
        for (j in 0..ngSecondChars.size) {
            testExpectTokenNg(pattern, ngFirstChars[i] + ngSecondChars[j])
        }
    }
}

@Test
class XmlTokenTests {
    @TestCase
    func versionInfo10And11() {
        let okVersion10: Array<String> = [
            " version=\"1.0\"",
            " version  =   \"1.0\"",
            "\tversion\t\t=\t\t\t\"1.0\"",
            "\rversion\r\r=\r\r\r\"1.0\"",
            "\nversion\n\n=\n\n\n\"1.0\"",
            "\r\nversion\r\n\r\n=\r\n\r\n\r\n\"1.0\"",
            "\n\rversion\n\r\n\r=\n\r\n\r\n\r\"1.0\"",
            " \t\r\n \t\n\rversion \r\t\n \r\n\t= \n\t\r \n\r\t\"1.0\"",
            " version='1.0'",
            " version  =   '1.0'",
            "\tversion\t\t=\t\t\t'1.0'",
            "\rversion\r\r=\r\r\r'1.0'",
            "\nversion\n\n=\n\n\n'1.0'",
            "\r\nversion\r\n\r\n=\r\n\r\n\r\n'1.0'",
            "\n\rversion\n\r\n\r=\n\r\n\r\n\r'1.0'",
            "\t \r\n\t \n\rversion\t\r \n\t\r\n =\t\n \r\t\n\r '1.0'"
        ]
        let ngVersion10: Array<String> = [
            "version=\"1.0\"",
            " Version=\"1.0\"",
            " VERSION=\"1.0\"",
            " version\"1.0\"",
            " version \"1.0\"",
            " version\t\"1.0\"",
            " version+\"1.0\"",
            " version-\"1.0\"",
            " version=1.0",
            " version=\"1.1\"",
            " version=\"1\"",
            " version=\"10\"",
            " version=\"100\"",
            " version=\"1-0\"",
            " version=\"1_0\""
        ]
        let okVersion11: Array<String> = [
            " version=\"1.1\"",
            " version  =   \"1.1\"",
            "\tversion\t\t=\t\t\t\"1.1\"",
            "\rversion\r\r=\r\r\r\"1.1\"",
            "\nversion\n\n=\n\n\n\"1.1\"",
            "\r\nversion\r\n\r\n=\r\n\r\n\r\n\"1.1\"",
            "\n\rversion\n\r\n\r=\n\r\n\r\n\r\"1.1\"",
            "\r \t\n\r \n\tversion\r\t \n\r\t\n =\r\n \t\r\n\t \"1.1\"",
            " version='1.1'",
            " version  =   '1.1'",
            "\tversion\t\t=\t\t\t'1.1'",
            "\rversion\r\r=\r\r\r'1.1'",
            "\nversion\n\n=\n\n\n'1.1'",
            "\r\nversion\r\n\r\n=\r\n\r\n\r\n'1.1'",
            "\n\rversion\n\r\n\r=\n\r\n\r\n\r'1.1'",
            "\n \t\r\n \r\tversion\n\t \r\n\t\r =\n\r \t\n\r\t '1.1'"
        ]
        let ngVersion11: Array<String> = [
            "version=\"1.1\"",
            " Version=\"1.1\"",
            " VERSION=\"1.1\"",
            " version\"1.1\"",
            " version \"1.1\"",
            " version\t\"1.1\"",
            " version+\"1.1\"",
            " version-\"1.1\"",
            " version=1.1",
            " version=\"1.0\"",
            " version=\"1\"",
            " version=\"11\"",
            " version=\"111\"",
            " version=\"1-1\"",
            " version=\"1_1\""
        ]
        for (value in okVersion10) {
            testExpectTokenOk(XML10_VERSION_INFO, value, value)
        }
        for (value in ngVersion10) {
            testExpectTokenNg(XML10_VERSION_INFO, value)
        }
        for (value in okVersion11) {
            testExpectTokenOk(XML11_VERSION_INFO, value, value)
        }
        for (value in ngVersion11) {
            testExpectTokenNg(XML11_VERSION_INFO, value)
        }
    }

    @TestCase
    func characterReferences() {
        let okCharRef: Array<String> = [
            "&#0;",
            "&#9;",
            "&#32;",
            "&#34;",
            "&#38;",
            "&#39;",
            "&#60;",
            "&#62;",
            "&#65;",
            "&#100;",
            "&#9999;",
            "&#65536;",
            "&#0123456789;",
            "&#9876543210;",
            "&#314159265358979323846264338327950;",
            "&#x0;",
            "&#x9;",
            "&#xA;",
            "&#xF;",
            "&#xa;",
            "&#xf;",
            "&#x20;",
            "&#x22;",
            "&#x26;",
            "&#x27;",
            "&#x3c;",
            "&#x3e;",
            "&#x41;",
            "&#xAA;",
            "&#xBb;",
            "&#xcC;",
            "&#xdd;",
            "&#x100;",
            "&#x9999;",
            "&#xaaaa;",
            "&#xffff;",
            "&#xcafebabe;",
            "&#x0123456789ABCDEFabcdef;",
            "&#xfedcbaFEDCBA9876543210;"
        ]
        let ngCharRef: Array<String> = [
            "&0;",
            "#0;",
            "x0;",
            "&#;",
            "&#/;",
            "&#0",
            "&#9",
            "&#0:",
            "&#9:",
            "&# 0;",
            "&#0 ;",
            "&# 0 ;",
            "&#A;",
            "&#F;",
            "&#0A;",
            "&#9F;",
            "&#0F;",
            "&#9A;",
            "&#:;",
            "&#x;",
            "&#x/;",
            "&#x0",
            "&#x9",
            "&#xA",
            "&#xF",
            "&#xa",
            "&#xf",
            "&#x0:",
            "&#x9:",
            "&#xA:",
            "&#xF:",
            "&#xa:",
            "&#xf:",
            "&#x 0",
            "&#x0 ",
            "&#x 0 ",
            "&#x:;",
            "&#x@;",
            "&#xG;",
            "&#x`;",
            "&#xg;"
        ]
        for (value in okCharRef) {
            testExpectTokenOk(XML_CHAR_REF, value, value)
        }
        for (value in ngCharRef) {
            testExpectTokenNg(XML_CHAR_REF, value)
        }
    }

    @TestCase
    func entityReferences10And11() {
        let okEntityRef: Array<String> = [
            "&lt;",
            "&gt;",
            "&amp;",
            "&aps;",
            "&quot;",
            "&nbsp;",
            "&copy;",
            "&reg;",
            "&Agrave;",
            "&ETH;",
            "&lArr;",
            "&there4;",
            "&foo;",
            "&:foo;",
            "&_foo;",
            "&foo-bar.baz:quux_;",
            "&\u{30A8}\u{30F3}\u{30C6}\u{30A3}\u{30C6}\u{30A3}\u{540D};"
        ]
        let ngEntityRef: Array<String> = [
            "lt;",
            "&gt",
            "& amp;",
            "&aps ;",
            "& quot ;",
            "&-foo;",
            "&.foo;"
        ]
        let edgeEntityRef: Array<String> = [
            "&\u{131}\u{132};",
            "&\u{132}\u{133};",
            "&\u{133}\u{134};",
            "&\u{131}\u{132}\u{133}\u{134};",
            "&\u{3001}\u{3030}\u{4D00}\u{9FFF}\u{FFFD};"
        ]
        for (value in okEntityRef) {
            testExpectTokenOk(XML10_ENTITY_REF, value, value)
            testExpectTokenOk(XML11_ENTITY_REF, value, value)
        }
        for (value in ngEntityRef) {
            testExpectTokenNg(XML10_ENTITY_REF, value)
            testExpectTokenNg(XML11_ENTITY_REF, value)
        }
        for (value in edgeEntityRef) {
            testExpectTokenNg(XML10_ENTITY_REF, value)
            testExpectTokenOk(XML11_ENTITY_REF, value, value)
        }
    }

    @TestCase
    func xml10Names() {
        let okFirstChars: Array<String> = [
            ":",
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{FF}",
            "\u{100}",
            "\u{4E00}",
            "\u{9FA5}",
            "\u{AC00}",
            "\u{D7A3}"
        ]
        let ngFirstChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            ";",
            "@",
            "[",
            "^",
            "`",
            "{",
            "\u{B7}",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{300}",
            "\u{660}",
            "\u{F29}",
            "\u{309A}",
            "\u{30FE}",
            "\u{4DFF}",
            "\u{9FA6}",
            "\u{ABFF}",
            "\u{D7A4}"
        ]
        let okSecondChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            ":",
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{B7}",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{FF}",
            "\u{100}",
            "\u{300}",
            "\u{660}",
            "\u{F29}",
            "\u{309A}",
            "\u{30FE}",
            "\u{4E00}",
            "\u{9FA5}",
            "\u{AC00}",
            "\u{D7A3}"
        ]
        let ngSecondChars: Array<String> = [
            "@",
            "[",
            "`",
            "{",
            "\u{B6}",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{2FF}",
            "\u{309B}",
            "\u{30FF}",
            "\u{4DFF}",
            "\u{9FA6}",
            "\u{ABFF}",
            "\u{D7A4}"
        ]
        testXmlName(XML10_NAME, okFirstChars, ngFirstChars, okSecondChars, ngSecondChars)
    }

    @TestCase
    func xml10AttributeValues() {
        let okAttValues: Array<String> = [
            "\"\"",
            "\"foo\"",
            "\"&lt;foobar\"",
            "\"foo&lt;bar\"",
            "\"foobar&lt;\"",
            "\"&gt;foobar\"",
            "\"foo&gt;bar\"",
            "\"foobar&gt;\"",
            "\"&amp;foobar\"",
            "\"foo&amp;bar\"",
            "\"foobar&amp;\"",
            "\"&quot;foobar\"",
            "\"foo&quot;bar\"",
            "\"foobar&quot;\"",
            "\"'foobar\"",
            "\"foo'bar\"",
            "\"foobar'\"",
            "\"&lt;&amp;&quot;&apos;'\"",
            "\"&#102;&#111;&#111;\"",
            "\"&#x66;&#x6f;&#x6f;\"",
            "\"&lt;f&#111;&#x6f;>\"",
            "\"&:foo;\"",
            "\"&_foo;\"",
            "\"&foo-bar.baz:quux_;\"",
            "\"foo&\u{30A8}\u{30F3}\u{30C6}\u{30A3}\u{30C6}\u{30A3}\u{540D};bar\"",
            "''",
            "'foo'",
            "'&lt;foobar'",
            "'foo&lt;bar'",
            "'foobar&lt;'",
            "'&gt;foobar'",
            "'foo&gt;bar'",
            "'foobar&gt;'",
            "'&amp;foobar'",
            "'foo&amp;bar'",
            "'foobar&amp;'",
            "'&apos;foobar'",
            "'foo&apos;bar'",
            "'foobar&apos;'",
            "'\"foobar'",
            "'foo\"bar'",
            "'foobar\"'",
            "'&lt;&gt;&amp;&quot;&apos;\"'",
            "'&#102;&#111;&#111;'",
            "'&#x66;&#x6f;&#x6f;'",
            "'&lt;f&#111;&#x6f;>'",
            "'&:foo;'",
            "'&_foo;'",
            "'&foo-bar.baz:quux_;'",
            "'foo&\u{30A8}\u{30F3}\u{30C6}\u{30A3}\u{30C6}\u{30A3}\u{540D};bar'"
        ]
        let ngAttValues: Array<String> = [
            "",
            "foo",
            "foo\"",
            "\"foo",
            "\"foo'",
            "\"<foobar\"",
            "\"foo<bar\"",
            "\"foobar<\"",
            "\"&foobar\"",
            "\"foo&bar\"",
            "\"foobar&\"",
            "\"&-foo;\"",
            "\"&.foo;\"",
            "",
            "foo",
            "foo'",
            "'foo",
            "'foo\"",
            "'<foobar'",
            "'foo<bar'",
            "'foobar<'",
            "'&foobar'",
            "'foo&bar'",
            "'foobar&'",
            "'&-foo;'",
            "'&.foo;'"
        ]
        let ngAttValues2: Array<String> = [
            "\"\"foobar\"",
            "\"\"",
            "\"foo\"bar\"",
            "\"foo\"",
            "\"foobar\"\"",
            "\"foobar\"",
            "''foobar'",
            "''",
            "'foo'bar'",
            "'foo'",
            "'foobar''",
            "'foobar'"
        ]
        let edgeAttValues: Array<String> = [
            "\"&\u{131}\u{132};foo\"",
            "\"f&\u{132}\u{133};oo\"",
            "\"fo&\u{133}\u{134};o\"",
            "\"foo&\u{131}\u{132}\u{133}\u{134};bar\"",
            "\"baz&\u{3001}\u{3030}\u{4D00}\u{9FFF};quux\"",
            "'&\u{131}\u{132};foo'",
            "'f&\u{132}\u{133};oo'",
            "'fo&\u{133}\u{134};o'",
            "'foo&\u{131}\u{132}\u{133}\u{134};bar'",
            "'baz&\u{3001}\u{3030}\u{4D00}\u{9FFF};quux'"
        ]
        for (value in okAttValues) {
            testExpectTokenOk(XML10_ATT_VALUE, value, value)
        }
        for (value in ngAttValues) {
            testExpectTokenNg(XML10_ATT_VALUE, value)
        }
        var i: Int64 = 0
        while (i < ngAttValues2.size) {
            testExpectTokenOk(XML10_ATT_VALUE, ngAttValues2[i], ngAttValues2[i + 1])
            i += 2
        }
        for (value in edgeAttValues) {
            testExpectTokenNg(XML10_ATT_VALUE, value)
        }
    }

    @TestCase
    func xml11AttributeValues() {
        let okAttValues: Array<String> = [
            "\"\"",
            "\"foo\"",
            "\"&lt;foobar\"",
            "\"foo&lt;bar\"",
            "\"foobar&lt;\"",
            "\"&gt;foobar\"",
            "\"foo&gt;bar\"",
            "\"foobar&gt;\"",
            "\"&amp;foobar\"",
            "\"foo&amp;bar\"",
            "\"foobar&amp;\"",
            "\"&quot;foobar\"",
            "\"foo&quot;bar\"",
            "\"foobar&quot;\"",
            "\"'foobar\"",
            "\"foo'bar\"",
            "\"foobar'\"",
            "\"&lt;&amp;&quot;&apos;'\"",
            "\"&#102;&#111;&#111;\"",
            "\"&#x66;&#x6f;&#x6f;\"",
            "\"&lt;f&#111;&#x6f;>\"",
            "\"&:foo;\"",
            "\"&_foo;\"",
            "\"&foo-bar.baz:quux_;\"",
            "\"foo&\u{30A8}\u{30F3}\u{30C6}\u{30A3}\u{30C6}\u{30A3}\u{540D};bar\"",
            "''",
            "'foo'",
            "'&lt;foobar'",
            "'foo&lt;bar'",
            "'foobar&lt;'",
            "'&gt;foobar'",
            "'foo&gt;bar'",
            "'foobar&gt;'",
            "'&amp;foobar'",
            "'foo&amp;bar'",
            "'foobar&amp;'",
            "'&apos;foobar'",
            "'foo&apos;bar'",
            "'foobar&apos;'",
            "'\"foobar'",
            "'foo\"bar'",
            "'foobar\"'",
            "'&lt;&gt;&amp;&quot;&apos;\"'",
            "'&#102;&#111;&#111;'",
            "'&#x66;&#x6f;&#x6f;'",
            "'&lt;f&#111;&#x6f;>'",
            "'&:foo;'",
            "'&_foo;'",
            "'&foo-bar.baz:quux_;'",
            "'foo&\u{30A8}\u{30F3}\u{30C6}\u{30A3}\u{30C6}\u{30A3}\u{540D};bar'"
        ]
        let ngAttValues: Array<String> = [
            "",
            "foo",
            "foo\"",
            "\"foo",
            "\"foo'",
            "\"<foobar\"",
            "\"foo<bar\"",
            "\"foobar<\"",
            "\"&foobar\"",
            "\"foo&bar\"",
            "\"foobar&\"",
            "\"&-foo;\"",
            "\"&.foo;\"",
            "",
            "foo",
            "foo'",
            "'foo",
            "'foo\"",
            "'<foobar'",
            "'foo<bar'",
            "'foobar<'",
            "'&foobar'",
            "'foo&bar'",
            "'foobar&'",
            "'&-foo;'",
            "'&.foo;'"
        ]
        let ngAttValues2: Array<String> = [
            "\"\"foobar\"",
            "\"\"",
            "\"foo\"bar\"",
            "\"foo\"",
            "\"foobar\"\"",
            "\"foobar\"",
            "''foobar'",
            "''",
            "'foo'bar'",
            "'foo'",
            "'foobar''",
            "'foobar'"
        ]
        let edgeAttValues: Array<String> = [
            "\"&\u{131}\u{132};foo\"",
            "\"f&\u{132}\u{133};oo\"",
            "\"fo&\u{133}\u{134};o\"",
            "\"foo&\u{131}\u{132}\u{133}\u{134};bar\"",
            "\"baz&\u{3001}\u{3030}\u{4D00}\u{9FFF};quux\"",
            "'&\u{131}\u{132};foo'",
            "'f&\u{132}\u{133};oo'",
            "'fo&\u{133}\u{134};o'",
            "'foo&\u{131}\u{132}\u{133}\u{134};bar'",
            "'baz&\u{3001}\u{3030}\u{4D00}\u{9FFF};quux'"
        ]
        for (value in okAttValues) {
            testExpectTokenOk(XML11_ATT_VALUE, value, value)
        }
        for (value in ngAttValues) {
            testExpectTokenNg(XML11_ATT_VALUE, value)
        }
        var i: Int64 = 0
        while (i < ngAttValues2.size) {
            testExpectTokenOk(XML11_ATT_VALUE, ngAttValues2[i], ngAttValues2[i + 1])
            i += 2
        }
        for (value in edgeAttValues) {
            testExpectTokenOk(XML11_ATT_VALUE, value, value)
        }
    }

    @TestCase
    func xml11Names() {
        let okFirstChars: Array<String> = [
            ":",
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{2FF}",
            "\u{370}",
            "\u{37D}",
            "\u{37F}",
            "\u{1FFF}",
            "\u{200C}",
            "\u{200D}",
            "\u{2070}",
            "\u{218F}",
            "\u{2C00}",
            "\u{2FEF}",
            "\u{3001}",
            "\u{D7FF}",
            "\u{F900}",
            "\u{FDCF}",
            "\u{FDF0}",
            "\u{FFFD}"
        ]
        let ngFirstChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            ";",
            "@",
            "[",
            "^",
            "`",
            "{",
            "\u{B7}",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{300}",
            "\u{36F}",
            "\u{37E}",
            "\u{2000}",
            "\u{200B}",
            "\u{200E}",
            "\u{203F}",
            "\u{2040}",
            "\u{206F}",
            "\u{2190}",
            "\u{2BFF}",
            "\u{2FF0}",
            "\u{3000}",
            "\u{F8FF}",
            "\u{FDD0}",
            "\u{FDEF}",
            "\u{FFFF}"
        ]
        // String 只能表示 Unicode 标量，因此不构造孤立 UTF-16 代理项。
        let okSecondChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            ":",
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{B7}",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{2FF}",
            "\u{300}",
            "\u{36F}",
            "\u{370}",
            "\u{37D}",
            "\u{37F}",
            "\u{1FFF}",
            "\u{200C}",
            "\u{200D}",
            "\u{203F}",
            "\u{2040}",
            "\u{2070}",
            "\u{218F}",
            "\u{2C00}",
            "\u{2FEF}",
            "\u{3001}",
            "\u{D7FF}",
            "\u{F900}",
            "\u{FDCF}",
            "\u{FDF0}",
            "\u{FFFD}"
        ]
        let ngSecondChars: Array<String> = [
            ";",
            "@",
            "[",
            "^",
            "`",
            "{",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{37E}",
            "\u{2000}",
            "\u{200B}",
            "\u{200E}",
            "\u{206F}",
            "\u{2190}",
            "\u{2BFF}",
            "\u{2FF0}",
            "\u{3000}",
            "\u{F8FF}",
            "\u{FDD0}",
            "\u{FDEF}",
            "\u{FFFF}"
        ]
        // String 只能表示 Unicode 标量，因此不构造孤立 UTF-16 代理项。
        testXmlName(XML11_NAME, okFirstChars, ngFirstChars, okSecondChars, ngSecondChars)
    }

    @TestCase
    func namespaceNcNames() {
        let okFirstChars: Array<String> = [
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{FF}",
            "\u{100}",
            "\u{4E00}",
            "\u{9FA5}",
            "\u{AC00}",
            "\u{D7A3}"
        ]
        let ngFirstChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            ":",
            "@",
            "[",
            "`",
            "{",
            "\u{B7}",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{660}",
            "\u{300}",
            "\u{F29}",
            "\u{309A}",
            "\u{30FE}",
            "\u{4DFF}",
            "\u{9FA6}",
            "\u{ABFF}",
            "\u{D7A4}"
        ]
        let okSecondChars: Array<String> = [
            "-",
            ".",
            "0",
            "9",
            "A",
            "Z",
            "_",
            "a",
            "z",
            "\u{B7}",
            "\u{C0}",
            "\u{D6}",
            "\u{D8}",
            "\u{F6}",
            "\u{F8}",
            "\u{FF}",
            "\u{100}",
            "\u{300}",
            "\u{309A}",
            "\u{30FE}",
            "\u{660}",
            "\u{F29}",
            "\u{4E00}",
            "\u{9FA5}",
            "\u{AC00}",
            "\u{D7A3}"
        ]
        let ngSecondChars: Array<String> = [
            ":",
            "@",
            "[",
            "`",
            "{",
            "\u{B6}",
            "\u{BF}",
            "\u{D7}",
            "\u{F7}",
            "\u{2FF}",
            "\u{309B}",
            "\u{30FF}",
            "\u{4DFF}",
            "\u{9FA6}",
            "\u{ABFF}",
            "\u{D7A4}"
        ]
        testXmlName(XML_NC_NAME, okFirstChars, ngFirstChars, okSecondChars, ngSecondChars)
    }
}
