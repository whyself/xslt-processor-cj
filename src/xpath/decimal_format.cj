package xslt_processor.xpath

/** format-number() 求值时使用的有效十进制格式设置。 */
public class XPathDecimalFormatSettings {
    public var decimalSeparator: String = "."
    public var groupingSeparator: String = ","
    public var infinity: String = "Infinity"
    public var minusSign: String = "-"
    public var nan: String = "NaN"
    public var percent: String = "%"
    public var perMille: String = "‰"
    public var zeroDigit: String = "0"
    public var digit: String = "#"
    public var patternSeparator: String = ";"

    public init() {}

    /** 复制设置，避免克隆 XPath 上下文后互相修改。 */
    public func copy(): XPathDecimalFormatSettings {
        let result = XPathDecimalFormatSettings()
        result.decimalSeparator = decimalSeparator
        result.groupingSeparator = groupingSeparator
        result.infinity = infinity
        result.minusSign = minusSign
        result.nan = nan
        result.percent = percent
        result.perMille = perMille
        result.zeroDigit = zeroDigit
        result.digit = digit
        result.patternSeparator = patternSeparator
        result
    }
}
