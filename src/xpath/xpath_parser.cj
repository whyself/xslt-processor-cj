package xslt_processor.xpath

import std.collection.*
import std.convert.*
import xslt_processor.xml.*
/** XPath 文本经过扫描后得到的记号类型。 */
public enum XPathTokenType <: Equatable<XPathTokenType> {
    | Name
    | StringLiteral
    | NumberLiteral
    | Symbol
    | End

    private func code(): Int64 {
        match (this) {
            case Name => 1
            case StringLiteral => 2
            case NumberLiteral => 3
            case Symbol => 4
            case End => 5
        }
    }

    public override operator func ==(other: XPathTokenType): Bool {
        code() == other.code()
    }
}

public class XPathToken {
    public let tokenType: XPathTokenType
    public let text: String
    public let offset: Int64

    public init(tokenType: XPathTokenType, text: String, offset: Int64) {
        this.tokenType = tokenType
        this.text = text
        this.offset = offset
    }
}

/** XPath 1.0 路径支持的方向。 */
public enum XPathAxis {
    | Ancestor
    | AncestorOrSelf
    | Attribute
    | Child
    | Descendant
    | DescendantOrSelf
    | Following
    | FollowingSibling
    | Namespace
    | Parent
    | Preceding
    | PrecedingSibling
    | Self
}

/** 路径步骤要匹配什么节点。 */
public enum XPathNodeTest {
    /** `*`：匹配当前轴的主要节点类型。 */
    | AnyName
    /** `node()`：匹配任意节点类型。 */
    | AnyNode
    | Name(String)
    | NamespacePrefix(String)
    | Text
    | Comment
    | ProcessingInstruction(?String)
}

public enum XPathBinaryOperator {
    | Or
    | And
    | Equal
    | NotEqual
    | Less
    | LessOrEqual
    | Greater
    | GreaterOrEqual
    | Add
    | Subtract
    | Multiply
    | Divide
    | Modulo
}

/**
 * 一步路径，例如 child::book[@id="1"]。
 *
 * predicates 按书写顺序保存方括号中的过滤条件。
 */
public class XPathStep {
    public let axis: XPathAxis
    public let nodeTest: XPathNodeTest
    public let predicates: ArrayList<XPathExpression> = ArrayList<XPathExpression>()

    public init(axis: XPathAxis, nodeTest: XPathNodeTest) {
        this.axis = axis
        this.nodeTest = nodeTest
    }

    public func addPredicate(predicate: XPathExpression): Unit {
        predicates.add(predicate)
    }
}

/**
 * XPath 抽象语法树。
 *
 * Parser 负责创建这些结构，Evaluator 再递归执行。模型本身不包含计算逻辑，
 * 因而解析和执行可以分别测试。
 */
public enum XPathExpression {
    | Literal(String)
    | Number(Float64)
    | Variable(String)
    | Binary(XPathBinaryOperator, XPathExpression, XPathExpression)
    | UnaryMinus(XPathExpression)
    | FunctionCall(String, Array<XPathExpression>)
    | LocationPath(Bool, Array<XPathStep>)
    | Filter(XPathExpression, Array<XPathExpression>)
    | Union(XPathExpression, XPathExpression)
    | Path(XPathExpression, XPathExpression)
}

private func xpathExpressionReturnsNumber(expression: XPathExpression): Bool {
    match (expression) {
        case Number(_) | UnaryMinus(_) => true
        case Binary(op, _, _) => match (op) {
            case XPathBinaryOperator.Add | XPathBinaryOperator.Subtract | XPathBinaryOperator.Multiply
                | XPathBinaryOperator.Divide | XPathBinaryOperator.Modulo => true
            case _ => false
        }
        case FunctionCall(name, _) => name == "last" || name == "position" || name == "count" || name == "string-length" ||
            name == "number" || name == "sum" || name == "floor" || name == "ceiling" || name == "round"
        case _ => false
    }
}

private func xpathPredicateHasPositionalSelector(expression: XPathExpression, recursive: Bool): Bool {
    if (!recursive && xpathExpressionReturnsNumber(expression)) {
        return true
    }
    match (expression) {
        case FunctionCall(name, _) => name == "last" || name == "position"
        case Binary(_, left, right) => xpathPredicateHasPositionalSelector(left, true) ||
            xpathPredicateHasPositionalSelector(right, true)
        case _ => false
    }
}

