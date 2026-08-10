package xslt_processor.xpath

import xslt_processor.xml.*

@Test
func xpathValueConversionTest() {
    @Expect(XPathValue.StringValue("").booleanValue(), false)
    @Expect(XPathValue.StringValue("12.5").numberValue(), 12.5)
    @Expect(XPathValue.BooleanValue(true).numberValue(), 1.0)
    @Expect(XPathValue.NumberValue(Float64.NaN).booleanValue(), false)

    let document = XmlDocument()
    let root = document.createElement("root")
    root.appendChild(document.createTextNode("仓"))
    let child = document.createElement("child")
    child.appendChild(document.createCDATASection("颉"))
    root.appendChild(child)

    let value = XPathValue.NodeSetValue([root])
    @Expect(value.stringValue(), "仓颉")
    @Expect(value.booleanValue(), true)
    @Expect(value.nodeSetValue().size, 1)
}

@Test
func xpathExpressionModelTest() {
    let predicate = XPathExpression.Binary(
        XPathBinaryOperator.Equal,
        XPathExpression.Variable("id"),
        XPathExpression.Literal("1")
    )
    let step = XPathStep(
        XPathAxis.Child,
        XPathNodeTest.Name("book")
    )
    step.addPredicate(predicate)
    let expression = XPathExpression.LocationPath(false, [step])

    @Expect(step.predicates.size, 1)
    let isRelativeBookPath = match (expression) {
        case LocationPath(false, steps) =>
            if (steps.size != 1) {
                false
            } else {
                match (steps[0].nodeTest) {
                    case Name(name) => name == "book"
                    case _ => false
                }
            }
        case _ => false
    }
    @Expect(isRelativeBookPath, true)
}

@Test
func xpathParserRootPathTest() {
    let expression = parseXPath(" / ")
    let isEmptyAbsolutePath = match (expression) {
        case XPathExpression.LocationPath(absolute, steps) => absolute && steps.isEmpty()
        case _ => false
    }

    @Expect(isEmptyAbsolutePath, true)
}

@Test
func xpathParserStandaloneVariableTest() {
    let expression = parseXPath(" $label ")
    let isLabel = match (expression) {
        case XPathExpression.Variable("label") => true
        case _ => false
    }

    @Expect(isLabel, true)
}

/** 用生产 Parser、Evaluator、XPathValue 和 XML DOM 验证无参函数及 id(node-set)。 */
@Test
func xpathCurrentNodeStringAndIdNodeSetCompatibilityTest() {
    let document = parseXml(
        "<root><value> 12.5 </value><target id='test1'/>" +
            "<source id='testid'> test1\t</source></root>"
    )
    let valueNode = document.getElementsByTagName("value")[0]
    let valueContext = ExprContext([valueNode], root: Some(document))

    @Expect(evaluateXPath(parseXPath("string()"), valueContext).stringValue(), " 12.5 ")
    @Expect(evaluateXPath(parseXPath("number()"), valueContext).numberValue(), 12.5)
    @Expect(evaluateXPath(parseXPath("string-length()"), valueContext).numberValue(), 6.0)
    @Expect(evaluateXPath(parseXPath("normalize-space()"), valueContext).stringValue(), "12.5")

    let rootContext = ExprContext([document], root: Some(document))
    @Expect(
        evaluateXPath(
            parseXPath("count(id(//*[@id='testid']))"),
            rootContext
        ).numberValue(),
        1.0
    )
}
