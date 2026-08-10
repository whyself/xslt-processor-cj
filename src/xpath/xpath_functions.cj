package xslt_processor.xpath

import std.collection.*
import std.math.*; import std.regex.*
import xslt_processor.xml.*

/**
 * 执行依赖 XML 节点或 ExprContext 的 XPath/XSLT 函数。
 *
 * 这里集中处理当前位置、节点名称、文档 ID、语言、current() 和 key()。
 * 字符串与普通数值算法放在后面的独立模块中。
 */



public func xpathCallContextFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    match (name) {
        case "position" =>
            if (arguments.size != 0) {
                throw IllegalArgumentException("Invalid arguments for XPath function position.")
            }
            NumberValue(Float64(context.xpathPosition()))
        case "last" =>
            if (arguments.size != 0) {
                throw IllegalArgumentException("Invalid arguments for XPath function last.")
            }
            NumberValue(Float64(context.size()))
        case "count" =>
            if (arguments.size != 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function count.")
            }
            match (arguments[0]) {
                case NodeSetValue(nodes) => NumberValue(Float64(nodes.size))
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function count.")
            }
        case "id" =>
            if (arguments.size != 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function id.")
            }
            let ids = ArrayList<String>()
            match (arguments[0]) {
                case NodeSetValue(nodes) =>
                    for (node in nodes) {
                        let value = NodeSetValue([node]).stringValue()
                        let parts = Regex("[ \\t\\r\\n]+").split(value)
                        for (part in parts) {
                            if (!part.isEmpty()) {
                                ids.add(part)
                            }
                        }
                    }
                case StringValue(value) =>
                    let parts = Regex("[ \\t\\r\\n]+").split(value)
                    for (part in parts) {
                        if (!part.isEmpty()) {
                            ids.add(part)
                        }
                    }
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function id.")
            }
            let result = ArrayList<XmlNode>()
            let seen = HashSet<Int64>()
            for (id in ids) {
                match (context.root) {
                    case Some(root) =>
                        let node = root.getElementById(id)
                        match (node) {
                            case Some(n) =>
                                if (!seen.contains(n.id)) {
                                    seen.add(n.id)
                                    result.add(n)
                                }
                            case None => ()
                        }
                    case None => ()
                }
            }
            NodeSetValue(result.toArray())
        case "local-name" =>
            if (arguments.size > 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function local-name.")
            }
            var node: ?XmlNode = None
            if (arguments.size == 0) {
                node = context.currentNode()
            } else {
                match (arguments[0]) {
                    case NodeSetValue(nodes) =>
                        if (nodes.isEmpty()) {
                            return StringValue("")
                        }
                        node = Some(nodes[0])
                    case _ => throw IllegalArgumentException("Invalid arguments for XPath function local-name.")
                }
            }
            match (node) {
                case Some(n) => StringValue(n.localName)
                case None => StringValue("")
            }
        case "name" =>
            if (arguments.size > 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function name.")
            }
            var node: ?XmlNode = None
            if (arguments.size == 0) {
                node = context.currentNode()
            } else {
                match (arguments[0]) {
                    case NodeSetValue(nodes) =>
                        if (nodes.isEmpty()) {
                            return StringValue("")
                        }
                        node = Some(nodes[0])
                    case _ => throw IllegalArgumentException("Invalid arguments for XPath function name.")
                }
            }
            match (node) {
                case Some(n) => StringValue(n.nodeName)
                case None => StringValue("")
            }
        case "namespace-uri" =>
            if (arguments.size > 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function namespace-uri.")
            }
            var node: ?XmlNode = None
            if (arguments.size == 0) {
                node = context.currentNode()
            } else {
                match (arguments[0]) {
                    case NodeSetValue(nodes) =>
                        if (nodes.isEmpty()) {
                            return StringValue("")
                        }
                        node = Some(nodes[0])
                    case _ => throw IllegalArgumentException("Invalid arguments for XPath function namespace-uri.")
                }
            }
            match (node) {
                case Some(n) =>
                    match (n.namespaceUri) {
                        case Some(uri) => StringValue(uri)
                        case None => StringValue("")
                    }
                case None => StringValue("")
            }
        case "generate-id" =>
            if (arguments.size > 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function generate-id.")
            }
            var node: ?XmlNode = None
            if (arguments.size == 0) {
                node = context.currentNode()
            } else {
                match (arguments[0]) {
                    case NodeSetValue(nodes) =>
                        if (nodes.isEmpty()) {
                            return StringValue("")
                        }
                        node = Some(nodes[0])
                    case _ => throw IllegalArgumentException("Invalid arguments for XPath function generate-id.")
                }
            }
            match (node) {
                case Some(n) => StringValue("N${n.id}")
                case None => StringValue("")
            }
        case "current" =>
            if (arguments.size != 0) {
                throw IllegalArgumentException("Invalid arguments for XPath function current.")
            }
            match (context.initialCurrentNode) {
                case Some(node) => NodeSetValue([node])
                case None => NodeSetValue([])
            }
        case "key" =>
            if (arguments.size != 2) {
                throw IllegalArgumentException("Invalid arguments for XPath function key.")
            }
            let keyName = arguments[0].stringValue()
            var value = ""
            match (arguments[1]) {
                case NodeSetValue(nodes) =>
                    let values = ArrayList<String>()
                    for (node in nodes) {
                        values.add(node.nodeValue)
                    }
                    let sb = StringBuilder()
                    for (i in 0..values.size) {
                        if (i > 0) {
                            sb.append(" ")
                        }
                        sb.append(values[i])
                    }
                    value = sb.toString()
                case _ => value = arguments[1].stringValue()
            }
            let result = context.lookupKey(keyName, value)
            let seen = HashSet<Int64>()
            let unique = ArrayList<XmlNode>()
            for (node in result) {
                if (!seen.contains(node.id)) {
                    seen.add(node.id)
                    unique.add(node)
                }
            }
            NodeSetValue(unique.toArray())
        case "lang" =>
            if (arguments.size != 1) {
                throw IllegalArgumentException("Invalid arguments for XPath function lang.")
            }
            let code = arguments[0].stringValue().toAsciiLower()
            var node = context.currentNode()
            var result = false
            while (true) {
                match (node) {
                    case Some(n) =>
                        var found = false
                        for (attr in n.attributes) {
                            if (attr.nodeName == "xml:lang") {
                                let langValue = attr.nodeValue.toAsciiLower()
                                if (langValue == code || langValue.startsWith("${code}-")) {
                                    result = true
                                }
                                found = true
                            }
                        }
                        if (found) {
                            break
                        }
                        node = n.parentNode
                    case None => break
                }
            }
            BooleanValue(result)
        case _ =>
            throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}