/** 判断路径步骤是否包含位置谓词。 */
public func xpathStepHasPositionalPredicate(step: XPathStep): Bool {
    for (predicate in step.predicates) {
        if (xpathPredicateHasPositionalSelector(predicate, false)) {
            return true
        }
    }
    false
}

/** 判断路径表达式的任一步是否包含位置选择器。 */
public func xpathHasPositionalPredicate(expression: XPathExpression): Bool {
    match (expression) {
        case LocationPath(_, steps) =>
            for (step in steps) {
                if (xpathStepHasPositionalPredicate(step)) {
                    return true
                }
            }
            false
        case Path(left, right) => xpathHasPositionalPredicate(left) || xpathHasPositionalPredicate(right)
        case Union(left, right) => xpathHasPositionalPredicate(left) || xpathHasPositionalPredicate(right)
        case Filter(_, predicates) =>
            for (predicate in predicates) {
                if (xpathPredicateHasPositionalSelector(predicate, false)) {
                    return true
                }
            }
            false
        case _ => false
    }
}

/**
 * 一步路径中方括号之前的解析结果。
 *
 * step 保存方向和节点测试，nextIndex 指向节点测试之后的第一个 Token。
 */
public class XPathStepHead {
    public let step: XPathStep
    public let nextIndex: Int64

    public init(step: XPathStep, nextIndex: Int64) {
        this.step = step
        this.nextIndex = nextIndex
    }
}

/**
 * 解析一步路径中最固定的部分。
 *
 * 例如 `ancestor::book[@id]` 会先得到 Ancestor + Name("book")，并把
 * nextIndex 放在 `[` 上。谓词由完整表达式解析器继续处理，因为谓词内部
 * 本身又可能是一段 XPath 表达式。
 */
