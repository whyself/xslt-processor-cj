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
    public let predicates = ArrayList<XPathExpression>()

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
func xpathStepHasPositionalPredicate(step: XPathStep): Bool {
    for (predicate in step.predicates) {
        if (xpathPredicateHasPositionalSelector(predicate, false)) {
            return true
        }
    }
    false
}

/** 判断路径表达式的任一步是否包含位置选择器。 */
func xpathHasPositionalPredicate(expression: XPathExpression): Bool {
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
    var axis = XPathAxis.Child
    var idx = index

    if (idx >= tokens.size) {
        throw IllegalArgumentException("Invalid XPath expression at offset ${tokens[tokens.size - 1].offset}.")
    }

    let first = tokens[idx]
    if (first.tokenType == XPathTokenType.Symbol) {
        if (first.text == "*") {
            return XPathStepHead(XPathStep(XPathAxis.Child, XPathNodeTest.AnyName), idx + 1)
        }
        if (first.text == ".") {
            return XPathStepHead(XPathStep(XPathAxis.Self, XPathNodeTest.AnyNode), idx + 1)
        }
        if (first.text == "..") {
            return XPathStepHead(XPathStep(XPathAxis.Parent, XPathNodeTest.AnyNode), idx + 1)
        }
        if (first.text == "@") {
            axis = XPathAxis.Attribute
            idx += 1
        } else {
            throw IllegalArgumentException("Invalid XPath expression at offset ${first.offset}.")
        }
    } else if (first.tokenType == XPathTokenType.Name) {
        if (idx + 1 < tokens.size && tokens[idx + 1].tokenType == XPathTokenType.Symbol && tokens[idx + 1].text == "::") {
            let axisName = first.text
            if (axisName == "ancestor") {
                axis = XPathAxis.Ancestor
            } else if (axisName == "ancestor-or-self") {
                axis = XPathAxis.AncestorOrSelf
            } else if (axisName == "attribute") {
                axis = XPathAxis.Attribute
            } else if (axisName == "child") {
                axis = XPathAxis.Child
            } else if (axisName == "descendant") {
                axis = XPathAxis.Descendant
            } else if (axisName == "descendant-or-self") {
                axis = XPathAxis.DescendantOrSelf
            } else if (axisName == "following") {
                axis = XPathAxis.Following
            } else if (axisName == "following-sibling") {
                axis = XPathAxis.FollowingSibling
            } else if (axisName == "namespace") {
                axis = XPathAxis.Namespace
            } else if (axisName == "parent") {
                axis = XPathAxis.Parent
            } else if (axisName == "preceding") {
                axis = XPathAxis.Preceding
            } else if (axisName == "preceding-sibling") {
                axis = XPathAxis.PrecedingSibling
            } else if (axisName == "self") {
                axis = XPathAxis.Self
            } else {
                throw IllegalArgumentException("Invalid XPath expression at offset ${first.offset}.")
            }
            idx += 2
        }
    } else {
        throw IllegalArgumentException("Invalid XPath expression at offset ${first.offset}.")
    }

    if (idx >= tokens.size) {
        throw IllegalArgumentException("Invalid XPath expression at offset ${tokens[tokens.size - 1].offset}.")
    }

    let test = tokens[idx]
    if (test.tokenType == XPathTokenType.Symbol) {
        if (test.text == "*") {
            return XPathStepHead(XPathStep(axis, XPathNodeTest.AnyName), idx + 1)
        }
        throw IllegalArgumentException("Invalid XPath expression at offset ${test.offset}.")
    }

    if (test.tokenType == XPathTokenType.Name) {
        let name = test.text
        let hasLeftParen = idx + 1 < tokens.size && tokens[idx + 1].tokenType == XPathTokenType.Symbol && tokens[idx + 1].text == "("

        if (hasLeftParen) {
            if (name == "node") {
                if (idx + 2 < tokens.size && tokens[idx + 2].tokenType == XPathTokenType.Symbol && tokens[idx + 2].text == ")") {
                    return XPathStepHead(XPathStep(axis, XPathNodeTest.AnyNode), idx + 3)
                }
                var off = tokens[tokens.size - 1].offset
                if (idx + 2 < tokens.size) {
                    off = tokens[idx + 2].offset
                }
                throw IllegalArgumentException("Invalid XPath expression at offset ${off}.")
            }
            if (name == "text") {
                if (idx + 2 < tokens.size && tokens[idx + 2].tokenType == XPathTokenType.Symbol && tokens[idx + 2].text == ")") {
                    return XPathStepHead(XPathStep(axis, XPathNodeTest.Text), idx + 3)
                }
                var off = tokens[tokens.size - 1].offset
                if (idx + 2 < tokens.size) {
                    off = tokens[idx + 2].offset
                }
                throw IllegalArgumentException("Invalid XPath expression at offset ${off}.")
            }
            if (name == "comment") {
                if (idx + 2 < tokens.size && tokens[idx + 2].tokenType == XPathTokenType.Symbol && tokens[idx + 2].text == ")") {
                    return XPathStepHead(XPathStep(axis, XPathNodeTest.Comment), idx + 3)
                }
                var off = tokens[tokens.size - 1].offset
                if (idx + 2 < tokens.size) {
                    off = tokens[idx + 2].offset
                }
                throw IllegalArgumentException("Invalid XPath expression at offset ${off}.")
            }
            if (name == "processing-instruction") {
                if (idx + 2 < tokens.size && tokens[idx + 2].tokenType == XPathTokenType.Symbol && tokens[idx + 2].text == ")") {
                    return XPathStepHead(XPathStep(axis, XPathNodeTest.ProcessingInstruction(None)), idx + 3)
                }
                if (idx + 3 < tokens.size && tokens[idx + 2].tokenType == XPathTokenType.StringLiteral && tokens[idx + 3].tokenType == XPathTokenType.Symbol && tokens[idx + 3].text == ")") {
                    return XPathStepHead(XPathStep(axis, XPathNodeTest.ProcessingInstruction(Some(tokens[idx + 2].text))), idx + 4)
                }
                var off = tokens[tokens.size - 1].offset
                if (idx + 2 < tokens.size) {
                    off = tokens[idx + 2].offset
                }
                throw IllegalArgumentException("Invalid XPath expression at offset ${off}.")
            }
            throw IllegalArgumentException("Invalid XPath expression at offset ${test.offset}.")
        }

        if (idx + 1 < tokens.size && tokens[idx + 1].tokenType == XPathTokenType.Symbol && tokens[idx + 1].text == "::") {
            throw IllegalArgumentException("Invalid XPath expression at offset ${tokens[idx + 1].offset}.")
        }

        let hasColon = idx + 2 < tokens.size && tokens[idx + 1].tokenType == XPathTokenType.Symbol && tokens[idx + 1].text == ":"
        if (hasColon) {
            let afterColon = tokens[idx + 2]
            if (afterColon.tokenType == XPathTokenType.Name) {
                return XPathStepHead(XPathStep(axis, XPathNodeTest.Name("${name}:${afterColon.text}")), idx + 3)
            }
            if (afterColon.tokenType == XPathTokenType.Symbol && afterColon.text == "*") {
                return XPathStepHead(XPathStep(axis, XPathNodeTest.NamespacePrefix(name)), idx + 3)
            }
            throw IllegalArgumentException("Invalid XPath expression at offset ${afterColon.offset}.")
        }

        return XPathStepHead(XPathStep(axis, XPathNodeTest.Name(name)), idx + 1)
    }

    throw IllegalArgumentException("Invalid XPath expression at offset ${test.offset}.")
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
    var tokens = Array<XPathToken>(runeCount + 1, {_ => XPathToken(Symbol, "", 0)})
    var tokenCount = 0
    var i = 0
    while (i < runeCount) {
        let current = runes[i]
        if (current == r' ' || current == r'\t' || current == r'\n' || current == r'\r') {
            i++
        } else if (current == r'\'' || current == r'"') {
            let delimiter = current
            let start = i
            i++
            var found = false
            while (i < runeCount) {
                if (runes[i] == delimiter) {
                    found = true
                    break
                }
                i++
            }
            if (!found) {
                throw IllegalArgumentException("Invalid XPath token at offset ${start}.")
            }
            let text = xmlRuneSlice(runes, start + 1, i)
            tokens[tokenCount] = XPathToken(StringLiteral, text, start)
            tokenCount++
            i++
        } else if (current >= r'0' && current <= r'9') {
            let start = i
            while (i < runeCount && runes[i] >= r'0' && runes[i] <= r'9') {
                i++
            }
            if (i < runeCount && runes[i] == r'.') {
                i++
                while (i < runeCount && runes[i] >= r'0' && runes[i] <= r'9') {
                    i++
                }
            }
            let text = xmlRuneSlice(runes, start, i)
            tokens[tokenCount] = XPathToken(NumberLiteral, text, start)
            tokenCount++
        } else if (current == r'.') {
            if (i + 1 < runeCount && runes[i + 1] >= r'0' && runes[i + 1] <= r'9') {
                let start = i
                i++
                while (i < runeCount && runes[i] >= r'0' && runes[i] <= r'9') {
                    i++
                }
                let text = xmlRuneSlice(runes, start, i)
                tokens[tokenCount] = XPathToken(NumberLiteral, text, start)
                tokenCount++
            } else if (i + 1 < runeCount && runes[i + 1] == r'.') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                let text = "."
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i++
            }
        } else if (current == r'/') {
            if (i + 1 < runeCount && runes[i + 1] == r'/') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                let text = "/"
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i++
            }
        } else if (current == r'@' || current == r'[' || current == r']' || current == r'(' || current == r')' || current == r',' || current == r'|' || current == r'=' || current == r'+' || current == r'-' || current == r'*' || current == r'$') {
            let text = xmlRuneSlice(runes, i, i + 1)
            tokens[tokenCount] = XPathToken(Symbol, text, i)
            tokenCount++
            i++
        } else if (current == r'<') {
            if (i + 1 < runeCount && runes[i + 1] == r'=') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                let text = "<"
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i++
            }
        } else if (current == r'>') {
            if (i + 1 < runeCount && runes[i + 1] == r'=') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                let text = ">"
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i++
            }
        } else if (current == r'!') {
            if (i + 1 < runeCount && runes[i + 1] == r'=') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                throw IllegalArgumentException("Invalid XPath token at offset ${i}.")
            }
        } else if (current == r':') {
            if (i + 1 < runeCount && runes[i + 1] == r':') {
                let text = xmlRuneSlice(runes, i, i + 2)
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i += 2
            } else {
                let text = ":"
                tokens[tokenCount] = XPathToken(Symbol, text, i)
                tokenCount++
                i++
            }
        } else if (current >= Rune(0x80) || (current >= r'a' && current <= r'z') || (current >= r'A' && current <= r'Z') || current == r'_') {
            let start = i
            i++
            while (i < runeCount) {
                let ch = runes[i]
                if (ch >= Rune(0x80) || (ch >= r'a' && ch <= r'z') || (ch >= r'A' && ch <= r'Z') || (ch >= r'0' && ch <= r'9') || ch == r'_' || ch == r'-') {
                    i++
                } else if (ch == r':') {
                    if (i + 1 < runeCount && runes[i + 1] == r':') {
                        break
                    }
                    i++
                } else {
                    break
                }
            }
            let text = xmlRuneSlice(runes, start, i)
            tokens[tokenCount] = XPathToken(Name, text, start)
            tokenCount++
        } else {
            throw IllegalArgumentException("Invalid XPath token at offset ${i}.")
        }
    }
    let endText = ""
    tokens[tokenCount] = XPathToken(End, endText, runeCount)
    tokenCount++
    var result = Array<XPathToken>(tokenCount, {_ => XPathToken(Symbol, "", 0)})
    var j = 0
    while (j < tokenCount) {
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

    func currentToken(): XPathToken {
        return tokens[index]
    }

    func advance(): XPathToken {
        let token = tokens[index]
        index++
        return token
    }

    func matchSymbol(text: String): Bool {
        if (currentToken().tokenType == XPathTokenType.Symbol && currentToken().text == text) {
            index++
            return true
        }
        return false
    }

    func matchName(text: String): Bool {
        if (currentToken().tokenType == XPathTokenType.Name && currentToken().text == text) {
            index++
            return true
        }
        return false
    }

    func expectSymbol(text: String): Unit {
        if (!matchSymbol(text)) {
            throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
        }
    }

    func expectName(text: String): Unit {
        if (!matchName(text)) {
            throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
        }
    }

    func getBinaryOperator(text: String): XPathBinaryOperator {
        match (text) {
            case "or" => return XPathBinaryOperator.Or
            case "and" => return XPathBinaryOperator.And
            case "=" => return XPathBinaryOperator.Equal
            case "!=" => return XPathBinaryOperator.NotEqual
            case "<" => return XPathBinaryOperator.Less
            case "<=" => return XPathBinaryOperator.LessOrEqual
            case ">" => return XPathBinaryOperator.Greater
            case ">=" => return XPathBinaryOperator.GreaterOrEqual
            case "+" => return XPathBinaryOperator.Add
            case "-" => return XPathBinaryOperator.Subtract
            case "*" => return XPathBinaryOperator.Multiply
            case "div" => return XPathBinaryOperator.Divide
            case "mod" => return XPathBinaryOperator.Modulo
            case _ => throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
        }
    }

    func getPrecedence(token: XPathToken): Int64 {
        if (token.tokenType == XPathTokenType.Name) {
            match (token.text) {
                case "or" => return 1
                case "and" => return 2
                case "div" => return 7
                case "mod" => return 7
                case _ => return -1
            }
        } else if (token.tokenType == XPathTokenType.Symbol) {
            match (token.text) {
                case "=" => return 3
                case "!=" => return 3
                case "<" => return 4
                case "<=" => return 4
                case ">" => return 4
                case ">=" => return 4
                case "+" => return 5
                case "-" => return 5
                case "*" => return 7
                case "|" => return 9
                case _ => return -1
            }
        }
        return -1
    }

    func parseExpression(minPrecedence: Int64): XPathExpression {
        func parseLocationPath(): XPathExpression {
            var absolute = false
            var steps = ArrayList<XPathStep>()
            if (matchSymbol("/")) {
                absolute = true
            } else if (matchSymbol("//")) {
                absolute = true
                let step = XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode)
                steps.add(step)
            }
            if (absolute && steps.size == 0 && (currentToken().tokenType == XPathTokenType.End ||
                (currentToken().tokenType == XPathTokenType.Symbol && (currentToken().text == ")" ||
                currentToken().text == "]" || currentToken().text == "," || currentToken().text == "|")))) {
                return XPathExpression.LocationPath(true, steps.toArray())
            }
            if (steps.size == 0 && !absolute) {
                let result = xpathParseStepHead(tokens, index)
                let step = result.step
                index = result.nextIndex
                while (matchSymbol("[")) {
                    let predicate = parseExpression(0)
                    step.addPredicate(predicate)
                    expectSymbol("]")
                }
                steps.add(step)
            } else if (steps.size > 0 || absolute) {
                let result = xpathParseStepHead(tokens, index)
                let step = result.step
                index = result.nextIndex
                while (matchSymbol("[")) {
                    let predicate = parseExpression(0)
                    step.addPredicate(predicate)
                    expectSymbol("]")
                }
                steps.add(step)
            }
            while (true) {
                if (matchSymbol("/")) {
                    let result = xpathParseStepHead(tokens, index)
                    let step = result.step
                    index = result.nextIndex
                    while (matchSymbol("[")) {
                        let predicate = parseExpression(0)
                        step.addPredicate(predicate)
                        expectSymbol("]")
                    }
                    steps.add(step)
                } else if (matchSymbol("//")) {
                    let step = XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode)
                    steps.add(step)
                    let result = xpathParseStepHead(tokens, index)
                    let step2 = result.step
                    index = result.nextIndex
                    while (matchSymbol("[")) {
                        let predicate = parseExpression(0)
                        step2.addPredicate(predicate)
                        expectSymbol("]")
                    }
                    steps.add(step2)
                } else {
                    break
                }
            }
            return XPathExpression.LocationPath(absolute, steps.toArray())
        }

        func parsePrimary(): XPathExpression {
            let token = currentToken()
            if (token.tokenType == XPathTokenType.StringLiteral) {
                advance()
                return XPathExpression.Literal(token.text)
            }
            if (token.tokenType == XPathTokenType.NumberLiteral) {
                advance()
                return XPathExpression.Number(Float64.parse(token.text))
            }
            if (token.tokenType == XPathTokenType.Symbol && token.text == "$") {
                advance()
                let nameToken = currentToken()
                if (nameToken.tokenType != XPathTokenType.Name) {
                    throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
                }
                advance()
                return XPathExpression.Variable(nameToken.text)
            }
            if (token.tokenType == XPathTokenType.Symbol && token.text == "(") {
                advance()
                let expr = parseExpression(0)
                expectSymbol(")")
                return expr
            }
            if (token.tokenType == XPathTokenType.Symbol && token.text == "-") {
                advance()
                let operand = parseExpression(8)
                return XPathExpression.UnaryMinus(operand)
            }
            if (token.tokenType == XPathTokenType.Symbol && (token.text == "/" || token.text == "//" || token.text == "@" || token.text == "." || token.text == ".." || token.text == "*")) {
                return parseLocationPath()
            }
            if (token.tokenType == XPathTokenType.Name) {
                let isNodeTest = token.text == "node" || token.text == "text" || token.text == "comment" ||
                    token.text == "processing-instruction"
                if (!isNodeTest && index + 1 < tokens.size && tokens[index + 1].tokenType == XPathTokenType.Symbol &&
                    tokens[index + 1].text == "(") {
                    let functionName = token.text
                    advance()
                    advance()
                    var args = ArrayList<XPathExpression>()
                    if (!matchSymbol(")")) {
                        while (true) {
                            let arg = parseExpression(0)
                            args.add(arg)
                            if (matchSymbol(")")) {
                                break
                            }
                            expectSymbol(",")
                        }
                    }
                    return XPathExpression.FunctionCall(functionName, args.toArray())
                }
                return parseLocationPath()
            }
            throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
        }

        var left = parsePrimary()
        while (true) {
            if (currentToken().tokenType == XPathTokenType.Symbol && currentToken().text == "[") {
                advance()
                var predicates = ArrayList<XPathExpression>()
                while (true) {
                    let predicate = parseExpression(0)
                    predicates.add(predicate)
                    if (matchSymbol("]")) {
                        break
                    }
                    expectSymbol("]")
                }
                left = XPathExpression.Filter(left, predicates.toArray())
                continue
            }
            if (currentToken().tokenType == XPathTokenType.Symbol && (currentToken().text == "/" || currentToken().text == "//")) {
                if (matchSymbol("/")) {
                    var steps = ArrayList<XPathStep>()
                    let result = xpathParseStepHead(tokens, index)
                    let step = result.step
                    index = result.nextIndex
                    while (matchSymbol("[")) {
                        let predicate = parseExpression(0)
                        step.addPredicate(predicate)
                        expectSymbol("]")
                    }
                    steps.add(step)
                    while (true) {
                        if (matchSymbol("/")) {
                            let result2 = xpathParseStepHead(tokens, index)
                            let step2 = result2.step
                            index = result2.nextIndex
                            while (matchSymbol("[")) {
                                let predicate = parseExpression(0)
                                step2.addPredicate(predicate)
                                expectSymbol("]")
                            }
                            steps.add(step2)
                        } else if (matchSymbol("//")) {
                            let step3 = XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode)
                            steps.add(step3)
                            let result3 = xpathParseStepHead(tokens, index)
                            let step4 = result3.step
                            index = result3.nextIndex
                            while (matchSymbol("[")) {
                                let predicate = parseExpression(0)
                                step4.addPredicate(predicate)
                                expectSymbol("]")
                            }
                            steps.add(step4)
                        } else {
                            break
                        }
                    }
                    let right = XPathExpression.LocationPath(false, steps.toArray())
                    left = XPathExpression.Path(left, right)
                    continue
                } else if (matchSymbol("//")) {
                    var steps = ArrayList<XPathStep>()
                    let step = XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode)
                    steps.add(step)
                    let result = xpathParseStepHead(tokens, index)
                    let step2 = result.step
                    index = result.nextIndex
                    while (matchSymbol("[")) {
                        let predicate = parseExpression(0)
                        step2.addPredicate(predicate)
                        expectSymbol("]")
                    }
                    steps.add(step2)
                    while (true) {
                        if (matchSymbol("/")) {
                            let result2 = xpathParseStepHead(tokens, index)
                            let step3 = result2.step
                            index = result2.nextIndex
                            while (matchSymbol("[")) {
                                let predicate = parseExpression(0)
                                step3.addPredicate(predicate)
                                expectSymbol("]")
                            }
                            steps.add(step3)
                        } else if (matchSymbol("//")) {
                            let step4 = XPathStep(XPathAxis.DescendantOrSelf, XPathNodeTest.AnyNode)
                            steps.add(step4)
                            let result3 = xpathParseStepHead(tokens, index)
                            let step5 = result3.step
                            index = result3.nextIndex
                            while (matchSymbol("[")) {
                                let predicate = parseExpression(0)
                                step5.addPredicate(predicate)
                                expectSymbol("]")
                            }
                            steps.add(step5)
                        } else {
                            break
                        }
                    }
                    let right = XPathExpression.LocationPath(false, steps.toArray())
                    left = XPathExpression.Path(left, right)
                    continue
                }
            }
            let precedence = getPrecedence(currentToken())
            if (precedence < 0 || precedence < minPrecedence) {
                break
            }
            let opToken = currentToken()
            if (opToken.tokenType == XPathTokenType.Symbol && opToken.text == "|") {
                advance()
                let right = parseExpression(precedence + 1)
                left = XPathExpression.Union(left, right)
            } else {
                advance()
                let binOp = getBinaryOperator(opToken.text)
                let right = parseExpression(precedence + 1)
                left = XPathExpression.Binary(binOp, left, right)
            }
        }
        return left
    }

    let result = parseExpression(0)
    if (currentToken().tokenType != XPathTokenType.End) {
        throw IllegalArgumentException("Invalid XPath expression at offset ${currentToken().offset}.")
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
