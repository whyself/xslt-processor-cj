package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func hasXPath(value: ?XPathExpression): Bool {
    match (value) {
        case Some(_) => true
        case None => false
    }
}

private func isHtmlOutput(method: StylesheetOutputMethod): Bool {
    match (method) {
        case StylesheetOutputMethod.Html => true
        case _ => false
    }
}

private func isInclude(kind: StylesheetReferenceKind): Bool {
    match (kind) {
        case StylesheetReferenceKind.Include => true
        case _ => false
    }
}

private func isImport(kind: StylesheetReferenceKind): Bool {
    match (kind) {
        case StylesheetReferenceKind.Import => true
        case _ => false
    }
}

private func analyzerRejects(xml: String, expected: String): Bool {
    try {
        analyzeStylesheetDocument(parseXml(xml))
        false
    } catch (error: IllegalArgumentException) {
        error.message == expected
    } catch (_: Exception) {
        false
    }
}

@Test
func stylesheetAnalyzerCollectsDeclarationsTest() {
    let document = parseXml(
        "<xsl:stylesheet version='2.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform' " +
            "xmlns:ex='urn:example'>" + "<xsl:param name='language' select=\"'zh'\"/>" +
            "<xsl:variable name='limit' select='10'/>" + "<xsl:template match='book' mode='summary'>" +
            "<xsl:param name='prefix' select=\"'No.'\"/>" + "<ex:metadata/>" + "</xsl:template>" +
            "<xsl:template name='show-book'/>" + "<xsl:key name='by-id' match='book' use='@id'/>" +
            "<xsl:include href='common.xsl'/>" + "<xsl:import href='base.xsl'/>" + "<ex:extension/>" +
            "</xsl:stylesheet>")
    let root = document.documentElement().getOrThrow()
    let originalChildren = root.childNodes.size
    let originalAttributes = root.attributes.size

    let stylesheet = analyzeStylesheetDocument(document)

    @Expect(stylesheet.version, "2.0")
    @Expect(stylesheet.namespaceUri("xsl"), Some("http://www.w3.org/1999/XSL/Transform"))
    @Expect(stylesheet.namespaceUri("ex"), Some("urn:example"))
    @Expect(stylesheet.templates.size, 2)
    @Expect(stylesheet.templates[0].declarationOrder, 0)
    @Expect(stylesheet.templates[1].declarationOrder, 1)
    @Expect(stylesheet.templates[0].mode, Some("summary"))
    @Expect(hasXPath(stylesheet.templates[0].matchPattern), true)
    @Expect(stylesheet.templates[0].parameters.size, 1)
    @Expect(stylesheet.templates[0].parameters[0].name, "prefix")
    @Expect(hasXPath(stylesheet.templates[0].parameters[0].select), true)
    @Expect(stylesheet.templates[1].name, Some("show-book"))
    @Expect(stylesheet.globalBindings.size, 2)
    @Expect(stylesheet.globalBindings[0].isParameter, true)
    @Expect(stylesheet.globalBindings[1].isParameter, false)
    @Expect(hasXPath(stylesheet.globalBindings[0].select), true)
    @Expect(stylesheet.keys.size, 1)
    @Expect(stylesheet.keys[0].name, "by-id")
    @Expect(stylesheet.references.size, 2)
    @Expect(isInclude(stylesheet.references[0].kind), true)
    @Expect(isImport(stylesheet.references[1].kind), true)
    @Expect(root.childNodes.size, originalChildren)
    @Expect(root.attributes.size, originalAttributes)
    @Expect(refEq(stylesheet.sourceDocument, document), true)
}

@Test
func stylesheetAnalyzerReadsOutputAndDecimalFormatTest() {
    let document = parseXml(
        "<xsl:stylesheet version='1.0' " + "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'>" +
            "<xsl:output method='html' version='5' encoding='UTF-16' " +
            "omit-xml-declaration='yes' standalone='no' indent='yes' " +
            "doctype-public='public-id' doctype-system='system-id' " +
            "cdata-section-elements='  script&#x9;style&#xA;ex:raw  ' " + "media-type='text/html'/>" +
            "<xsl:decimal-format name='money' decimal-separator=',' " +
            "grouping-separator='.' infinity='INF' minus-sign='~' NaN='nan' " +
            "percent='pct' per-mille='permille' zero-digit='z' digit='d' " + "pattern-separator='p'/>" +
            "</xsl:stylesheet>")

    let stylesheet = analyzeStylesheetDocument(document)

    @Expect(isHtmlOutput(stylesheet.output.method), true)
    @Expect(stylesheet.output.version, "5")
    @Expect(stylesheet.output.encoding, "UTF-16")
    @Expect(stylesheet.output.omitXmlDeclaration, true)
    @Expect(stylesheet.output.standalone, Some(false))
    @Expect(stylesheet.output.indent, true)
    @Expect(stylesheet.output.doctypePublic, Some("public-id"))
    @Expect(stylesheet.output.doctypeSystem, Some("system-id"))
    @Expect(stylesheet.output.mediaType, Some("text/html"))
    @Expect(stylesheet.output.cdataSectionElements.size, 3)
    @Expect(stylesheet.output.cdataSectionElements[0], "script")
    @Expect(stylesheet.output.cdataSectionElements[1], "style")
    @Expect(stylesheet.output.cdataSectionElements[2], "ex:raw")
    @Expect(stylesheet.decimalFormats.size, 1)
    @Expect(stylesheet.decimalFormats[0].name, Some("money"))
    @Expect(stylesheet.decimalFormats[0].decimalSeparator, ",")
    @Expect(stylesheet.decimalFormats[0].groupingSeparator, ".")
    @Expect(stylesheet.decimalFormats[0].infinity, "INF")
    @Expect(stylesheet.decimalFormats[0].minusSign, "~")
    @Expect(stylesheet.decimalFormats[0].nan, "nan")
    @Expect(stylesheet.decimalFormats[0].percent, "pct")
    @Expect(stylesheet.decimalFormats[0].perMille, "permille")
    @Expect(stylesheet.decimalFormats[0].zeroDigit, "z")
    @Expect(stylesheet.decimalFormats[0].digit, "d")
    @Expect(stylesheet.decimalFormats[0].patternSeparator, "p")
}

@Test
func stylesheetAnalyzerRejectsInvalidDeclarationsTest() {
    let namespace = "xmlns:xsl='http://www.w3.org/1999/XSL/Transform'"

    @Expect(
        analyzerRejects("", "Stylesheet document has no root element."),
        true
    )
    @Expect(
        analyzerRejects("<root/>", "The document root is not an XSLT stylesheet."),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet ${namespace}/>",
            "XSLT version not defined or invalid: (none)."
        ),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet version='4.0' ${namespace}/>",
            "XSLT version not defined or invalid: 4.0."
        ),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet version='1.0' ${namespace}>" +
            "<xsl:template/></xsl:stylesheet>",
            "xsl:template requires match or name."
        ),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet version='1.0' ${namespace}>" +
            "<xsl:key name='k' match='*'/></xsl:stylesheet>",
            "xsl:key requires attribute use."
        ),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet version='1.0' ${namespace}>" +
            "<xsl:output indent='maybe'/></xsl:stylesheet>",
            "xsl:output attribute indent must be yes or no."
        ),
        true
    )
    @Expect(
        analyzerRejects(
            "<xsl:stylesheet version='1.0' ${namespace}>" +
            "<xsl:unknown/></xsl:stylesheet>",
            "Unsupported top-level XSLT declaration: unknown."
        ),
        true
    )
}
