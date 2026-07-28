package xslt_processor.xpath

import std.collection.*
import std.math.*
import std.regex.*
import xslt_processor.xml.*
/**
 * 执行依赖 XML 节点或 ExprContext 的 XPath/XSLT 函数。
 *
 * 这里集中处理当前位置、节点名称、文档 ID、语言、current() 和 key()。
 * 字符串与普通数值算法放在后面的独立模块中。
 */
public func xpathCallContextFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (name == "position") {
        if (arguments.size != 0) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        return XPathValue.NumberValue(Float64(context.xpathPosition()))
    } else if (name == "last") {
        if (arguments.size != 0) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        return XPathValue.NumberValue(Float64(context.size()))
    } else if (name == "count") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        match (arguments[0]) {
            case XPathValue.NodeSetValue(nodes) => return XPathValue.NumberValue(Float64(nodes.size))
            case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
    } else if (name == "id") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var idStrings = ArrayList<String>()
        match (arguments[0]) {
            case XPathValue.StringValue(value) =>
                let parts = Regex("[ \\t\\r\\n]+").split(value)
                for (p in parts) {
                    if (!p.isEmpty()) {
                        idStrings.add(p)
                    }
                }
            case XPathValue.NodeSetValue(nodes) => for (node in nodes) {
                let singleNodeSet = XPathValue.NodeSetValue([node])
                let str = singleNodeSet.stringValue()
                let parts = Regex("[ \\t\\r\\n]+").split(str)
                for (p in parts) {
                    if (!p.isEmpty()) {
                        idStrings.add(p)
                    }
                }
            }
            case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var resultList = ArrayList<XmlNode>()
        var seen = HashSet<Int64>()
        match (context.root) {
            case Some(root) => for (idStr in idStrings) {
                match (root.getElementById(idStr)) {
                    case Some(node) =>
                        let nodeId = node.id
                        if (!seen.contains(nodeId)) {
                            seen.add(nodeId)
                            resultList.add(node)
                        }
                    case None => ()
                }
            }
            case None => ()
        }
        return XPathValue.NodeSetValue(resultList.toArray())
    } else if (name == "local-name") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var nodeOpt: ?XmlNode = None
        if (arguments.size == 0) {
            nodeOpt = context.currentNode()
        } else {
            match (arguments[0]) {
                case XPathValue.NodeSetValue(nodes) =>
                    if (nodes.size == 0) {
                        return XPathValue.StringValue("")
                    }
                    nodeOpt = Some(nodes[0])
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
            }
        }
        match (nodeOpt) {
            case Some(node) => return XPathValue.StringValue(node.localName)
            case None => return XPathValue.StringValue("")
        }
    } else if (name == "name") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var nodeOpt: ?XmlNode = None
        if (arguments.size == 0) {
            nodeOpt = context.currentNode()
        } else {
            match (arguments[0]) {
                case XPathValue.NodeSetValue(nodes) =>
                    if (nodes.size == 0) {
                        return XPathValue.StringValue("")
                    }
                    nodeOpt = Some(nodes[0])
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
            }
        }
        match (nodeOpt) {
            case Some(node) => return XPathValue.StringValue(node.nodeName)
            case None => return XPathValue.StringValue("")
        }
    } else if (name == "namespace-uri") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var nodeOpt: ?XmlNode = None
        if (arguments.size == 0) {
            nodeOpt = context.currentNode()
        } else {
            match (arguments[0]) {
                case XPathValue.NodeSetValue(nodes) =>
                    if (nodes.size == 0) {
                        return XPathValue.StringValue("")
                    }
                    nodeOpt = Some(nodes[0])
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
            }
        }
        match (nodeOpt) {
            case Some(node) => match (node.namespaceUri) {
                case Some(uri) => return XPathValue.StringValue(uri)
                case None => return XPathValue.StringValue("")
            }
            case None => return XPathValue.StringValue("")
        }
    } else if (name == "generate-id") {
        if (arguments.size > 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var nodeOpt: ?XmlNode = None
        if (arguments.size == 0) {
            nodeOpt = context.currentNode()
        } else {
            match (arguments[0]) {
                case XPathValue.NodeSetValue(nodes) =>
                    if (nodes.size == 0) {
                        return XPathValue.StringValue("")
                    }
                    nodeOpt = Some(nodes[0])
                case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
            }
        }
        match (nodeOpt) {
            case Some(node) => return XPathValue.StringValue("N" + node.id.toString())
            case None => return XPathValue.StringValue("")
        }
    } else if (name == "current") {
        if (arguments.size != 0) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var resultList = ArrayList<XmlNode>()
        match (context.initialCurrentNode) {
            case Some(node) => resultList.add(node)
            case None => ()
        }
        return XPathValue.NodeSetValue(resultList.toArray())
    } else if (name == "key") {
        if (arguments.size != 2) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        var keyName: String
        match (arguments[0]) {
            case XPathValue.StringValue(k) => keyName = k
            case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        match (arguments[1]) {
            case XPathValue.NodeSetValue(nodes) =>
                var values = ArrayList<String>()
                for (node in nodes) {
                    let v = node.nodeValue
                    values.add(v)
                }
                var resultList = ArrayList<XmlNode>()
                var seen = HashSet<Int64>()
                for (v in values) {
                    let nodesFromKey = context.lookupKey(keyName, v)
                    for (n in nodesFromKey) {
                        let nid = n.id
                        if (!seen.contains(nid)) {
                            seen.add(nid)
                            resultList.add(n)
                        }
                    }
                }
                return XPathValue.NodeSetValue(resultList.toArray())
            case other =>
                let valueStr = other.stringValue()
                let nodes = context.lookupKey(keyName, valueStr)
                var resultList = ArrayList<XmlNode>()
                var seen = HashSet<Int64>()
                for (n in nodes) {
                    let nid = n.id
                    if (!seen.contains(nid)) {
                        seen.add(nid)
                        resultList.add(n)
                    }
                }
                return XPathValue.NodeSetValue(resultList.toArray())
        }
    } else if (name == "lang") {
        if (arguments.size != 1) {
            throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
        match (arguments[0]) {
            case XPathValue.StringValue(code) =>
                let codeLower = code.toAsciiLower()
                var currentNode: ?XmlNode = context.currentNode()
                var found = false
                while (true) {
                    match (currentNode) {
                        case Some(node) =>
                            match (node.getAttribute("xml:lang")) {
                                case Some(attrVal) =>
                                    let attrLower = attrVal.toAsciiLower()
                                    if (attrLower == codeLower || attrLower.startsWith(codeLower + "-")) {
                                        found = true
                                        break
                                    }
                                case None => ()
                            }
                            currentNode = node.parentNode
                        case None => break
                    }
                }
                return XPathValue.BooleanValue(found)
            case _ => throw IllegalArgumentException("Invalid arguments for XPath function ${name}.")
        }
    } else {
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
        let round = {
            val: Float64 =>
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
                case None => return NumberValue(Float64.NaN)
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
            case _ => throw IllegalArgumentException("Invalid arguments for XPath function sum.")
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

/**
 * 使用 XPath 上下文中的有效默认 decimal-format 执行 format-number()。
 *
 * 与上游 3.3.1 的正常功能范围一致，当前只使用默认格式；非空第三参数
 * 仍由统一入口明确拒绝，不实现命名 decimal-format 查找。
 */
public func xpathFormatNumber(
    number: Float64,
    pattern: String,
    settings!: XPathDecimalFormatSettings = XPathDecimalFormatSettings()
): String {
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

    let runes = pattern.toRuneArray()
    if (runes.size == 0) {
        throw IllegalArgumentException("Invalid format-number pattern.")
    }

    var hasDigit = false
    for (r in runes) {
        if (r == r'0' || r == r'#') {
            hasDigit = true
        } else if (r == r'.' || r == r',' || r == r'-' || r == r'%' || r == r'‰' || r == r';') {
            continue
        } else {
            throw IllegalArgumentException("Invalid format-number pattern.")
        }
    }
    if (!hasDigit) {
        throw IllegalArgumentException("Invalid format-number pattern.")
    }

    var posSemicolon = -1
    for (i in 0..runes.size) {
        if (runes[i] == r';') {
            if (posSemicolon != -1) {
                throw IllegalArgumentException("Invalid format-number pattern.")
            }
            posSemicolon = i
        }
    }

    var positiveRunes: Array<Rune> = []
    var hasNegativePattern = false
    var negativeRunes: Array<Rune> = []
    if (posSemicolon == -1) {
        positiveRunes = runes
    } else {
        positiveRunes = runes[0..posSemicolon]
        hasNegativePattern = true
        negativeRunes = runes[posSemicolon + 1..runes.size]
    }

    var sub: Array<Rune> = []
    var val = 0.0
    var needNegativeSign = false
    if (number >= 0.0) {
        sub = positiveRunes
        val = number
    } else {
        if (hasNegativePattern) {
            sub = negativeRunes
            val = -number
        } else {
            sub = positiveRunes
            val = -number
            needNegativeSign = true
        }
    }

    var start = -1
    var end = -1
    for (i in 0..sub.size) {
        if (sub[i] == r'0' || sub[i] == r'#') {
            if (start == -1) {
                start = i
            }
            end = i
        }
    }
    if (start == -1) {
        throw IllegalArgumentException("Invalid format-number pattern.")
    }

    let prefix = sub[0..start]
    let suffix = sub[end + 1..sub.size]
    let digitArea = sub[start..end + 1]

    var dotPos = -1
    for (i in 0..digitArea.size) {
        if (digitArea[i] == r'.') {
            dotPos = i
            break
        }
    }

    var intPattern: Array<Rune> = []
    var fracPattern: Array<Rune> = []
    if (dotPos == -1) {
        intPattern = digitArea
    } else {
        intPattern = digitArea[0..dotPos]
        fracPattern = digitArea[dotPos + 1..digitArea.size]
    }

    var multiplier = 1.0
    for (r in sub) {
        if (r == r'%') {
            multiplier *= 100.0
        } else if (r == r'‰') {
            multiplier *= 1000.0
        }
    }

    let scaledValue = val * multiplier
    let maxFrac = fracPattern.size
    var minFrac = 0
    for (r in fracPattern) {
        if (r == r'0') {
            minFrac++
        }
    }

    var factor = 1.0
    for (_ in 0..maxFrac) {
        factor *= 10.0
    }

    let scaled = scaledValue * factor
    var roundedInt: Int64
    if (scaled >= 0.0) {
        roundedInt = Int64(scaled + 0.5)
    } else {
        roundedInt = Int64(scaled - 0.5)
    }

    let absRounded = if (roundedInt < 0) {
        -roundedInt
    } else {
        roundedInt
    }
    let integerPart = absRounded / Int64(factor)
    let fracPart = absRounded % Int64(factor)

    var intStr = integerPart.toString()
    var minInt = 0
    for (r in intPattern) {
        if (r == r'0') {
            minInt++
        }
    }
    while (intStr.size < minInt) {
        intStr = "0" + intStr
    }

    var fracStr = fracPart.toString()
    while (fracStr.size < maxFrac) {
        fracStr = "0" + fracStr
    }
    if (maxFrac == 0) {
        fracStr = ""
    }

    if (maxFrac > 0) {
        var keep = maxFrac
        var i = maxFrac - 1
        while (i >= 0) {
            if (fracPattern[i] == r'#' && Rune(fracStr[i]) == r'0') {
                if (keep > minFrac) {
                    keep--
                    i--
                } else {
                    break
                }
            } else {
                break
            }
        }
        if (keep > 0) {
            // keep leftmost characters, remove trailing zeros
            fracStr = fracStr[0..keep]
        } else {
            fracStr = ""
        }
    }

    if (intStr == "" && fracStr == "") {
        intStr = "0"
    }

    var hasComma = false
    for (r in intPattern) {
        if (r == r',') {
            hasComma = true
            break
        }
    }
    if (hasComma && intStr != "") {
        var result = ""
        var count = 0
        var i = intStr.size - 1
        while (i >= 0) {
            if (count > 0 && count % 3 == 0) {
                result = settings.groupingSeparator + result
            }
            result = Rune(intStr[i]).toString() + result
            count++
            i--
        }
        intStr = result
    }

    var sb = StringBuilder()
    for (r in prefix) {
        sb.append(r)
    }
    sb.append(intStr)
    if (fracStr != "") {
        sb.append(settings.decimalSeparator)
        sb.append(fracStr)
    }
    for (r in suffix) {
        sb.append(r)
    }

    var formatted = sb.toString()
    if (needNegativeSign) {
        formatted = "-" + formatted
    }
    return formatted
}

/**
 * XPath 函数统一入口。
 *
 * Evaluator 只调用这里；本函数按名称把调用转发到对应功能模块。
 */
public func callXPathFunction(name: String, arguments: Array<XPathValue>, context: ExprContext): XPathValue {
    if (name == "position" || name == "last" || name == "count" || name == "id" || name == "local-name" || name == "name" ||
        name == "namespace-uri" || name == "generate-id" || name == "current" || name == "key" || name == "lang") {
        return xpathCallContextFunction(name, arguments, context)
    } else if (name == "string" || name == "concat" || name == "starts-with" || name == "contains" || name ==
        "substring-before" || name == "substring-after" || name == "substring" || name == "string-length" || name ==
        "normalize-space" || name == "translate") {
        return xpathCallStringFunction(name, arguments, context)
    } else if (name == "boolean" || name == "not" || name == "true" || name == "false" || name == "number" || name ==
        "sum" || name == "floor" || name == "ceiling" || name == "round") {
        return xpathCallScalarFunction(name, arguments, context)
    } else if (name == "ends-with" || name == "matches" || name == "upper-case" || name == "lower-case" || name ==
        "replace" || name == "xml-to-json" || name == "ext-cardinal" || name == "ext-if" || name == "ext-join") {
        return xpathCallExtensionFunction(name, arguments, context)
    } else if (name == "format-number") {
        if (arguments.size < 2 || arguments.size > 3) {
            throw IllegalArgumentException("Invalid arguments for XPath function format-number.")
        }
        let third = if (arguments.size == 3) {
            arguments[2].stringValue()
        } else {
            ""
        }
        if (third == "") {
            return StringValue(xpathFormatNumber(
                arguments[0].numberValue(),
                arguments[1].stringValue(),
                settings: context.decimalFormatSettings
            ))
        } else {
            throw IllegalArgumentException("Unknown XPath decimal format: ${third}.")
        }
    } else {
        throw IllegalArgumentException("Unknown XPath function: ${name}.")
    }
}
