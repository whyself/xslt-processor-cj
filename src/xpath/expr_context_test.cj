package xslt_processor.xpath

import xslt_processor.xml.*

@Test
func exprContextNodeStateTest() {
    let document = XmlDocument()
    let first = document.createElement("first")
    let second = document.createElement("second")
    document.appendChild(first)
    document.appendChild(second)

    let context = ExprContext([first, second], position: 1)

    @Expect(context.size(), 2)
    @Expect(context.xpathPosition(), 2)
    @Expect(
        match (context.currentNode()) {
            case Some(node) => node.id == second.id
            case None => false
        },
        true
    )
    @Expect(
        match (context.root) {
            case Some(node) => node.id == document.id
            case None => false
        },
        true
    )
}

@Test
func exprContextVariableAndNamespaceScopeTest() {
    let document = XmlDocument()
    let parent = ExprContext([document])
    parent.setVariable("limit", XPathValue.NumberValue(10.0))
    parent.setNamespace("book", "urn:book")

    let child = parent.createChild([document])

    @Expect(
        match (child.getVariable("limit")) {
            case Some(NumberValue(value)) => value == 10.0
            case _ => false
        },
        true
    )
    @Expect(child.resolveNamespace("book") == Some("urn:book"), true)
    @Expect(
        child.resolveNamespace("xml") ==
            Some("http://www.w3.org/XML/1998/namespace"),
        true
    )

    child.setVariable("limit", XPathValue.NumberValue(20.0))
    child.setNamespace("book", "urn:child")

    @Expect(
        match (child.getVariable("limit")) {
            case Some(NumberValue(value)) => value == 20.0
            case _ => false
        },
        true
    )
    @Expect(child.resolveNamespace("book") == Some("urn:child"), true)
    @Expect(parent.resolveNamespace("book") == Some("urn:book"), true)
}

@Test
func exprContextCloneTest() {
    let document = XmlDocument()
    let first = document.createElement("first")
    let second = document.createElement("second")
    document.appendChild(first)
    document.appendChild(second)

    let original = ExprContext([first])
    original.setVariable("name", XPathValue.StringValue("original"))
    original.setNamespace("p", "urn:original")
    original.returnOnFirstMatch = true
    original.caseInsensitive = true

    let copied = original.clone(nodeList: Some([second]), position: Some(0))
    copied.setVariable("name", XPathValue.StringValue("copied"))
    copied.setNamespace("p", "urn:copied")

    @Expect(
        match (copied.currentNode()) {
            case Some(node) => node.id == second.id
            case None => false
        },
        true
    )
    @Expect(
        match (copied.initialCurrentNode) {
            case Some(node) => node.id == first.id
            case None => false
        },
        true
    )
    @Expect(
        match (original.getVariable("name")) {
            case Some(StringValue(value)) => value == "original"
            case _ => false
        },
        true
    )
    @Expect(original.resolveNamespace("p") == Some("urn:original"), true)
    @Expect(copied.returnOnFirstMatch, true)
    @Expect(copied.caseInsensitive, true)
}

@Test
func exprContextKeyIndexTest() {
    let document = XmlDocument()
    let first = document.createElement("book")
    let second = document.createElement("book")
    let context = ExprContext([document])

    context.registerKey("bookById", "1001", first)
    context.registerKey("bookById", "1001", second)
    context.registerKey("bookById", "1001", first)

    let result = context.lookupKey("bookById", "1001")
    @Expect(result.size, 2)
    @Expect(result[0].id == first.id, true)
    @Expect(result[1].id == second.id, true)
    @Expect(context.lookupKey("missing", "1001").isEmpty(), true)
}
