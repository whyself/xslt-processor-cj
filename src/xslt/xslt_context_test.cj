package xslt_processor.xslt

import xslt_processor.xml.*
import xslt_processor.xpath.*

private func contextVariableString(context: XsltContext, name: String): ?String {
    match (context.getVariable(name)) {
        case Some(value) => Some(value.stringValue())
        case None => None
    }
}

private func contextHasTemplate(
    value: ?XsltTemplateRule,
    expected: XsltTemplateRule
): Bool {
    match (value) {
        case Some(template) => refEq(template, expected)
        case None => false
    }
}

private func contextHasNoTemplate(value: ?XsltTemplateRule): Bool {
    match (value) {
        case Some(_) => false
        case None => true
    }
}

private func contextRejectsEmptyLeave(context: XsltContext): Bool {
    try {
        context.leaveTemplate()
        false
    } catch (error: IllegalStateException) {
        error.message == "No XSLT template is active."
    } catch (_: Exception) {
        false
    }
}

private func contextRejectsRecursion(
    context: XsltContext,
    template: XsltTemplateRule
): Bool {
    try {
        context.enterTemplate(template)
        false
    } catch (error: IllegalStateException) {
        error.message == "XSLT template recursion limit exceeded."
    } catch (_: Exception) {
        false
    }
}

private func newXsltContext(
    input: XmlDocument,
    output: XmlDocument,
    depthLimit!: Int64 = 256
): XsltContext {
    let stylesheetDocument = XmlDocument()
    let stylesheet = Stylesheet(stylesheetDocument)
    XsltContext(
        stylesheet,
        ExprContext([input]),
        output,
        templateDepthLimit: depthLimit
    )
}

@Test
func xsltContextDelegatesVariablesAndParametersTest() {
    let context = newXsltContext(XmlDocument(), XmlDocument())

    context.setVariable("language", XPathValue.StringValue("zh"))
    let replaced = context.setParameterIfAbsent(
        "language",
        XPathValue.StringValue("en")
    )
    let inserted = context.setParameterIfAbsent(
        "currency",
        XPathValue.StringValue("CNY")
    )

    @Expect(replaced, false)
    @Expect(inserted, true)
    @Expect(contextVariableString(context, "language"), Some("zh"))
    @Expect(contextVariableString(context, "currency"), Some("CNY"))
}

@Test
func xsltContextClonesInputAndOutputStateTest() {
    let input = XmlDocument()
    let root = input.createElement("root")
    let first = input.createElement("first")
    let second = input.createElement("second")
    root.appendChild(first)
    root.appendChild(second)
    input.appendChild(root)

    let output = XmlDocument()
    let resultRoot = output.createElement("result")
    output.appendChild(resultRoot)

    let context = newXsltContext(input, output)
    context.setVariable("scope", XPathValue.StringValue("outer"))
    context.baseTemplateMatched = true
    context.outputDepth = 2

    let inputClone = context.cloneWithExpressionContext(
        root.childNodes.toArray(),
        position: 1
    )
    inputClone.setVariable("scope", XPathValue.StringValue("inner"))
    let outputClone = inputClone.cloneWithOutput(resultRoot)

    @Expect(inputClone.expressionContext.currentNode().getOrThrow().id, second.id)
    @Expect(contextVariableString(context, "scope"), Some("outer"))
    @Expect(contextVariableString(inputClone, "scope"), Some("inner"))
    @Expect(inputClone.baseTemplateMatched, true)
    @Expect(inputClone.outputDepth, 2)
    @Expect(refEq(context.outputNode, output), true)
    @Expect(refEq(outputClone.outputNode, resultRoot), true)
    @Expect(refEq(outputClone.outputDocument, output), true)
}

@Test
func xsltContextMaintainsTemplateStackTest() {
    let context = newXsltContext(XmlDocument(), XmlDocument())
    let sourceDocument = XmlDocument()
    let outer = XsltTemplateRule(sourceDocument.createElement("xsl:template"))
    let inner = XsltTemplateRule(sourceDocument.createElement("xsl:template"))

    context.enterTemplate(
        outer,
        mode: Some("summary"),
        inApplyTemplates: true
    )
    context.enterTemplate(inner)

    @Expect(context.templateDepth(), 2)
    @Expect(contextHasTemplate(context.currentTemplate, inner), true)
    @Expect(context.mode, None)
    @Expect(context.inApplyTemplates, false)
    @Expect(context.activeTemplates().size, 2)

    context.leaveTemplate()
    @Expect(context.templateDepth(), 1)
    @Expect(contextHasTemplate(context.currentTemplate, outer), true)
    @Expect(context.mode, Some("summary"))
    @Expect(context.inApplyTemplates, true)

    context.leaveTemplate()
    @Expect(context.templateDepth(), 0)
    @Expect(contextHasNoTemplate(context.currentTemplate), true)
    @Expect(context.mode, None)
    @Expect(context.inApplyTemplates, false)
    @Expect(contextRejectsEmptyLeave(context), true)
}

@Test
func xsltContextCopiesStackAndLimitsRecursionTest() {
    let input = XmlDocument()
    let output = XmlDocument()
    let context = newXsltContext(input, output, depthLimit: 1)
    let sourceDocument = XmlDocument()
    let outer = XsltTemplateRule(sourceDocument.createElement("xsl:template"))
    let recursive = XsltTemplateRule(sourceDocument.createElement("xsl:template"))

    context.enterTemplate(outer)
    let cloned = context.cloneScope()
    context.leaveTemplate()

    @Expect(context.templateDepth(), 0)
    @Expect(cloned.templateDepth(), 1)
    @Expect(contextHasTemplate(cloned.currentTemplate, outer), true)
    @Expect(contextRejectsRecursion(cloned, recursive), true)
    @Expect(cloned.templateDepth(), 1)
}