public func xpathParseStepHead(tokens: Array<XPathToken>, index: Int64): XPathStepHead {
    let token = tokens[index]
    // 处理开头的符号：. .. * @
    if (token.tokenType == XPathTokenType.Symbol) {
        if (token.text == ".") {
            return XPathStepHead(XPathStep(XPathAxis.Self, AnyNode), index + 1)
        }
        if (token.text == "..") {
            return XPathStepHead(XPathStep(XPathAxis.Parent, AnyNode), index + 1)
        }
        if (token.text == "*") {
            return XPathStepHead(XPathStep(XPathAxis.Child, AnyName), index + 1)
        }
        if (token.text == "@") {
            let axis = XPathAxis.Attribute
            let nodeStart = index + 1
            let current = tokens[nodeStart]
            // 节点测试：* / 函数测试 / x:* / 限定名 / 简单名称
            if (current.tokenType == XPathTokenType.Symbol && current.text == "*") {
                return XPathStepHead(XPathStep(axis, AnyName), nodeStart + 1)
            }
            if (current.tokenType == XPathTokenType.Name) {
                if (current.text == "node" || current.text == "text" || current.text == "comment" || current.text ==
                    "processing-instruction") {
                    // 必须有 ( )
                    if (nodeStart + 1 >= tokens.size) {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                    }
                    let open = tokens[nodeStart + 1]
                    if (open.tokenType != XPathTokenType.Symbol || open.text != "(") {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${open.offset}.")
                    }
                    if (current.text == "node") {
                        if (nodeStart + 2 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let close = tokens[nodeStart + 2]
                        if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                        }
                        return XPathStepHead(XPathStep(axis, AnyNode), nodeStart + 3)
                    }
                    if (current.text == "text") {
                        if (nodeStart + 2 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let close = tokens[nodeStart + 2]
                        if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                        }
                        return XPathStepHead(XPathStep(axis, Text), nodeStart + 3)
                    }
                    if (current.text == "comment") {
                        if (nodeStart + 2 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let close = tokens[nodeStart + 2]
                        if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                        }
                        return XPathStepHead(XPathStep(axis, Comment), nodeStart + 3)
                    }
                    if (current.text == "processing-instruction") {
                        if (nodeStart + 2 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let nextOrClose = tokens[nodeStart + 2]
                        if (nextOrClose.tokenType == XPathTokenType.Symbol && nextOrClose.text == ")") {
                            return XPathStepHead(XPathStep(axis, ProcessingInstruction(None)), nodeStart + 3)
                        }
                        if (nextOrClose.tokenType == XPathTokenType.StringLiteral) {
                            if (nodeStart + 3 >= tokens.size) {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                            }
                            let close = tokens[nodeStart + 3]
                            if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                            }
                            return XPathStepHead(XPathStep(axis, ProcessingInstruction(Some(nextOrClose.text))),
                                nodeStart + 4)
                        }
                        throw IllegalArgumentException("Invalid XPath expression at offset ${nextOrClose.offset}.")
                    }
                }
                // x:*
                if (nodeStart + 2 < tokens.size) {
                    let next1 = tokens[nodeStart + 1]
                    let next2 = tokens[nodeStart + 2]
                    if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                        .Symbol && next2.text == "*") {
                        return XPathStepHead(XPathStep(axis, NamespacePrefix(current.text)), nodeStart + 3)
                    }
                }
                // 限定名 prefix:local
                if (nodeStart + 2 < tokens.size) {
                    let next1 = tokens[nodeStart + 1]
                    let next2 = tokens[nodeStart + 2]
                    if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                        .Name) {
                        return XPathStepHead(XPathStep(axis, Name(current.text + ":" + next2.text)), nodeStart + 3)
                    }
                }
                // 简单名称
                return XPathStepHead(XPathStep(axis, Name(current.text)), nodeStart + 1)
            }
            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
        }
        throw IllegalArgumentException("Invalid XPath expression at offset ${token.offset}.")
    }
    // Name 开头
    if (token.tokenType == XPathTokenType.Name) {
        // 检查 name::
        if (index + 1 < tokens.size) {
            let next = tokens[index + 1]
            if (next.tokenType == XPathTokenType.Symbol && next.text == "::") {
                let axisText = token.text
                var axis: XPathAxis
                if (axisText == "ancestor") {
                    axis = XPathAxis.Ancestor
                } else if (axisText == "ancestor-or-self") {
                    axis = XPathAxis.AncestorOrSelf
                } else if (axisText == "attribute") {
                    axis = XPathAxis.Attribute
                } else if (axisText == "child") {
                    axis = XPathAxis.Child
                } else if (axisText == "descendant") {
                    axis = XPathAxis.Descendant
                } else if (axisText == "descendant-or-self") {
                    axis = XPathAxis.DescendantOrSelf
                } else if (axisText == "following") {
                    axis = XPathAxis.Following
                } else if (axisText == "following-sibling") {
                    axis = XPathAxis.FollowingSibling
                } else if (axisText == "namespace") {
                    axis = XPathAxis.Namespace
                } else if (axisText == "parent") {
                    axis = XPathAxis.Parent
                } else if (axisText == "preceding") {
                    axis = XPathAxis.Preceding
                } else if (axisText == "preceding-sibling") {
                    axis = XPathAxis.PrecedingSibling
                } else if (axisText == "self") {
                    axis = XPathAxis.Self
                } else {
                    throw IllegalArgumentException("Invalid XPath expression at offset ${token.offset}.")
                }
                let nodeStart = index + 2
                let current = tokens[nodeStart]
                // 节点测试
                if (current.tokenType == XPathTokenType.Symbol && current.text == "*") {
                    return XPathStepHead(XPathStep(axis, AnyName), nodeStart + 1)
                }
                if (current.tokenType == XPathTokenType.Name) {
                    if (current.text == "node" || current.text == "text" || current.text == "comment" || current.text ==
                        "processing-instruction") {
                        if (nodeStart + 1 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let open = tokens[nodeStart + 1]
                        if (open.tokenType != XPathTokenType.Symbol || open.text != "(") {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${open.offset}.")
                        }
                        if (current.text == "node") {
                            if (nodeStart + 2 >= tokens.size) {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                            }
                            let close = tokens[nodeStart + 2]
                            if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                            }
                            return XPathStepHead(XPathStep(axis, AnyNode), nodeStart + 3)
                        }
                        if (current.text == "text") {
                            if (nodeStart + 2 >= tokens.size) {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                            }
                            let close = tokens[nodeStart + 2]
                            if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                            }
                            return XPathStepHead(XPathStep(axis, Text), nodeStart + 3)
                        }
                        if (current.text == "comment") {
                            if (nodeStart + 2 >= tokens.size) {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                            }
                            let close = tokens[nodeStart + 2]
                            if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                            }
                            return XPathStepHead(XPathStep(axis, Comment), nodeStart + 3)
                        }
                        if (current.text == "processing-instruction") {
                            if (nodeStart + 2 >= tokens.size) {
                                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                            }
                            let nextOrClose = tokens[nodeStart + 2]
                            if (nextOrClose.tokenType == XPathTokenType.Symbol && nextOrClose.text == ")") {
                                return XPathStepHead(XPathStep(axis, ProcessingInstruction(None)), nodeStart + 3)
                            }
                            if (nextOrClose.tokenType == XPathTokenType.StringLiteral) {
                                if (nodeStart + 3 >= tokens.size) {
                                    throw IllegalArgumentException(
                                        "Invalid XPath expression at offset ${current.offset}.")
                                }
                                let close = tokens[nodeStart + 3]
                                if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                                    throw IllegalArgumentException(
                                        "Invalid XPath expression at offset ${close.offset}.")
                                }
                                return XPathStepHead(XPathStep(axis, ProcessingInstruction(Some(nextOrClose.text))),
                                    nodeStart + 4)
                            }
                            throw IllegalArgumentException("Invalid XPath expression at offset ${nextOrClose.offset}.")
                        }
                    }
                    // x:*
                    if (nodeStart + 2 < tokens.size) {
                        let next1 = tokens[nodeStart + 1]
                        let next2 = tokens[nodeStart + 2]
                        if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                            .Symbol && next2.text == "*") {
                            return XPathStepHead(XPathStep(axis, NamespacePrefix(current.text)), nodeStart + 3)
                        }
                    }
                    // prefix:local
                    if (nodeStart + 2 < tokens.size) {
                        let next1 = tokens[nodeStart + 1]
                        let next2 = tokens[nodeStart + 2]
                        if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                            .Name) {
                            return XPathStepHead(XPathStep(axis, Name(current.text + ":" + next2.text)), nodeStart + 3)
                        }
                    }
                    // 简单名称
                    return XPathStepHead(XPathStep(axis, Name(current.text)), nodeStart + 1)
                }
                throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
            }
        }
        // 没有 ::，默认 Child 轴
        let axis = XPathAxis.Child
        let nodeStart = index
        let current = tokens[nodeStart]
        if (current.tokenType == XPathTokenType.Symbol && current.text == "*") {
            return XPathStepHead(XPathStep(axis, AnyName), nodeStart + 1)
        }
        if (current.tokenType == XPathTokenType.Name) {
            if (current.text == "node" || current.text == "text" || current.text == "comment" || current.text ==
                "processing-instruction") {
                if (nodeStart + 1 >= tokens.size) {
                    throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                }
                let open = tokens[nodeStart + 1]
                if (open.tokenType != XPathTokenType.Symbol || open.text != "(") {
                    throw IllegalArgumentException("Invalid XPath expression at offset ${open.offset}.")
                }
                if (current.text == "node") {
                    if (nodeStart + 2 >= tokens.size) {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                    }
                    let close = tokens[nodeStart + 2]
                    if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                    }
                    return XPathStepHead(XPathStep(axis, AnyNode), nodeStart + 3)
                }
                if (current.text == "text") {
                    if (nodeStart + 2 >= tokens.size) {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                    }
                    let close = tokens[nodeStart + 2]
                    if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                    }
                    return XPathStepHead(XPathStep(axis, Text), nodeStart + 3)
                }
                if (current.text == "comment") {
                    if (nodeStart + 2 >= tokens.size) {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                    }
                    let close = tokens[nodeStart + 2]
                    if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                    }
                    return XPathStepHead(XPathStep(axis, Comment), nodeStart + 3)
                }
                if (current.text == "processing-instruction") {
                    if (nodeStart + 2 >= tokens.size) {
                        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                    }
                    let nextOrClose = tokens[nodeStart + 2]
                    if (nextOrClose.tokenType == XPathTokenType.Symbol && nextOrClose.text == ")") {
                        return XPathStepHead(XPathStep(axis, ProcessingInstruction(None)), nodeStart + 3)
                    }
                    if (nextOrClose.tokenType == XPathTokenType.StringLiteral) {
                        if (nodeStart + 3 >= tokens.size) {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
                        }
                        let close = tokens[nodeStart + 3]
                        if (close.tokenType != XPathTokenType.Symbol || close.text != ")") {
                            throw IllegalArgumentException("Invalid XPath expression at offset ${close.offset}.")
                        }
                        return XPathStepHead(XPathStep(axis, ProcessingInstruction(Some(nextOrClose.text))),
                            nodeStart + 4)
                    }
                    throw IllegalArgumentException("Invalid XPath expression at offset ${nextOrClose.offset}.")
                }
            }
            // x:*
            if (nodeStart + 2 < tokens.size) {
                let next1 = tokens[nodeStart + 1]
                let next2 = tokens[nodeStart + 2]
                if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                    .Symbol && next2.text == "*") {
                    return XPathStepHead(XPathStep(axis, NamespacePrefix(current.text)), nodeStart + 3)
                }
            }
            // prefix:local
            if (nodeStart + 2 < tokens.size) {
                let next1 = tokens[nodeStart + 1]
                let next2 = tokens[nodeStart + 2]
                if (next1.tokenType == XPathTokenType.Symbol && next1.text == ":" && next2.tokenType == XPathTokenType
                    .Name) {
                    return XPathStepHead(XPathStep(axis, Name(current.text + ":" + next2.text)), nodeStart + 3)
                }
            }
            // 简单名称
            return XPathStepHead(XPathStep(axis, Name(current.text)), nodeStart + 1)
        }
        throw IllegalArgumentException("Invalid XPath expression at offset ${current.offset}.")
    }
    throw IllegalArgumentException("Invalid XPath expression at offset ${token.offset}.")
}