/**
 * 执行 XPath 字符串函数。
 *
 * 所有位置和长度都按 Rune 计算，不能把 UTF-8 字节位置当成字符位置。
 */


public func xpathCallStringFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (name == "string") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function string.")
        }
        let str: String
        if (arguments.size == 0) {
            match (context.currentNode()) {
                case Some(node) => str = NodeSetValue([node]).stringValue()
                case None => str = ""
            }
        } else {
            str = arguments[0].stringValue()
        }
        return StringValue(str)
    } else if (name == "concat") {
        if (arguments.size < 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function concat.")
        }
        let builder = StringBuilder()
        for (arg in arguments) {
            builder.append(arg.stringValue())
        }
        return StringValue(builder.toString())
    } else if (name == "starts-with") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function starts-with.")
        }
        let text = arguments[0].stringValue()
        let prefix = arguments[1].stringValue()
        let result = text.startsWith(prefix)
        return BooleanValue(result)
    } else if (name == "contains") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function contains.")
        }
        let text = arguments[0].stringValue()
        let part = arguments[1].stringValue()
        let result = text.contains(part)
        return BooleanValue(result)
    } else if (name == "substring-before") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function substring-before.")
        }
        let text = arguments[0].stringValue()
        let part = arguments[1].stringValue()
        let textRunes = text.toRuneArray()
        let partRunes = part.toRuneArray()
        if (partRunes.size == 0) {
            return StringValue("")
        }
        var foundPos = -1
        for (i in 0..textRunes.size) {
            if (i + partRunes.size > textRunes.size) {
                break
            }
            var equal = true
            for (j in 0..partRunes.size) {
                if (textRunes[i + j] != partRunes[j]) {
                    equal = false
                    break
                }
            }
            if (equal) {
                foundPos = i
                break
            }
        }
        if (foundPos == -1) {
            return StringValue("")
        }
        let builder = StringBuilder()
        for (i in 0..foundPos) {
            builder.append(textRunes[i])
        }
        return StringValue(builder.toString())
    } else if (name == "substring-after") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function substring-after.")
        }
        let text = arguments[0].stringValue()
        let part = arguments[1].stringValue()
        let textRunes = text.toRuneArray()
        let partRunes = part.toRuneArray()
        if (partRunes.size == 0) {
            return StringValue("")
        }
        var foundPos = -1
        for (i in 0..textRunes.size) {
            if (i + partRunes.size > textRunes.size) {
                break
            }
            var equal = true
            for (j in 0..partRunes.size) {
                if (textRunes[i + j] != partRunes[j]) {
                    equal = false
                    break
                }
            }
            if (equal) {
                foundPos = i
                break
            }
        }
        if (foundPos == -1) {
            return StringValue("")
        }
        let startIdx = foundPos + partRunes.size
        let builder = StringBuilder()
        for (i in startIdx..textRunes.size) {
            builder.append(textRunes[i])
        }
        return StringValue(builder.toString())
    } else if (name == "substring") {
        if (arguments.size < 2 || arguments.size > 3) {
            throw IllegalArgumentException("Invalid arguments for XPath function substring.")
        }
        let text = arguments[0].stringValue()
        let startRaw = arguments[1].numberValue()
        let hasLength = arguments.size == 3
        let lengthRaw = if (hasLength) {
            arguments[2].numberValue()
        } else {
            Float64(0.0)
        }
        if (startRaw.isNaN() || (hasLength && lengthRaw.isNaN())) {
            return StringValue("")
        }
        let round = { val: Float64 =>
            if (val.isInf()) {
                return val
            }
            let adj = val + 0.5
            let intPart = Int64(adj)
            if (adj >= 0.0) {
                Float64(intPart)
            } else if (adj == Float64(intPart)) {
                Float64(intPart)
            } else {
                Float64(intPart - 1)
            }
        }
        var start = round(startRaw)
        var length = if (hasLength) {
            round(lengthRaw)
        } else {
            Float64(-1.0)
        }
        let runes = text.toRuneArray()
        let total = runes.size
        if (start < 1.0) {
            let adjust = 1.0 - start
            if (length >= 0.0) {
                length = length - adjust
                if (length < 0.0) {
                    return StringValue("")
                }
            }
            start = 1.0
        }
        if (start > Float64(total + 1)) {
            return StringValue("")
        }
        if (start.isInf()) {
            return StringValue("")
        }
        var startIdx = Int64(start) - 1
        var endIdx: Int64
        if (hasLength) {
            if (length < 0.0) {
                return StringValue("")
            }
            if (length.isInf()) {
                endIdx = total
            } else {
                let len = Int64(length)
                endIdx = startIdx + len
                if (endIdx > total) {
                    endIdx = total
                }
            }
        } else {
            endIdx = total
        }
        if (startIdx >= total) {
            return StringValue("")
        }
        let builder = StringBuilder()
        for (i in startIdx..endIdx) {
            builder.append(runes[i])
        }
        return StringValue(builder.toString())
    } else if (name == "string-length") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function string-length.")
        }
        var str: String
        if (arguments.size == 0) {
            match (context.currentNode()) {
                case Some(node) => str = NodeSetValue([node]).stringValue()
                case None => str = ""
            }
        } else {
            str = arguments[0].stringValue()
        }
        let runes = str.toRuneArray()
        let count = runes.size
        return NumberValue(Float64(count))
    } else if (name == "normalize-space") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function normalize-space.")
        }
        var str: String
        if (arguments.size == 0) {
            match (context.currentNode()) {
                case Some(node) => str = NodeSetValue([node]).stringValue()
                case None => str = ""
            }
        } else {
            str = arguments[0].stringValue()
        }
        let runes = str.toRuneArray()
        let builder = StringBuilder()
        var foundNonSpace = false
        var needSpace = false
        for (r in runes) {
            let isWhite = (r == r' ' || r == r'\t' || r == r'\n' || r == r'\r')
            if (!foundNonSpace) {
                if (!isWhite) {
                    foundNonSpace = true
                    builder.append(r)
                }
            } else {
                if (isWhite) {
                    needSpace = true
                } else {
                    if (needSpace) {
                        builder.append(r' ')
                        needSpace = false
                    }
                    builder.append(r)
                }
            }
        }
        return StringValue(builder.toString())
    } else if (name == "translate") {
        if (arguments.size != 3) {
            throw IllegalArgumentException("Invalid arguments for XPath function translate.")
        }
        let text = arguments[0].stringValue()
        let from = arguments[1].stringValue()
        let to = arguments[2].stringValue()
        let textRunes = text.toRuneArray()
        let fromRunes = from.toRuneArray()
        let toRunes = to.toRuneArray()
        let builder = StringBuilder()
        for (r in textRunes) {
            var pos = -1
            for (i in 0..fromRunes.size) {
                if (fromRunes[i] == r) {
                    pos = i
                    break
                }
            }
            if (pos == -1) {
                builder.append(r)
            } else {
                if (pos < toRunes.size) {
                    builder.append(toRunes[pos])
                }
            }
        }
        return StringValue(builder.toString())
    } else {
        throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}

