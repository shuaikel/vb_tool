# TopOne 公共接口契约库

该目录由 Swagger 文档自动提取，来源：

- 文档地址：https://testenv.toponegames.cn/topone-webapi-sdk/doc.html
- Swagger 定义：`/topone-webapi-sdk/v2/api-docs`
- 抓取时间：2026-07-30
- Swagger 文件 SHA-256：`93081b9cbda163f2ca6b57fe9a7d7fccb0e88624a1d88a2596050ffff015eabe`

共生成 `773` 个接口契约，其中：

- 使用外层请求模型 `param` 字段：`653`
- 直接使用 body 模型（文档未提供 `param` 包装）：`19`
- 使用 query/path/header/body 参数（无 `param` 包装）：`16`
- 无请求参数：`85`

`required` 和 `dartType` 是根据 Swagger 定义自动提取的；`verified: true` 表示来源文档结构已成功读取，不等于业务方已经完成语义审批。正式接入前仍应重点复核必传字段，尤其是 [例外报告](EXTRACTION_EXCEPTIONS.md) 中的接口。

## 使用方式

App 在自己的 `app_contract.yaml` 中引用需要的文件，例如：

```yaml
endpoints:
  - contract: "topone/aiCharacterList.yaml"
    mappedName: "a7m"
```

然后执行：

```bash
dart run api_mapping_cli sync --contracts contracts/endpoints
```

## 参数提取规则

Swagger 外层请求模型中的 `api`、`caller`、`requestId`、`sign`、`time`、`traceId` 等字段不会生成到契约中；只提取 `param` 对象中的业务字段。

文档中没有 `param` 包装的少数回调/特殊接口，契约按其实际 body 或 query 参数生成，并在提取报告中列出，接入前应单独复核。

嵌套对象统一表示为 `Map<String, dynamic>`，对象数组表示为 `List<Map<String, dynamic>>`。
