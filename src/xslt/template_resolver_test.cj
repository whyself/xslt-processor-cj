package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func resolverHasTemplate(
    value: ?XsltTemplateRule,
    expected: XsltTemplateRule
): Bool {
    match (value) {
        case Some(template) => refEq(template, expected)
        case None => false
    }
}

private func resolverHasNoTemplate(value: ?XsltTemplateRule): Bool {
    match (value) {
        case Some(_) => false
        case None => true
    }
}

private func resolverRejectsEmptyName(stylesheet: Stylesheet): Bool {
    try {
        resolveNamedTemplate("", stylesheet)
        false
    } catch (error: IllegalArgumentException) {
        error.message == "xsl:call-template requires attribute name."
    } catch (_: Exception) {
        false
    }
}

private func resolverContext(
    input: XmlDocument,
    stylesheet: Stylesheet
): XsltContext {
    let output = XmlDocument()
    XsltContext(stylesheet, ExprContext([input]), output)
}

@Test
func templateResolverFindsNamedAndFirstMatchedTest() {
    let input = parseXml("<catalog><book id='b1'/></catalog>")
    let book = input.getElementsByTagName("book")[0]
    let stylesheetDocument = XmlDocument()
    let stylesheet = Stylesheet(stylesheetDocument)
    let source = stylesheetDocument.createElement("xsl:template")
    let namedFirst = XsltTemplateRule(source, name: Some("show"))
    let namedLater = XsltTemplateRule(source, name: Some("show"))
    let wildcard = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("*"))
    )
    let specific = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book"))
    )
    stylesheet.addTemplate(namedFirst)
    stylesheet.addTemplate(namedLater)
    stylesheet.addTemplate(wildcard)
    stylesheet.addTemplate(specific)

    let context = resolverContext(input, stylesheet)

    @Expect(resolverHasTemplate(resolveNamedTemplate("show", stylesheet), namedFirst), true)
    @Expect(resolverRejectsEmptyName(stylesheet), true)
    @Expect(resolverHasTemplate(resolveFirstMatchedTemplate(book, stylesheet, context), wildcard), true)
    @Expect(context.baseTemplateMatched, true)
    @Expect(resolverHasNoTemplate(resolveFirstMatchedTemplate(book, stylesheet, context)), true)
}

@Test
func templateResolverFiltersApplyTemplatesModeTest() {
    let input = parseXml("<catalog><book/></catalog>")
    let book = input.getElementsByTagName("book")[0]
    let stylesheetDocument = XmlDocument()
    let stylesheet = Stylesheet(stylesheetDocument)
    let source = stylesheetDocument.createElement("xsl:template")
    let plain = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book"))
    )
    let summary = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book")),
        mode: Some("summary")
    )
    let summaryWildcard = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("*")),
        mode: Some("summary")
    )
    let other = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book")),
        mode: Some("other")
    )
    stylesheet.addTemplate(plain)
    stylesheet.addTemplate(summary)
    stylesheet.addTemplate(summaryWildcard)
    stylesheet.addTemplate(other)

    let context = resolverContext(input, stylesheet)
    let filtered = resolveApplyTemplates(
        book,
        Some("summary"),
        stylesheet,
        context
    )
    let unfiltered = resolveApplyTemplates(
        book,
        None,
        stylesheet,
        context
    )

    @Expect(filtered.size, 1)
    @Expect(refEq(filtered[0], summaryWildcard), true)
    @Expect(unfiltered.size, 1)
    @Expect(refEq(unfiltered[0], other), true)
}

@Test
func templateResolverMatchesPathsPredicatesAndUnionTest() {
    let input = parseXml("<catalog><book id='b1'><title>T</title></book><chapter/></catalog>")
    let book = input.getElementsByTagName("book")[0]
    let title = input.getElementsByTagName("title")[0]
    let chapter = input.getElementsByTagName("chapter")[0]
    let stylesheetDocument = XmlDocument()
    let stylesheet = Stylesheet(stylesheetDocument)
    let source = stylesheetDocument.createElement("xsl:template")
    let relative = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book/title"))
    )
    let predicate = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("book[@id='b1']"))
    )
    let union = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("chapter | title"))
    )
    let absolute = XsltTemplateRule(
        source,
        matchPattern: Some(parseXPath("/catalog/book/title"))
    )
    stylesheet.addTemplate(relative)
    stylesheet.addTemplate(predicate)
    stylesheet.addTemplate(union)
    stylesheet.addTemplate(absolute)

    let context = resolverContext(input, stylesheet)
    let titleMatches = resolveApplyTemplates(
        title,
        None,
        stylesheet,
        context
    )
    let bookMatches = resolveApplyTemplates(
        book,
        None,
        stylesheet,
        context
    )
    let chapterMatches = resolveApplyTemplates(
        chapter,
        None,
        stylesheet,
        context
    )

    @Expect(titleMatches.size, 1)
    @Expect(refEq(titleMatches[0], absolute), true)
    @Expect(bookMatches.size, 1)
    @Expect(refEq(bookMatches[0], predicate), true)
    @Expect(chapterMatches.size, 1)
    @Expect(refEq(chapterMatches[0], union), true)
}

@Test
func templateResolverMatchesDocumentRootTest() {
    let input = parseXml("<catalog/>")
    let stylesheetDocument = XmlDocument()
    let stylesheet = Stylesheet(stylesheetDocument)
    let source = stylesheetDocument.createElement("xsl:template")
    let rootTemplate = XsltTemplateRule(
        source,
        matchPattern: Some(XPathExpression.LocationPath(true, []))
    )
    stylesheet.addTemplate(rootTemplate)

    let result = resolveApplyTemplates(
        input,
        None,
        stylesheet,
        resolverContext(input, stylesheet)
    )

    @Expect(result.size, 1)
    @Expect(refEq(result[0], rootTemplate), true)
}