/**
 * 把 XPath 字符串切分成 Parser 可以逐个读取的 Token。
 *
 * 这里只识别文字、数字、名称和符号，不判断表达式是否合理。例如 `book`
 * 和 `[` 会分别保存；至于方括号有没有闭合，由 parseXPathTokens 判断。
 */
public func tokenizeXPath(source: String): Array<XPathToken> {
    let runes = source.toRuneArray()
    let runeCount = runes.size
    let capacity = runeCount + 1
    var tokens = Array<XPathToken>(capacity, repeat: XPathToken(XPathTokenType.End, "", 0))
    var count = 0
    var i = 0
    while (i < runeCount) {
        let c = runes[i]
        if (c == Rune(0x20) || c == Rune(0x09) || c == Rune(0x0A) || c == Rune(0x0D)) {
            i++
            continue
        }
        if (c == Rune(0x27) || c == Rune(0x22)) {
            let delimiter = c
            let start = i
            i++
            while (i < runeCount && runes[i] != delimiter) {
                i++
            }
            if (i >= runeCount) {
                throw IllegalArgumentException("Invalid XPath token at offset ${start}.")
            }
            let text = xmlRuneSlice(runes, start + 1, i)
            tokens[count] = XPathToken(XPathTokenType.StringLiteral, text, start)
            count++
            i++
            continue
        }
        if ((c >= Rune(0x30) && c <= Rune(0x39)) || (c == Rune(0x2E) && i + 1 < runeCount && runes[i + 1] >= Rune(0x30) &&
            runes[i + 1] <= Rune(0x39))) {
            let startNum = i
            var dotSeen = (c == Rune(0x2E))
            if (c == Rune(0x2E) || (c >= Rune(0x30) && c <= Rune(0x39))) {
                i++
            }
            while (i < runeCount) {
                let ch = runes[i]
                if (ch >= Rune(0x30) && ch <= Rune(0x39)) {
                    i++
                } else if (ch == Rune(0x2E) && !dotSeen) {
                    dotSeen = true
                    i++
                } else {
                    break
                }
            }
            let text = xmlRuneSlice(runes, startNum, i)
            tokens[count] = XPathToken(XPathTokenType.NumberLiteral, text, startNum)
            count++
            continue
        }
        if ((c >= Rune(0x61) && c <= Rune(0x7A)) || (c >= Rune(0x41) && c <= Rune(0x5A)) || c == Rune(0x5F) || c > Rune(0x7F)) {
            let startName = i
            i++
            while (i < runeCount) {
                let nc = runes[i]
                if ((nc >= Rune(0x61) && nc <= Rune(0x7A)) || (nc >= Rune(0x41) && nc <= Rune(0x5A)) || nc == Rune(0x5F) ||
                    (nc >= Rune(0x30) && nc <= Rune(0x39)) || nc > Rune(0x7F)) {
                    i++
                } else if (nc == Rune(0x2D)) {
                    i++
                } else if (nc == Rune(0x3A)) {
                    if (i + 1 < runeCount && runes[i + 1] == Rune(0x3A)) {
                        break
                    } else {
                        i++
                    }
                } else {
                    break
                }
            }
            let text = xmlRuneSlice(runes, startName, i)
            tokens[count] = XPathToken(XPathTokenType.Name, text, startName)
            count++
            continue
        }
        if (i + 1 < runeCount) {
            let next = runes[i + 1]
            if ((c == Rune(0x2F) && next == Rune(0x2F)) || (c == Rune(0x2E) && next == Rune(0x2E)) || (c == Rune(0x3A) &&
                next == Rune(0x3A)) || (c == Rune(0x21) && next == Rune(0x3D)) || (c == Rune(0x3C) && next == Rune(0x3D)) ||
                (c == Rune(0x3E) && next == Rune(0x3D))) {
                let sym = xmlRuneSlice(runes, i, i + 2)
                tokens[count] = XPathToken(XPathTokenType.Symbol, sym, i)
                count++
                i += 2
                continue
            }
        }
        if (c == Rune(0x2F) || c == Rune(0x2E) || c == Rune(0x40) || c == Rune(0x5B) || c == Rune(0x5D) || c == Rune(0x28) ||
            c == Rune(0x29) || c == Rune(0x2C) || c == Rune(0x7C) || c == Rune(0x3D) || c == Rune(0x3C) || c == Rune(0x3E) ||
            c == Rune(0x2B) || c == Rune(0x2D) || c == Rune(0x2A) || c == Rune(0x24) || c == Rune(0x3A)) {
            let sym = xmlRuneSlice(runes, i, i + 1)
            tokens[count] = XPathToken(XPathTokenType.Symbol, sym, i)
            count++
            i++
            continue
        }
        throw IllegalArgumentException("Invalid XPath token at offset ${i}.")
    }
    tokens[count] = XPathToken(XPathTokenType.End, "", runeCount)
    count++
    let result = Array<XPathToken>(count, repeat: XPathToken(XPathTokenType.End, "", 0))
    var j = 0
    while (j < count) {
        result[j] = tokens[j]
        j++
    }
    return result
}

