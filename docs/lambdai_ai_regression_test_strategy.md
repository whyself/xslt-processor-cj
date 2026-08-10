# LambdaI `@tests` 回归策略

本文说明本次 XSLT Processor V4 迁移中的测试数量来源，以及如何用 LambdaI DSL
的 `@tests` 在 `@ai` 生成阶段拦截行为回归。这里的 `@tests` 是
`lambdai4cj.dsl` 的宏，不是仓颉测试框架的 `@Test` 注解。

## 1. 测试数量的来源

测试运行器的计数是“可执行测试用例数”，不是测试文件数，也不是 `@Test` 类的
数量。各版本的实际结果如下：

| 版本/来源 | 总数 | 通过 | 跳过 | 说明 |
| --- | ---: | ---: | ---: | --- |
| 本地 TypeScript 上游 v3.3.1 | 88 | 80 | 8 | Jest `it(...)` 声明，8 个 `it.skip(...)` |
| 仓颉初始移植 `88e3b4f` | 88 | 80 | 8 | 与上游数量对齐 |
| `db68f3d` 功能提交之后 | 98 | 90 | 8 | 新增 10 项 decimal-format/高级行为测试 |
| LambdaI V4 提交 `4a913da` | 48 | 48 | 0 | 新增的内部模块测试 |
| 清理后的独立测试模块 | 88 | 80 | 8 | 严格上游基线，位于 `cangjie_tests/` |

因此，“上游 80 多项而当前一百多项”的原因是历史上两套不同来源的仓颉测试曾
同时存在。恢复根目录测试的提交 `6386551` 加回旧的 8 个测试文件；V4 新建了
`src/xml/`、`src/xpath/`、`src/xslt/` 下的 48 项内部测试。现在已将严格上游的
88 项迁入 `cangjie_tests/`，删除这 48 项内部测试和后续新增的 10 项非上游测试，
不再把它们混入上游计数。

验收命令为：`cd cangjie_tests && cjpm test`。根库只执行 `cjpm build`，不再自动
发现测试文件。

## 2. 本次 `@ai` 回归清单

对照上游源码、`4a913da` 之前的手写仓颉实现以及 V4 生成结果，确认有 6 类
回归来自 `@ai` 替换，另有 1 类是更早的手写实现差异：

| 行为 | 归因 | `@tests` 能否拦截 |
| --- | --- | --- |
| `/div` 被当作除法 | `@ai` | 可以，黑盒解析并执行根路径 |
| `node()`/`text()`/`comment()`/`processing-instruction()` 被当函数调用 | `@ai` | 可以，覆盖节点测试和 `@*|node()` |
| `substring(..., 1 div 0)` 的 Infinity 转整数异常 | `@ai` | 可以，断言上游返回值 |
| Union 结果未按节点身份去重 | `@ai` | 可以，使用重复选择的 Union 表达式断言节点数 |
| Filter/Path 的 `returnOnFirstMatch` 截断错误 | `@ai` | 可以，断言多项结果和谓词结果 |
| HTML 非 void 空元素的自闭合输出分支缺失 | `@ai` | 可以，断言 `<title/>` 的 HTML 输出 |
| `indent="yes"` 的格式化输出差异 | 手写初始实现 | 可以发现差异，但不能归因给 V4 `@ai` |

`@tests` 只能约束生成函数的可观察行为。它不能证明所有分支都被覆盖，也不能
替代 `cjpm test` 中的完整回归集；测试本身编译失败时，评估失败原因可能是
测试脚手架而不是候选实现。

## 3. 原 `@ai` 提示词问题判断

结论不是“原提示词整体写错”，也不是上游需求被整体写反。已发现的问题主要是
提示词边界不完整、集成规则存在歧义，以及 `@tests` 门禁过弱三者叠加。具体
判断如下：

