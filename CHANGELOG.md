# Changelog

本文件记录 `xslt-processor-cj` 的重要变更，版本号遵循语义化版本。

## [0.1.0] - 2026-07-28

### Added

- 提供纯仓颉 XML DOM、解析器和 XML/HTML/Text 序列化器。
- 提供 XPath 解析、求值、轴、谓词、变量和常用函数。
- 提供 XSLT stylesheet 分析、模板调度、指令执行、key 和默认 `xsl:decimal-format` 支持。
- 提供 `processXslt` 与回调式 `processXsltWithResources` 统一入口。
- 提供 98 项兼容测试；90 项通过，8 项跳过。
