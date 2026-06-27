# Agnes AI 图片生成 API 参考

## 基础信息

| 项目 | 值 |
|------|-----|
| Base URL | `https://apihub.agnes-ai.com/v1` |
| Endpoint | `POST /images/generations` |
| 完整地址 | `https://apihub.agnes-ai.com/v1/images/generations` |
| 认证方式 | Bearer Token |
| 认证 Header | `Authorization: Bearer YOUR_API_KEY` |
| Content-Type | `application/json` |

## 模型列表

| 模型名 | 特点 |
|--------|------|
| `agnes-image-2.1-flash` | 最新版，高信息密度优化，文生图 + 图生图 |
| `agnes-image-2.0-flash` | 支持多图合成（multi-image composition） |

## 请求参数

### 文生图（Text-to-Image）

```json
{
  "model": "agnes-image-2.1-flash",
  "prompt": "提示词内容",
  "size": "1024x1024",
  "return_base64": true,
  "extra_body": {
    "response_format": "url"
  }
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| model | string | 是 | 模型名称 |
| prompt | string | 是 | 图片描述或编辑指令 |
| size | string | 是 | 输出尺寸，如 `1024x768`，必须为 16 的倍数 |
| return_base64 | boolean | 否 | 文生图 Base64 输出开关（顶层参数） |
| extra_body | object | 否 | 高级参数容器 |
| extra_body.response_format | string | 否 | 输出格式：`url` 或 `b64_json` |

### 图生图（Image-to-Image）

```json
{
  "model": "agnes-image-2.1-flash",
  "prompt": "编辑指令",
  "size": "1024x768",
  "image": ["https://example.com/input.png"],
  "extra_body": {
    "response_format": "url"
  }
}
```

| 参数 | 类型 | 必填 | 说明 |
|------|------|------|------|
| image | string[] | 图生图必填 | 输入图片数组，支持公开 HTTPS URL 或 Data URI Base64 |

### 多图合成（Multi-Image Composition，仅 2.0-flash）

```json
{
  "model": "agnes-image-2.0-flash",
  "prompt": "将两个角色合成到同一场景",
  "size": "1024x768",
  "image": [
    "https://example.com/char1.png",
    "https://example.com/char2.png"
  ],
  "extra_body": {
    "response_format": "url"
  }
}
```

## 响应格式

### URL 输出

```json
{
  "created": 1780000000,
  "data": [{
    "url": "https://storage.googleapis.com/agnes-aigc/xxx.png",
    "b64_json": null,
    "revised_prompt": "优化后的提示词"
  }]
}
```

### Base64 输出

```json
{
  "created": 1780000000,
  "data": [{
    "url": null,
    "b64_json": "iVBORw0KGgoAAAANSUhEUgAA...",
    "revised_prompt": "优化后的提示词"
  }]
}
```

### 响应字段说明

| 字段 | 类型 | 说明 |
|------|------|------|
| created | integer | 请求创建时间戳 |
| data[].url | string / null | 生成的图片 URL（Base64 模式下为 null） |
| data[].b64_json | string / null | Base64 图片数据（URL 模式下为 null） |
| data[].revised_prompt | string / null | API 优化的提示词，无则 null |

## 常用尺寸

| 尺寸 | 比例 | 适用场景 |
|------|------|---------|
| 1024x1024 | 1:1 | 头像、正方形海报 |
| 1024x768 | 4:3 | 标准横图 |
| 768x1024 | 3:4 | 竖图 |
| 1024x576 | 16:9 | 宽屏 |
| 576x1024 | 9:16 | 手机竖屏 |

所有尺寸必须为 16 的倍数。

## 常见错误及解决

### 400 Bad Request — response_format 放错位置

```
❌ 错误：
{ "response_format": "url", ... }

✅ 正确：
{ "extra_body": { "response_format": "url" }, ... }
```

### 400 Bad Request — 缺少 image 参数（图生图）

图生图必须在顶层提供 `image` 数组。

### 422 Unprocessable Entity — 尺寸不符合要求

尺寸必须是 16 的倍数。例如 1024x768 有效，1024x767 无效。

### 429 Too Many Requests — 频率超限

免费用户限制 20 RPM。等待 1 分钟后重试。

### 500 Internal Server Error

通常因为尺寸不是 16 的倍数。检查 size 参数。

## 定价

- 当前免费（$0.003/张，目前免费使用）

## Data URI Base64 格式

```
data:image/png;base64,<BASE64_ENCODED_IMAGE_DATA>
```

适用于无法提供公开 URL 的场景。

## 直接 API 调用示例（curl）

### 文生图 — URL 输出

```bash
curl -X POST https://apihub.agnes-ai.com/v1/images/generations \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-image-2.1-flash",
    "prompt": "一只坐在月亮上的橘猫，赛博朋克霓虹背景",
    "size": "1024x1024",
    "extra_body": { "response_format": "url" }
  }'
```

### 文生图 — Base64 输出

```bash
curl -X POST https://apihub.agnes-ai.com/v1/images/generations \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-image-2.1-flash",
    "prompt": "未来主义城市景观，全景构图",
    "size": "1024x768",
    "return_base64": true
  }'
```

### 图生图 — URL 输出

```bash
curl -X POST https://apihub.agnes-ai.com/v1/images/generations \
  -H "Authorization: Bearer $AGNES_API_KEY" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "agnes-image-2.1-flash",
    "prompt": "转换为赛博朋克雨夜风格",
    "size": "1024x768",
    "image": ["https://example.com/input.png"],
    "extra_body": { "response_format": "url" }
  }'
```

## 超时调优

图片生成通常需要 60-360 秒。建议：

- 简单场景：`--timeout 60`
- 中等复杂度：`--timeout 120`（默认）
- 复杂场景/大图：`--timeout 360`

超时设置同时影响 `curl --max-time` 和 `curl --connect-timeout`（后者默认 10s）。

## 速率限制

| 用户类型 | 限制 |
|----------|------|
| 免费用户 | 20 RPM（每分钟请求数） |
| 付费用户 | 请查阅账户配额 |

超出限制时返回 429，等待后重试即可。