| 问题 | 提示词情况 | `@tests` 情况 | 判断 |
| --- | --- | --- | --- |
| `substring` 的 NaN/Infinity 边界 | 只描述 XPath round 和 Rune 截取，未规定非有限数如何参与位置计算 | 未覆盖 `1 div 0` 等输入 | 提示词边界不清，测试也缺失 |
| Union 节点去重和文档序 | 已明确要求按 `node.id` 去重并按文档顺序返回 | 仅以 `Filter(Union(...), [1])` 验证，位置过滤会掩盖重复节点 | 提示词正确，测试约束不足 |
| `returnOnFirstMatch` | 已明确要求完成所有 step 和谓词后再截取首项 | 仅覆盖普通 `book` 节点，未覆盖 `[2]`、`last()`、Filter 和 Path | 提示词正确，测试约束不足 |
| `/div` 的解析 | 分别说明了 `/` 和 `div` 运算符，但未明确路径中的 `div` 必须优先作为名称测试 | 完整解析测试没有 `/div` | 集成上下文有歧义，测试缺失 |
| 路径中的 `node()` 等节点测试 | `xpathParseStepHead` 已明确 `node()`、`text()`、`comment()` 和 `processing-instruction()` 的节点测试含义 | 局部测试覆盖了一部分，但完整 `parseXPathTokens` 未覆盖组合解析 | 局部规则正确，集成分派优先级不清且端到端测试不足 |
| HTML 空元素序列化 | 已说明 HTML 非 void 空元素应输出成对标签 | 有直接序列化用例，但没有通过真实 `processXslt` 验证 `<title/>` | 目标与最终采用的上游兼容行为还需区分，端到端门禁不足 |

因此，改进重点不应只是继续增加提示词长度。对词法位置、分派优先级、特殊数值
和提前返回时机，应在提示词中写成不可歧义的约束；同时必须给 `@tests` 增加能
暴露错误实现的黑盒反例。局部函数测试不能替代完整 XPath 解析、求值和 XSLT
序列化入口的端到端测试。

其中 Union 和 `returnOnFirstMatch` 说明了测试设计本身的重要性：规则已经写对，
但断言形状无法区分正确与错误实现，候选代码仍可能被接受。相反，`substring`
和 `/div` 需要同时补充提示词边界和测试向量。后续归因时应分别记录“规范缺失”、
“生成实现违反明确规范”和“测试未检出”，不能把三者统一记为提示词错误。

## 4. 推荐的 LambdaI `@tests` 形状

LambdaI 要求每一项是一个只接收目标函数的 lambda；需要辅助类型或函数时放在
setup 中。setup 会被压成单行后解析，声明之间使用分号：

```cangjie
@tests[
    func expectXPath(f: (String, String) -> String, expr: String, xml: String,
        expected: String): Bool {
        return f(expr, xml) == expected;
    }
]([
    {f: (String, String) -> String => expectXPath(f, "/div", "<div/>", "div")},
    {f: (String, String) -> String => expectXPath(f, "node()", "<div/>", "div")},
    {f: (String, String) -> String =>
        expectXPath(f, "substring('12345', -42, 1 div 0)", "<root/>", "12345")}
])
```

实际迁移时应按目标函数签名改写类型和结果适配器；示例只展示约束原则，不应
把内部实现函数名硬编码到跨包测试中。

建议至少纳入以下黑盒向量：

1. XPath `/div`、`node()`、`text()`、`comment()`、`processing-instruction()`。
2. `@*|node()` 以及含重复节点的三个 Union 表达式，检查身份去重和文档顺序。
3. `substring('12345', -42, 1 div 0)` 及 NaN/Infinity 边界。
4. Filter/Path 的多项结果、位置谓词和 `returnOnFirstMatch` 场景。
5. HTML 输出中的 `<title/>`，并分别验证 XSLT 入口和直接 XML 序列化入口。

断言应比较结果值、节点数、节点顺序或序列化字符串，不要只断言“不抛异常”。

## 5. `@ai` 生成门禁

每次重新生成前后都应执行以下检查：

1. 上游兼容集合仍为 88 项，期望值不可被生成结果改写。
2. 迁移前仓颉快照仍为 98 项；新增实现测试必须单独标记来源。
3. 任何 `@tests` 失败都保存候选代码、编译错误和输入向量；先排除测试脚手架
   编译问题，再判断候选实现。
4. 用 `git diff`/`git blame` 对照生成前手写代码、`.cj.macrocall` 和本地
   TypeScript 上游，记录问题归因是 `@ai` 还是手写实现。
5. 生成候选不得通过修改测试期望来“修复”失败；行为期望只能来自上游或明确的
   仓颉兼容策略。

后续可在 LambdaI 前端把上游测试向量自动序列化进每个相关 `@execute` 的
`@tests` 上下文，并在候选接受前强制全部通过。这样能在代码进入仓颉工作区前
拦截本次 6 类 `@ai` 回归，但仍需保留完整的仓颉测试作为最终门禁。