/**
 * XPath 建树主流程。
 *
 * 它读取 tokenizeXPath 产生的 Token，处理括号、运算符优先级、函数调用、
 * 路径连接和谓词，最后生成 XPathExpression。它只建立结构，不读取 XML，
 * 也不计算表达式结果。
 */
public func parseXPathTokens(tokens: Array<XPathToken>): XPathExpression {
    var index: Int64 = 0
    func peek(): XPathToken {
        return tokens[index]
    }
    func consume(): XPathToken {
        let tok = tokens[index]
        index++
        return tok
    }
    func expect(text: String): Unit {
        if (peek().text != text) {
            throw IllegalArgumentException("Invalid XPath expression at offset ${peek().offset}.")
        }
        index++
    }

    func parseExpression(): XPathExpression {
        func parsePrimary(): XPathExpression {
            let tok = peek()
            if (tok.tokenType == XPathTokenType.Symbol && tok.text == "(") {
                consume()
                let inner = parseExpression()
                expect(")")
                return inner
            }
            if (tok.tokenType == XPathTokenType.StringLiteral) {
                consume()
                return XPathExpression.Literal(tok.text)
            }
            if (tok.tokenType == XPathTokenType.Symbol && tok.text == "-") {
                consume()
                return XPathExpression.UnaryMinus(parsePrimary())
            }
            if (tok.tokenType == XPathTokenType.NumberLiteral) {
                consume()
                return XPathExpression.Number(Float64.parse(tok.text))
            }
            if (tok.tokenType == XPathTokenType.Symbol && tok.text == "$") {
                consume()
                let name = peek()
                if (name.tokenType != XPathTokenType.Name) {
                    throw IllegalArgumentException("Invalid XPath expression at offset ${name.offset}.")
                }
                consume()
                return XPathExpression.Variable(name.text)
            }
            if (tok.tokenType == XPathTokenType.Name && tok.text.size > 0 && tok.text.startsWith("$")) {
                consume()
                return XPathExpression.Variable(tok.text[1..])
            }
            if (tok.tokenType == XPathTokenType.Name) {
                let nameTok = tok
                let isNodeTest = nameTok.text == "node" || nameTok.text == "text" || nameTok.text == "comment" ||
                    nameTok.text == "processing-instruction"
                if (!isNodeTest && index + 1 < tokens.size && tokens[index + 1].tokenType == XPathTokenType.Symbol &&
                    tokens[index + 1].text == "(") {
                    consume()
                    consume()
                    let args = ArrayList<XPathExpression>()
                    if (!(peek().tokenType == XPathTokenType.Symbol && peek().text == ")")) {
                        args.add(parseExpression())
                        while (peek().tokenType == XPathTokenType.Symbol && peek().text == ",") {
                            consume()
                            args.add(parseExpression())
                        }
                    }
                    expect(")")
                    return XPathExpression.FunctionCall(nameTok.text, args.toArray())
                }
            }
            if (tok.tokenType == XPathTokenType.Symbol && tok.text == "/") {
                consume()
                let steps = ArrayList<XPathStep>()
                if (peek().tokenType == XPathTokenType.End || (peek().tokenType == XPathTokenType.Symbol && (peek()
                    .text == ")" || peek().text == "]" || peek().text == "," || peek().text == "|"))) {
                    return XPathExpression.LocationPath(true, [])
                }
                while (true) {
                    let result = xpathParseStepHead(tokens, index)
                    let step = result.step
                    index = result.nextIndex
                    while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                        consume()
                        let pred = parseExpression()
                        expect("]")
                        step.addPredicate(pred)
                    }
                    steps.add(step)
                    if (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                        let slash = consume()
                        if (slash.text == "//") {
                            steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                        }
                    } else {
                        break
                    }
                }
                return XPathExpression.LocationPath(true, steps.toArray())
            }
            if (tok.tokenType == XPathTokenType.Symbol && tok.text == "//") {
                consume()
                let steps = ArrayList<XPathStep>()
                steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                while (true) {
                    let result = xpathParseStepHead(tokens, index)
                    let step = result.step
                    index = result.nextIndex
                    while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                        consume()
                        let pred = parseExpression()
                        expect("]")
                        step.addPredicate(pred)
                    }
                    steps.add(step)
                    if (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                        let slash = consume()
                        if (slash.text == "//") {
                            steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                        }
                    } else {
                        break
                    }
                }
                return XPathExpression.LocationPath(true, steps.toArray())
            }
            let isStepStart = (tok.tokenType == XPathTokenType.Name) || (tok.tokenType == XPathTokenType.Symbol && (tok
                .text == "." || tok.text == ".." || tok.text == "*" || tok.text == "@"))
            if (isStepStart) {
                let steps = ArrayList<XPathStep>()
                while (true) {
                    let result = xpathParseStepHead(tokens, index)
                    let step = result.step
                    index = result.nextIndex
                    while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                        consume()
                        let pred = parseExpression()
                        expect("]")
                        step.addPredicate(pred)
                    }
                    steps.add(step)
                    if (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                        let slash = consume()
                        if (slash.text == "//") {
                            steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                        }
                    } else {
                        break
                    }
                }
                return XPathExpression.LocationPath(false, steps.toArray())
            }
            throw IllegalArgumentException("Invalid XPath expression at offset ${tok.offset}.")
        }

        var left = parsePrimary()
        let predicates = ArrayList<XPathExpression>()
        while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
            consume()
            let pred = parseExpression()
            expect("]")
            predicates.add(pred)
        }
        if (predicates.size > 0) {
            left = XPathExpression.Filter(left, predicates.toArray())
        }
        while (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
            let slash = consume()
            let steps = ArrayList<XPathStep>()
            if (slash.text == "//") {
                steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
            }
            while (true) {
                let result = xpathParseStepHead(tokens, index)
                let step = result.step
                index = result.nextIndex
                let stepPredicates = ArrayList<XPathExpression>()
                while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                    consume()
                    let pred = parseExpression()
                    expect("]")
                    stepPredicates.add(pred)
                }
                if (stepPredicates.size > 0) {
                    for (p in stepPredicates) {
                        step.addPredicate(p)
                    }
                }
                steps.add(step)
                if (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                    let slash2 = consume()
                    if (slash2.text == "//") {
                        steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                    }
                } else {
                    break
                }
            }
            let right = XPathExpression.LocationPath(false, steps.toArray())
            left = XPathExpression.Path(left, right)
        }
        func parseBinary(left: XPathExpression, minPrec: Int64): XPathExpression {
            var current = left
            func prec(op: String): Int64 {
                if (op == "or") {
                    return 1
                }
                if (op == "and") {
                    return 2
                }
                if (op == "=" || op == "!=") {
                    return 3
                }
                if (op == "<" || op == "<=" || op == ">" || op == ">=") {
                    return 4
                }
                if (op == "+" || op == "-") {
                    return 5
                }
                if (op == "*" || op == "div" || op == "mod") {
                    return 6
                }
                if (op == "|") {
                    return 7
                }
                return 0
            }
            while (index < tokens.size) {
                let tok = peek()
                var opText = ""
                if (tok.tokenType == XPathTokenType.Name && (tok.text == "or" || tok.text == "and" || tok.text == "div" ||
                    tok.text == "mod")) {
                    opText = tok.text
                } else if (tok.tokenType == XPathTokenType.Symbol && (tok.text == "=" || tok.text == "!=" || tok.text ==
                    "<" || tok.text == "<=" || tok.text == ">" || tok.text == ">=" || tok.text == "+" || tok.text == "-" ||
                    tok.text == "*" || tok.text == "|")) {
                    opText = tok.text
                }
                if (opText == "") {
                    break
                }
                let precedence = prec(opText)
                if (precedence < minPrec) {
                    break
                }
                consume()
                var right = parsePrimary()
                let rightPredicates = ArrayList<XPathExpression>()
                while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                    consume()
                    let pred = parseExpression()
                    expect("]")
                    rightPredicates.add(pred)
                }
                if (rightPredicates.size > 0) {
                    right = XPathExpression.Filter(right, rightPredicates.toArray())
                }
                while (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                    let slash = consume()
                    let steps = ArrayList<XPathStep>()
                    if (slash.text == "//") {
                        steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                    }
                    while (true) {
                        let result = xpathParseStepHead(tokens, index)
                        let step = result.step
                        index = result.nextIndex
                        let stepPredicates = ArrayList<XPathExpression>()
                        while (peek().tokenType == XPathTokenType.Symbol && peek().text == "[") {
                            consume()
                            let pred = parseExpression()
                            expect("]")
                            stepPredicates.add(pred)
                        }
                        if (stepPredicates.size > 0) {
                            for (p in stepPredicates) {
                                step.addPredicate(p)
                            }
                        }
                        steps.add(step)
                        if (peek().tokenType == XPathTokenType.Symbol && (peek().text == "/" || peek().text == "//")) {
                            let slash2 = consume()
                            if (slash2.text == "//") {
                                steps.add(XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode))
                            }
                        } else {
                            break
                        }
                    }
                    let right2 = XPathExpression.LocationPath(false, steps.toArray())
                    right = XPathExpression.Path(right, right2)
                }
                right = parseBinary(right, precedence + 1)
                if (opText == "|") {
                    current = XPathExpression.Union(current, right)
                } else {
                    let opEnum: XPathBinaryOperator
                    match (opText) {
                        case "or" => opEnum = XPathBinaryOperator.Or
                        case "and" => opEnum = XPathBinaryOperator.And
                        case "=" => opEnum = XPathBinaryOperator.Equal
                        case "!=" => opEnum = XPathBinaryOperator.NotEqual
                        case "<" => opEnum = XPathBinaryOperator.Less
                        case "<=" => opEnum = XPathBinaryOperator.LessOrEqual
                        case ">" => opEnum = XPathBinaryOperator.Greater
                        case ">=" => opEnum = XPathBinaryOperator.GreaterOrEqual
                        case "+" => opEnum = XPathBinaryOperator.Add
                        case "-" => opEnum = XPathBinaryOperator.Subtract
                        case "*" => opEnum = XPathBinaryOperator.Multiply
                        case "div" => opEnum = XPathBinaryOperator.Divide
                        case "mod" => opEnum = XPathBinaryOperator.Modulo
                        case _ => opEnum = XPathBinaryOperator.Or
                    }
                    current = XPathExpression.Binary(opEnum, current, right)
                }
            }
            return current
        }
        left = parseBinary(left, 1)
        return left
    }

    let result = parseExpression()
    if (peek().tokenType != XPathTokenType.End) {
        throw IllegalArgumentException("Invalid XPath expression at offset ${peek().offset}.")
    }
    return result
}

/** XPath 文本解析入口：先扫描 Token，再建立表达式树。 */
public func parseXPath(source: String): XPathExpression {
    if (source.trimAscii() == "/") {
        return XPathExpression.LocationPath(true, [])
    }
    let tokens = tokenizeXPath(source)
    if (tokens.size == 3 && tokens[0].tokenType == XPathTokenType.Symbol && tokens[0].text == "$" &&
        tokens[1].tokenType == XPathTokenType.Name && tokens[2].tokenType == XPathTokenType.End) {
        return XPathExpression.Variable(tokens[1].text)
    }
    parseXPathTokens(tokens)
}