/**
 * 执行 XPath 布尔函数和普通数字函数。
 */


public func xpathCallScalarFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (name == "boolean") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function boolean.")
        }
        return match (arguments[0]) {
            case BooleanValue(b) => BooleanValue(b)
            case NumberValue(n) => BooleanValue(n != 0.0 && !n.isNaN())
            case StringValue(s) => BooleanValue(!s.isEmpty())
            case NodeSetValue(nodes) => BooleanValue(nodes.size > 0)
        }
    } else if (name == "not") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function not.")
        }
        return match (arguments[0]) {
            case BooleanValue(b) => BooleanValue(!b)
            case NumberValue(n) => BooleanValue(n == 0.0 || n.isNaN())
            case StringValue(s) => BooleanValue(s.isEmpty())
            case NodeSetValue(nodes) => BooleanValue(nodes.size == 0)
        }
    } else if (name == "true") {
        if (arguments.size != 0) {
            throw IllegalArgumentException("Invalid arguments for XPath function true.")
        }
        return BooleanValue(true)
    } else if (name == "false") {
        if (arguments.size != 0) {
            throw IllegalArgumentException("Invalid arguments for XPath function false.")
        }
        return BooleanValue(false)
    } else if (name == "number") {
        if (arguments.size == 0) {
            let nodeOpt = context.currentNode()
            match (nodeOpt) {
                case Some(node) =>
                    let ns = NodeSetValue([node])
                    return NumberValue(ns.numberValue())
                case None =>
                    return NumberValue(Float64.NaN)
            }
        } else if (arguments.size == 1) {
            return NumberValue(arguments[0].numberValue())
        } else {
            throw IllegalArgumentException("Invalid arguments for XPath function number.")
        }
    } else if (name == "sum") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function sum.")
        }
        return match (arguments[0]) {
            case NodeSetValue(nodes) =>
                var sum = 0.0
                for (node in nodes) {
                    let ns = NodeSetValue([node])
                    sum += ns.numberValue()
                }
                NumberValue(sum)
            case _ =>
                throw IllegalArgumentException("Invalid arguments for XPath function sum.")
        }
    } else if (name == "floor") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function floor.")
        }
        let num = arguments[0].numberValue()
        return NumberValue(floor(num))
    } else if (name == "ceiling") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ceiling.")
        }
        let num = arguments[0].numberValue()
        return NumberValue(ceil(num))
    } else if (name == "round") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function round.")
        }
        let num = arguments[0].numberValue()
        if (num.isNaN() || num.isInf()) {
            return NumberValue(num)
        } else {
            return NumberValue(floor(num + 0.5))
        }
    } else {
        throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}

