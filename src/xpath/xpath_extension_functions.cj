package xslt_processor.xpath

import std.collection.*
import std.regex.*
import std.unicode.*
import xslt_processor.xml.*
/** 执行 ends-with() 与 matches()。 */
public func xpathCallRegexFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue { // cjlint-ignore !G.FUN.02 shared dispatcher signature
    if (name == "ends-with") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function " + name + ".")
        }
        return XPathValue.BooleanValue(arguments[0].stringValue().endsWith(arguments[1].stringValue()))
    } else if (name == "matches") {
        if (arguments.size < 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function " + name + ".")
        }
        let input = arguments[0].stringValue()
        let pattern = arguments[1].stringValue()
        var flagsList = ArrayList<RegexFlag>()
        if (arguments.size >= 3) {
            let flagsStr = arguments[2].stringValue()
            var idx: Int64 = 0
            while (idx < flagsStr.size) {
                let c = flagsStr[idx]
                if (c == 0x69) {
                    flagsList.add(RegexFlag.IgnoreCase)
                } else if (c == 0x6D) {
                    flagsList.add(RegexFlag.MultiLine)
                } else {
                    throw IllegalArgumentException("Invalid regular expression syntax: " + flagsStr)
                }
                idx++
            }
        }
        let flags = flagsList.toArray()
        let matched = try {
            let regex = Regex(pattern, flags)
            let found = regex.find(input)
            found.isSome()
        } catch (e: RegexException) {
            throw IllegalArgumentException("Invalid matches argument: " + pattern)
        }
        return XPathValue.BooleanValue(matched)
    } else {
        throw IllegalArgumentException("Unknown XPath function: " + name + ".")
    }
}

/** 执行 XSLT 2.0 字符串函数。 */
public func xpathCallXslt20StringFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (context.xsltVersion != "2.0" && context.xsltVersion != "3.0") {
        throw IllegalArgumentException("XPath function ${name} requires XSLT 2.0 or 3.0.")
    }
    if (name == "upper-case") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        return XPathValue.StringValue(arguments[0].stringValue().toUpper())
    } else if (name == "lower-case") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        return XPathValue.StringValue(arguments[0].stringValue().toLower())
    } else if (name == "replace") {
        if (arguments.size != 3) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        let regex = Regex(arguments[1].stringValue())
        let result = regex.replaceAll(arguments[0].stringValue(), arguments[2].stringValue())
        return XPathValue.StringValue(result)
    } else {
        throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}

/** 执行 JSON 与非标准序列辅助函数。 */
public func xpathCallSequenceExtensionFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (name == "xml-to-json") {
        let argc = arguments.size
        if (argc == 0) {
            return XPathValue.StringValue("\"null\"")
        } else if (argc == 1) {
            let input = match (context.currentNode()) {
                case Some(node) => XPathValue.NodeSetValue([node]).stringValue()
                case None => ""
            }
            let runes = input.toRuneArray()
            let sb = StringBuilder()
            for (r in runes) {
                if (r == Rune(0x22)) {
                    sb.append("\\\"")
                } else if (r == Rune(0x5C)) {
                    sb.append("\\\\")
                } else if (r == Rune(0x08)) {
                    sb.append("\\b")
                } else if (r == Rune(0x0C)) {
                    sb.append("\\f")
                } else if (r == Rune(0x0A)) {
                    sb.append("\\n")
                } else if (r == Rune(0x0D)) {
                    sb.append("\\r")
                } else if (r == Rune(0x09)) {
                    sb.append("\\t")
                } else {
                    sb.append(r)
                }
            }
            let escaped = sb.toString()
            return XPathValue.StringValue("\"" + escaped + "\"")
        } else {
            throw IllegalArgumentException("Invalid arguments for XPath function xml-to-json.")
        }
    } else if (name == "ext-cardinal") {
        if (arguments.size < 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ext-cardinal.")
        }
        let count = arguments[0].numberValue()
        match (context.currentNode()) {
            case Some(_) =>
                let nodes = ArrayList<XmlNode>()
                var index: Int64 = 0
                while (Float64(index) < count) {
                    match (context.currentNode()) {
                        case Some(node) => nodes.add(node)
                        case None => ()
                    }
                    index++
                }
                XPathValue.NodeSetValue(nodes.toArray())
            case None => XPathValue.NodeSetValue([])
        }
    } else if (name == "ext-if") {
        if (arguments.size != 3) {
            throw IllegalArgumentException("Invalid arguments for XPath function ext-if.")
        }
        if (arguments[0].booleanValue()) {
            arguments[1]
        } else {
            arguments[2]
        }
    } else if (name == "ext-join") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function ext-join.")
        }
        let nodes = arguments[0].nodeSetValue()
        let delimiter = arguments[1].stringValue()
        let sb = StringBuilder()
        var first = true
        for (node in nodes) {
            let nodeStr = XPathValue.NodeSetValue([node]).stringValue()
            if (first) {
                sb.append(nodeStr)
                first = false
            } else {
                sb.append(delimiter)
                sb.append(nodeStr)
            }
        }
        XPathValue.StringValue(sb.toString())
    } else {
        throw IllegalArgumentException("Unknown XPath function: " + name + ".")
    }
}

/** 按函数名分派扩展函数。 */
func xpathCallExtensionFunction(
    name: String,
    arguments: Array<XPathValue>,
    context: ExprContext
): XPathValue {
    if (name == "ends-with" || name == "matches") {
        xpathCallRegexFunction(name, arguments, context)
    } else if (name == "upper-case" || name == "lower-case" || name == "replace") {
        xpathCallXslt20StringFunction(name, arguments, context)
    } else if (name == "xml-to-json" || name == "ext-cardinal" || name == "ext-if" || name == "ext-join") {
        xpathCallSequenceExtensionFunction(name, arguments, context)
    } else {
        throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}
