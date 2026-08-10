package xslt_processor.xml

private func sameNode(actual: ?XmlNode, expected: XmlNode): Bool {
    match (actual) {
        case Some(node) => refEq(node, expected)
        case None => false
    }
}

private func hasNode(actual: ?XmlNode): Bool {
    match (actual) {
        case Some(_) => true
        case None => false
    }
}

private func sameDocument(actual: ?XmlDocument, expected: XmlDocument): Bool {
    match (actual) {
        case Some(document) => refEq(document, expected)
        case None => false
    }
}

@Test
func documentFactoryTest() {
    let document = XmlDocument()
    let root = document.createElementNS("urn:book", "b:book")
    let text = document.createTextNode("仓颉")

    root.appendChild(text)
    document.appendChild(root)

    @Expect(root.nodeType, NodeType.Element)
    @Expect(root.prefix, Some("b"))
    @Expect(root.localName, "book")
    @Expect(root.namespaceUri, Some("urn:book"))
    @Expect(text.nodeValue, "仓颉")
    @Expect(sameNode(document.documentElement(), root), true)
    @Expect(sameDocument(root.ownerDocument, document), true)
}

@Test
func treeOperationTest() {
    let document = XmlDocument()
    let root = document.createElement("root")
    let first = document.createElement("first")
    let second = document.createElement("second")
    let middle = document.createElement("middle")

    document.appendChild(root)
    root.appendChild(first)
    root.appendChild(second)
    @Expect(root.insertBefore(middle, second), true)

    @Expect(root.childNodes.size, 3)
    @Expect(sameNode(middle.previousSibling(), first), true)
    @Expect(sameNode(middle.nextSibling(), second), true)
    @Expect(sameNode(middle.parentNode, root), true)

    @Expect(root.removeChild(middle), true)
    @Expect(root.childNodes.size, 2)
    @Expect(hasNode(middle.parentNode), false)
}

@Test
func attributeSearchAndCloneTest() {
    let document = XmlDocument()
    let root = document.createElement("catalog")
    let book = document.createElement("book")
    let title = document.createElement("title")

    book.setAttribute("id", "b1")
    book.setAttributeNS("urn:meta", "m:lang", "zh")
    book.appendChild(title)
    root.appendChild(book)
    document.appendChild(root)

    @Expect(book.getAttribute("id"), Some("b1"))
    @Expect(book.getAttributeNS("urn:meta", "lang"), Some("zh"))
    @Expect(document.getElementsByTagName("title").size, 1)
    @Expect(document.getElementsByTagNameNS("*", "book").size, 1)
    @Expect(sameNode(document.getElementById("b1"), book), true)
    @Expect(sameNode(title.getAncestorByLocalName("catalog"), root), true)

    let copy = document.cloneNode()
    @Expect(copy.getElementsByTagName("book").size, 1)
    @Expect(hasNode(copy.getElementById("b1")), true)
    @Expect(copy.id == document.id, false)
}
