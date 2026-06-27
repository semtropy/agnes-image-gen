---
name: agnes-image-gen
description: 调用 Agnes AI 图片生成 API，支持文生图、图生图、多图合成和结果下载。使用 agnes-image-2.1-flash 或 agnes-image-2.0-flash 模型。
allowed-tools: Read Write Edit Grep Bash AskUserQuestion
argument-hint: "[t2i|i2i] --prompt '描述' --size 1024x1024 [--format url|base64] [--model agnes-image-2.1-flash] [--image URL] [--output FILE]"
---

# Agnes AI 图片生成

## 快速开始

### 前置条件

首次使用前需要配置 API Key。通过环境变量或交互式提示获取：

```bash
export AGNES_API_KEY="your_api_key_here"
```

如果未设置环境变量，脚本会交互式询问用户输入。

### 文生图（Text-to-Image）

```bash
# 基本用法 — 返回图片 URL
bash "${SKILL_ROOT}/scripts/agnes_image_gen.sh" t2i \
  --prompt "一只坐在月亮上的橘猫，赛博朋克霓虹背景" \
  --size 1024x1024

# 返回 Base64（适合直接嵌入文档）
bash "${SKILL_ROOT}/scripts/agnes_image_gen.sh" t2i \
  --prompt "未来主义城市景观，全景构图" \
  --size 1024x768 \
  --format base64
```

### 图生图（Image-to-Image）

```bash
bash "${SKILL_ROOT}/scripts/agnes_image_gen.sh" i2i \
  --prompt "将场景转换为赛博朋克雨夜风格，保留原始构图和主体" \
  --size 1024x768 \
  --image "https://example.com/input.png"
```

### 多图合成（Multi-Image Composition，仅 2.0-flash）

```bash
bash "${SKILL_ROOT}/scripts/agnes_image_gen.sh" i2i \
  --prompt "将两个角色合成到一场奇幻战斗场景中" \
  --size 1024x768 \
  --model agnes-image-2.0-flash \
  --image "https://example.com/char1.png" \
  --image "https://example.com/char2.png"
```

## 工作流程

### Step 1: 参数校验

脚本会自动校验：
- API Key 是否存在
- 模式（t2i/i2i）是否合法
- prompt 是否为空
- size 格式是否正确（必须是 16 的倍数，如 1024x1024、1024x768）
- i2i 模式下 image 参数是否提供

校验失败时输出清晰的错误提示并退出。

### Step 2: 发送请求

调用 Agnes API：
```
POST https://apihub.agnes-ai.com/v1/images/generations
Headers: Authorization: Bearer <API_KEY>, Content-Type: application/json
```

**重要注意事项**（严格按此格式构建请求体）：

| 场景 | 关键参数位置 |
|------|-------------|
| t2i + URL 输出 | `extra_body.response_format = "url"` |
| t2i + Base64 输出 | 顶层 `return_base64 = true` |
| i2i + URL 输出 | `extra_body.response_format = "url"`，顶层 `image = [...]` |
| i2i + Base64 输出 | `extra_body.response_format = "b64_json"`，顶层 `image = [...]` |

**绝对禁止**：
- `response_format` 放在请求体顶层（会导致 400 错误）
- 传递 `tags: ["img2img"]`（不需要）

### Step 3: 处理响应

成功响应结构：
```json
{
  "created": 1780000000,
  "data": [{
    "url": "https://...",
    "b64_json": null,
    "revised_prompt": "..."
  }]
}
```

- URL 模式：提取 `data[0].url`
- Base64 模式：提取 `data[0].b64_json`

### Step 4: 错误处理

| 错误码 | 含义 | 处理建议 |
|--------|------|---------|
| 400 | 请求参数错误 | 检查参数格式，特别是 response_format 是否在 extra_body 内 |
| 401 | API Key 无效 | 确认 Key 正确且未过期 |
| 402 | 额度不足 | 充值或降低生成规格 |
| 403 | 无权限 | 确认 Key 有对应模型权限 |
| 404 | 路径/模型名错误 | 检查 endpoint 和 model name |
| 408/504 | 超时 | 图片生成较慢，建议 60-360s 超时 |
| 429 | 频率限制 | 免费版 20 RPM，等待后重试 |
| 500 | 服务器错误 | 检查尺寸是否为 16 的倍数 |

超时设置：客户端至少 60 秒，复杂任务可设至 360 秒。

## 提示词编写指南

### 文生图提示词结构

```
[主体] + [场景/环境] + [风格] + [光线] + [构图] + [质量要求]
```

示例：
```
一座悬浮在晨雾峡谷上方的发光浮空城，电影级写实风格，广角构图，
丰富的建筑细节，柔和金色光线，高视觉密度
```

### 图生图提示词结构

```
[变更指令] + [保留要素] + [目标风格/场景] + [光线] + [构图]
```

## 高级功能

- **自定义超时**：`--timeout 120`（秒，默认 120）
- **指定模型**：`--model agnes-image-2.0-flash`（支持多图合成）
- **保存本地**：`--output ./output.png`（自动下载 URL 结果到本地文件）
- **查看 revised_prompt**：API 返回的优化提示词可用于迭代改进

完整 API 参考见 [REFERENCE.md](REFERENCE.md)。