/** 使用 XPath 上下文中的有效默认 decimal-format 执行 format-number()。 */
public func xpathFormatNumber(number: Float64, pattern: String, settings: XPathDecimalFormatSettings): String {
    if (number.isNaN()) {
        return settings.nan
    }
    if (number.isInf()) {
        if (number > 0.0) {
            return "Infinity"
        } else {
            return "-Infinity"
        }
    }
    let patternRunes = pattern.toRuneArray()
    if (patternRunes.size == 0) {
        throw IllegalArgumentException("Invalid format-number pattern.")
    }
    var positivePattern = ""
    var negativePattern = ""
    var hasNegativePattern = false
    var patternStart = 0
    var i = 0
    while (i < patternRunes.size) {
        if (patternRunes[i] == r';') {
            var sb = StringBuilder()
            var j = patternStart
            while (j < i) {
                sb.append(patternRunes[j])
                j++
            }
            positivePattern = sb.toString()
            patternStart = i + 1
            hasNegativePattern = true
            break
        }
        i++
    }
    if (hasNegativePattern) {
        var sb = StringBuilder()
        var j = patternStart
        while (j < patternRunes.size) {
            sb.append(patternRunes[j])
            j++
        }
        negativePattern = sb.toString()
    } else {
        var sb = StringBuilder()
        var j = 0
        while (j < patternRunes.size) {
            sb.append(patternRunes[j])
            j++
        }
        positivePattern = sb.toString()
    }
    var activePattern = positivePattern
    var isNegative = false
    if (number < 0.0) {
        isNegative = true
        if (hasNegativePattern) {
            activePattern = negativePattern
        }
    }
    var absNumber = number
    if (isNegative) {
        absNumber = -number
    }
    var multiplier = 1.0
    var activeRunes = activePattern.toRuneArray()
    i = 0
    while (i < activeRunes.size) {
        if (activeRunes[i] == r'%') {
            multiplier = 100.0
        } else if (activeRunes[i] == r'‰') {
            multiplier = 1000.0
        }
        i++
    }
    absNumber = absNumber * multiplier
    var prefix = ""
    var suffix = ""
    var digitStart = -1
    var digitEnd = -1
    i = 0
    while (i < activeRunes.size) {
        if (activeRunes[i] == r'0' || activeRunes[i] == r'#') {
            digitStart = i
            break
        }
        i++
    }
    if (digitStart == -1) {
        throw IllegalArgumentException("Invalid format-number pattern.")
    }
    i = activeRunes.size - 1
    while (i >= 0) {
        if (activeRunes[i] == r'0' || activeRunes[i] == r'#') {
            digitEnd = i
            break
        }
        i--
    }
    var prefixSb = StringBuilder()
    i = 0
    while (i < digitStart) {
        prefixSb.append(activeRunes[i])
        i++
    }
    prefix = prefixSb.toString()
    var suffixSb = StringBuilder()
    i = digitEnd + 1
    while (i < activeRunes.size) {
        suffixSb.append(activeRunes[i])
        i++
    }
    suffix = suffixSb.toString()
    var intPattern = ""
    var fracPattern = ""
    var dotIndex = -1
    i = digitStart
    while (i <= digitEnd) {
        if (activeRunes[i] == r'.') {
            dotIndex = i
            break
        }
        i++
    }
    if (dotIndex == -1) {
        var intSb = StringBuilder()
        i = digitStart
        while (i <= digitEnd) {
            intSb.append(activeRunes[i])
            i++
        }
        intPattern = intSb.toString()
    } else {
        var intSb = StringBuilder()
        i = digitStart
        while (i < dotIndex) {
            intSb.append(activeRunes[i])
            i++
        }
        intPattern = intSb.toString()
        var fracSb = StringBuilder()
        i = dotIndex + 1
        while (i <= digitEnd) {
            fracSb.append(activeRunes[i])
            i++
        }
        fracPattern = fracSb.toString()
    }
    var minIntDigits = 0
    var maxIntDigits = 0
    var hasGrouping = false
    var intRunes = intPattern.toRuneArray()
    i = 0
    while (i < intRunes.size) {
        if (intRunes[i] == r'0') {
            minIntDigits++
            maxIntDigits++
        } else if (intRunes[i] == r'#') {
            maxIntDigits++
        } else if (intRunes[i] == r',') {
            hasGrouping = true
        }
        i++
    }
    var minFracDigits = 0
    var maxFracDigits = 0
    var fracRunes = fracPattern.toRuneArray()
    i = 0
    while (i < fracRunes.size) {
        if (fracRunes[i] == r'0') {
            minFracDigits++
            maxFracDigits++
        } else if (fracRunes[i] == r'#') {
            maxFracDigits++
        }
        i++
    }
    var scaled = absNumber
    var power = 1.0
    i = 0
    while (i < maxFracDigits) {
        power = power * 10.0
        i++
    }
    scaled = scaled * power
    var rounded = Int64(scaled + 0.5)
    var intPart = rounded / Int64(power)
    var fracPart = rounded % Int64(power)
    var intDigits = Array<Int64>(1, repeat: 0)
    var temp = intPart
    if (temp == 0) {
        intDigits[0] = 0
    } else {
        var idx = 0
        while (temp > 0) {
            if (idx >= intDigits.size) {
                var newArr = Array<Int64>(intDigits.size + 1, repeat: 0)
                var k = 0
                while (k < intDigits.size) {
                    newArr[k] = intDigits[k]
                    k++
                }
                intDigits = newArr
            }
            intDigits[idx] = temp % 10
            temp = temp / 10
            idx++
        }
    }
    var intStr = ""
    var intSb = StringBuilder()
    var digitRunes = [r'0', r'1', r'2', r'3', r'4', r'5', r'6', r'7', r'8', r'9']
    var actualIntDigits = intDigits.size
    if (actualIntDigits < minIntDigits) {
        i = 0
        while (i < minIntDigits - actualIntDigits) {
            intSb.append(digitRunes[0])
            i++
        }
    }
    i = intDigits.size - 1
    while (i >= 0) {
        intSb.append(digitRunes[Int64(intDigits[i])])
        i--
    }
    intStr = intSb.toString()
    if (hasGrouping) {
        var groupedSb = StringBuilder()
        var intStrRunes = intStr.toRuneArray()
        var count = 0
        i = intStrRunes.size - 1
        while (i >= 0) {
            groupedSb.append(intStrRunes[i])
            count++
            if (count % 3 == 0 && i > 0) {
                groupedSb.append(settings.groupingSeparator.toRuneArray()[0])
            }
            i--
        }
        var reversed = groupedSb.toString().toRuneArray()
        var finalSb = StringBuilder()
        i = reversed.size - 1
        while (i >= 0) {
            finalSb.append(reversed[i])
            i--
        }
        intStr = finalSb.toString()
    }
    var result = ""
    var resultSb = StringBuilder()
    if (isNegative && !hasNegativePattern) {
        resultSb.append(r'-')
    }
    resultSb.append(prefix)
    resultSb.append(intStr)
    if (maxFracDigits > 0) {
        resultSb.append(settings.decimalSeparator)
        var fracSb = StringBuilder()
        var fracStr = ""
        var fracDigits = Array<Int64>(1, repeat: 0)
        temp = fracPart
        if (temp == 0) {
            fracDigits[0] = 0
        } else {
            var idx = 0
            while (temp > 0) {
                if (idx >= fracDigits.size) {
                    var newArr = Array<Int64>(fracDigits.size + 1, repeat: 0)
                    var k = 0
                    while (k < fracDigits.size) {
                        newArr[k] = fracDigits[k]
                        k++
                    }
                    fracDigits = newArr
                }
                fracDigits[idx] = temp % 10
                temp = temp / 10
                idx++
            }
        }
        var actualFracDigits = fracDigits.size
        if (actualFracDigits < minFracDigits) {
            i = 0
            while (i < minFracDigits - actualFracDigits) {
                fracSb.append(digitRunes[0])
                i++
            }
        }
        i = fracDigits.size - 1
        while (i >= 0) {
            fracSb.append(digitRunes[Int64(fracDigits[i])])
            i--
        }
        fracStr = fracSb.toString()
        var fracStrRunes = fracStr.toRuneArray()
        var fracLen = fracStrRunes.size
        if (fracLen < maxFracDigits) {
            i = 0
            while (i < maxFracDigits - fracLen) {
                resultSb.append(digitRunes[0])
                i++
            }
        }
        i = 0
        while (i < fracStrRunes.size) {
            resultSb.append(fracStrRunes[i])
            i++
        }
    }
    resultSb.append(suffix)
    result = resultSb.toString()
    return result
}


