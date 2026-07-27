package xslt_processor.xslt

import std.collection.*
import xslt_processor.xml.*
import xslt_processor.xpath.*

/**
 * 一次 XSLT 执行的运行时现场。
 *
 * XPath 当前节点、变量、命名空间和 key 统一由 expressionContext 保存；本类
 * 只补充样式表、结果树位置和模板调用状态，避免维护第二套变量环境。
 */
public class XsltContext {
    public let stylesheet: Stylesheet
    public let expressionContext: ExprContext
    public let outputDocument: XmlDocument
    public var outputNode: XmlNode

    public var currentTemplate: ?XsltTemplateRule = None
    public var mode: ?String = None
    public var inApplyTemplates: Bool = false
    public var baseTemplateMatched: Bool = false
    public var outputDepth: Int64 = 0

    /** 同一个执行分支允许进入的最大模板层数。 */
    public let templateDepthLimit: Int64

    private let templateStack = ArrayList<XsltTemplateRule>()
    private let templateModeStack = ArrayList<?String>()
    private let templateApplyStack = ArrayList<Bool>()

    public init(
        stylesheet: Stylesheet,
        expressionContext: ExprContext,
        outputDocument: XmlDocument,
        outputNode!: ?XmlNode = None,
        templateDepthLimit!: Int64 = 256
    ) {
        if (templateDepthLimit <= 0) {
            throw IllegalArgumentException("XSLT template depth limit must be positive.")
        }
        this.stylesheet = stylesheet
        this.expressionContext = expressionContext
        this.outputDocument = outputDocument
        this.outputNode = match (outputNode) {
            case Some(node) => node
            case None => outputDocument
        }
        this.templateDepthLimit = templateDepthLimit
    }

    /** 使用完整的 XPath 现场创建执行分支，其余运行状态保持不变。 */
    public func cloneWithExpressionContext(expressionContext: ExprContext): XsltContext {
        copyWith(expressionContext, outputNode)
    }

    /**
     * 克隆现有 XPath 现场并替换当前节点集合和位置。
     *
     * ExprContext.clone 会复制变量、命名空间和 key 容器，XML 节点仍共享引用。
     */
    public func cloneWithExpressionContext(
        nodeList: Array<XmlNode>,
        position!: Int64 = 0
    ): XsltContext {
        let copiedExpression = expressionContext.clone(
            nodeList: Some(nodeList),
            position: Some(position)
        )
        copyWith(copiedExpression, outputNode)
    }

    /** 克隆 XPath 作用域，当前输入节点和结果位置都保持不变。 */
    public func cloneScope(): XsltContext {
        copyWith(expressionContext.clone(), outputNode)
    }

    /** 切换结果追加位置；输入节点、变量和模板调用状态保持不变。 */
    public func cloneWithOutput(outputNode: XmlNode): XsltContext {
        copyWith(expressionContext, outputNode)
    }

    public func setVariable(name: String, value: XPathValue): Unit {
        expressionContext.setVariable(name, value)
    }

    public func getVariable(name: String): ?XPathValue {
        expressionContext.getVariable(name)
    }

    /** xsl:param 只在当前可见作用域中还没有同名值时写入。 */
    public func setParameterIfAbsent(name: String, value: XPathValue): Bool {
        match (expressionContext.getVariable(name)) {
            case Some(_) => false
            case None =>
                expressionContext.setVariable(name, value)
                true
        }
    }

    /** 进入模板并记录调用状态，供递归保护和错误信息使用。 */
    public func enterTemplate(
        template: XsltTemplateRule,
        mode!: ?String = None,
        inApplyTemplates!: Bool = false
    ): Unit {
        if (templateStack.size >= templateDepthLimit) {
            throw IllegalStateException("XSLT template recursion limit exceeded.")
        }

        templateStack.add(template)
        templateModeStack.add(mode)
        templateApplyStack.add(inApplyTemplates)
        currentTemplate = Some(template)
        this.mode = mode
        this.inApplyTemplates = inApplyTemplates
    }

    /** 离开当前模板，并恢复外层模板的 mode 和调度来源。 */
    public func leaveTemplate(): Unit {
        if (templateStack.isEmpty()) {
            throw IllegalStateException("No XSLT template is active.")
        }

        let last = templateStack.size - 1
        templateStack.remove(at: last)
        templateModeStack.remove(at: last)
        templateApplyStack.remove(at: last)

        if (templateStack.isEmpty()) {
            currentTemplate = None
            mode = None
            inApplyTemplates = false
        } else {
            let outer = templateStack.size - 1
            currentTemplate = Some(templateStack[outer])
            mode = templateModeStack[outer]
            inApplyTemplates = templateApplyStack[outer]
        }
    }

    public func templateDepth(): Int64 {
        templateStack.size
    }

    /** 返回独立数组，调用方不能修改内部模板栈。 */
    public func activeTemplates(): Array<XsltTemplateRule> {
        templateStack.toArray()
    }

    private func copyWith(
        expressionContext: ExprContext,
        outputNode: XmlNode
    ): XsltContext {
        let copied = XsltContext(
            stylesheet,
            expressionContext,
            outputDocument,
            outputNode: Some(outputNode),
            templateDepthLimit: templateDepthLimit
        )
        copied.currentTemplate = currentTemplate
        copied.mode = mode
        copied.inApplyTemplates = inApplyTemplates
        copied.baseTemplateMatched = baseTemplateMatched
        copied.outputDepth = outputDepth

        for (template in templateStack) {
            copied.templateStack.add(template)
        }
        for (templateMode in templateModeStack) {
            copied.templateModeStack.add(templateMode)
        }
        for (applyState in templateApplyStack) {
            copied.templateApplyStack.add(applyState)
        }
        copied
    }
}
