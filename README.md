# XSLT-processor for Cangjie

_A pure Cangjie XSLT processor without native library dependencies._

本库在仓颉程序中解析 XML，并通过 XPath 与 XSLT 将其转换为 XML、HTML 或纯文本。
项目以 [DesignLiquido/xslt-processor 3.3.1](https://github.com/DesignLiquido/xslt-processor/tree/9aaceffc427ad4d552904c6f81a7ae88204c4b97)
作为兼容基线。

## How to

### 添加依赖

```toml
[dependencies]
  xslt_processor = { git = "https://github.com/whyself/xslt-processor-cj.git", branch = "main" }
```

本地开发也可以使用路径依赖：

```toml
[dependencies]
  xslt_processor = { path = "../xslt-processor-cj" }
```

### 转换 XML

```cangjie
import xslt_processor.*

let xml = "<books><book>仓颉</book></books>"
let stylesheet = ##"<xsl:stylesheet version="1.0"
    xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
    <xsl:template match="/"><title><xsl:value-of select="books/book"/></title></xsl:template>
</xsl:stylesheet>"##

let output = processXslt(xml, stylesheet)
// <title>仓颉</title>
```

### Options

`processXslt` 支持以下命名参数：

```cangjie
import xslt_processor.*
import xslt_processor.xpath.*

let output = processXslt(
    xml,
    stylesheet,
    parameters: [("title", XPathValue.StringValue("仓颉"))],
    cData: true,
    escape: true,
    selfClosingTags: true
)
```

- `parameters`：外部 XPath 参数，类型为 `Array<(String, XPathValue)>`；
- `cData`：将 CDATA 内容按文本输出，默认为 `true`；
- `escape`：转义 XML/HTML 特殊字符，默认为 `true`；
- `selfClosingTags`：将空元素输出为自闭合标签，默认为 `true`。

输出方法由样式表中的 `xsl:output method="xml|html|text"` 决定。

### Include and import

样式表包含 `xsl:include` 或 `xsl:import` 时，使用资源回调入口：

```cangjie
let output = processXsltWithResources(
    xml,
    stylesheet,
    {href: String =>
        if (href == "common.xsl") {
            commonStylesheet
        } else {
            throw IllegalArgumentException("Unknown stylesheet: ${href}")
        }
    }
)
```

回调接收原始 `href` 并返回 XSLT 文本。库不会自动组合 URL，也不会自行访问网络
或读取本地文件。

## Supported features

- XML 1.0/1.1 名称、实体、DOM、解析和序列化；
- XPath 路径、轴、谓词、变量、运算符、节点集合和常用函数；
- 模板匹配、变量、参数、排序、key、include、import 和默认 `xsl:decimal-format`；
- `apply-templates`、`call-template`、`value-of`、`copy`、`copy-of`、
  `element`、`attribute`、`if`、`choose`、`for-each` 等指令；
- XML、HTML 和 Text 输出。

本库不是完整的 W3C XSLT 实现。`apply-imports`、`attribute-set`、`message`、
`number`、`processing-instruction` 等尚不支持，使用时会明确报错。

当前只支持未命名的默认 `xsl:decimal-format`。命名 `decimal-format` 尚不支持；
`format-number()` 的第三个参数非空时会抛出 `IllegalArgumentException`，例如
`format-number(1234.5, '#,##0.00', 'euro')` 会报告
`Unknown XPath decimal format: euro.`，不会静默忽略该参数。

## Build and test

需要仓颉 1.1.0 与 CJPM 1.1.0 或兼容版本。

```bash
cjpm build
(cd cangjie_tests && cjpm test --no-progress)
```

测试模块位于 `cangjie_tests/`，通过路径依赖使用本库公开 API；测试源码按 CJPM
约定使用 `*_test.cj` 后缀，夹具位于 `cangjie_tests/testdata/`。测试严格保留本地
TypeScript 上游 v3.3.1 的 88 项：80 项通过、8 项跳过、0 项失败。

## License

本项目按 GNU Lesser General Public License v3.0 发布。完整条款见
[LICENSE](LICENSE)，版权与来源说明见 [NOTICE](NOTICE)。