/**
 * XPath 函数统一入口。
 *
 * Evaluator 只调用这里；本函数按名称把调用转发到对应功能模块。
 */
public func callXPathFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    match (name) {
        case "position" | "last" | "count" | "id" | "local-name" | "name" | "namespace-uri" | "generate-id" | "current" | "key" | "lang" =>
            return xpathCallContextFunction(name, arguments, context)
        case "string" | "concat" | "starts-with" | "contains" | "substring-before" | "substring-after" | "substring" | "string-length" | "normalize-space" | "translate" =>
            return xpathCallStringFunction(name, arguments, context)
        case "boolean" | "not" | "true" | "false" | "number" | "sum" | "floor" | "ceiling" | "round" =>
            return xpathCallScalarFunction(name, arguments, context)
        case "ends-with" | "matches" | "upper-case" | "lower-case" | "replace" | "xml-to-json" | "ext-cardinal" | "ext-if" | "ext-join" =>
            return xpathCallExtensionFunction(name, arguments, context)
        case "format-number" =>
            if (arguments.size < 2 || arguments.size > 3) {
                throw IllegalArgumentException("Invalid arguments for XPath function format-number.")
            }
            if (arguments.size == 3) {
                let third = arguments[2].stringValue()
                if (third != "") {
                    throw IllegalArgumentException("Unknown XPath decimal format: ${third}.")
                }
            }
            let result = xpathFormatNumber(arguments[0].numberValue(), arguments[1].stringValue(), context.decimalFormatSettings)
            return StringValue(result)
        case _ =>
            throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}
