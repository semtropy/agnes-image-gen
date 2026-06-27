#!/usr/bin/env bash
# agnes_image_gen.sh — Agnes AI Image Generation CLI wrapper
# Usage: bash agnes_image_gen.sh <t2i|i2i> [options]
#
# Options:
#   --prompt TEXT        Image generation prompt (required)
#   --size WIDTHxHEIGHT  Output size, e.g. 1024x1024 (required, must be multiple of 16)
#   --format url|base64  Output format (default: url)
#   --model NAME         Model name (default: agnes-image-2.1-flash)
#   --image URL          Input image URL for img2img (single or repeated for multiple)
#   --output FILE        Save output to local file (download from URL)
#   --timeout SECONDS    Request timeout (default: 120)
#   --api-key KEY        API key (overrides AGNES_API_KEY env var)
#   --revised-prompt     Print the API's revised prompt if available

set -euo pipefail

SKILL_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
API_BASE="https://apihub.agnes-ai.com/v1/images/generations"

# ── Defaults ──────────────────────────────────────────────
MODE=""
PROMPT=""
SIZE=""
FORMAT="url"
MODEL="agnes-image-2.1-flash"
IMAGE_FILES=()
OUTPUT_FILE=""
TIMEOUT=120
API_KEY="${AGNES_API_KEY:-}"

# ── Parse arguments ───────────────────────────────────────
if [[ $# -lt 1 ]]; then
    echo "错误：请指定模式 (t2i 或 i2i)"
    echo "用法: bash ${0##*/} <t2i|i2i> --prompt '...' --size 1024x1024"
    exit 1
fi

MODE="$1"; shift

while [[ $# -gt 0 ]]; do
    case "$1" in
        --prompt)   PROMPT="$2"; shift 2 ;;
        --size)     SIZE="$2"; shift 2 ;;
        --format)   FORMAT="$2"; shift 2 ;;
        --model)    MODEL="$2"; shift 2 ;;
        --image)    IMAGE_FILES+=("$2"); shift 2 ;;
        --output)   OUTPUT_FILE="$2"; shift 2 ;;
        --timeout)  TIMEOUT="$2"; shift 2 ;;
        --api-key)  API_KEY="$2"; shift 2 ;;
        *)
            echo "未知参数: $1"
            exit 1
            ;;
    esac
done

# ── Validation ────────────────────────────────────────────

# API Key
if [[ -z "$API_KEY" ]]; then
    echo "错误：未设置 API Key"
    echo "请设置环境变量: export AGNES_API_KEY='your_key'"
    echo "或通过命令行: --api-key 'your_key'"
    exit 1
fi

# Mode
if [[ "$MODE" != "t2i" && "$MODE" != "i2i" ]]; then
    echo "错误：模式必须是 t2i（文生图）或 i2i（图生图）"
    exit 1
fi

# Prompt
if [[ -z "$PROMPT" ]]; then
    echo "错误：--prompt 不能为空"
    exit 1
fi

# Size - validate format and multiples of 16
if [[ -z "$SIZE" ]]; then
    echo "错误：--size 不能为空（例如 1024x1024）"
    exit 1
fi

if ! echo "$SIZE" | grep -qE '^[0-9]+x[0-9]+$'; then
    echo "错误：--size 格式不正确，应为 WxH（例如 1024x1024）"
    exit 1
fi

WIDTH="${SIZE%x*}"
HEIGHT="${SIZE#*x}"

if (( WIDTH % 16 != 0 )); then
    echo "错误：宽度 $WIDTH 不是 16 的倍数"
    exit 1
fi
if (( HEIGHT % 16 != 0 )); then
    echo "错误：高度 $HEIGHT 不是 16 的倍数"
    exit 1
fi

# Image-to-image requires image
if [[ "$MODE" == "i2i" && ${#IMAGE_FILES[@]} -eq 0 ]]; then
    echo "错误：图生图模式需要 --image 参数指定输入图片"
    exit 1
fi

# Format validation
if [[ "$FORMAT" != "url" && "$FORMAT" != "base64" ]]; then
    echo "错误：--format 必须是 url 或 base64"
    exit 1
fi

# ── Build JSON request via node (handles escaping safely) ─

build_json() {
    # Pass all values as node argv to avoid shell escaping issues
    # Args: mode model prompt size format image1 image2 ...
    local img_args=""
    for img in "${IMAGE_FILES[@]+"${IMAGE_FILES[@]}"}"; do
        img_args="$img_args $img"
    done

    node -e "
const args = process.argv.slice(1);
const mode = args[0];
const model = args[1];
const prompt = args[2];
const size = args[3];
const format = args[4];
const images = args.slice(5);

const body = {
    model: model,
    prompt: prompt,
    size: size,
};

if (mode === 'i2i' && images.length > 0) {
    body.image = images;
}

if (format === 'base64' && mode === 't2i') {
    body.return_base64 = true;
}

if (format === 'url') {
    body.extra_body = { response_format: 'url' };
} else if (format === 'base64' && mode === 'i2i') {
    body.extra_body = { response_format: 'b64_json' };
}

console.log(JSON.stringify(body));
" "$MODE" "$MODEL" "$PROMPT" "$SIZE" "$FORMAT" $img_args
}

REQUEST_BODY=$(build_json)

# ── Send request ──────────────────────────────────────────

# Write request body to a temp file to avoid shell encoding issues with Chinese/non-ASCII prompts
TMPFILE=$(mktemp /tmp/agnes_req_XXXXXX.json)
trap 'rm -f "$TMPFILE"' EXIT

echo "$REQUEST_BODY" > "$TMPFILE"

echo "正在生成图片..."
echo "模式: ${MODE}"
echo "模型: ${MODEL}"
echo "尺寸: ${SIZE}"
echo "格式: ${FORMAT}"
if [[ ${#IMAGE_FILES[@]} -gt 0 ]]; then
    echo "输入图片: ${IMAGE_FILES[*]}"
fi
echo ""

RESPONSE=$(curl -sS --max-time "$TIMEOUT" --connect-timeout 10 \
    -X POST "${API_BASE}" \
    -H "Authorization: Bearer ${API_KEY}" \
    -H "Content-Type: application/json" \
    -d "@${TMPFILE}" \
    2>&1) || {
    echo "错误：请求超时或网络失败（超时: ${TIMEOUT}s）"
    echo "提示：图片生成可能需要较长时间，请检查网络连接后重试"
    exit 1
}

# ── Parse response via node ───────────────────────────────

# Write node parser to a temp file to avoid bash function call overhead prefixes
NODE_PARSER=$(mktemp /tmp/agnes_parse_XXXXXX.js)
trap 'rm -f "$TMPFILE" "$NODE_PARSER"' EXIT

cat > "$NODE_PARSER" << 'NODESCRIPT'
let rawData = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', chunk => rawData += chunk);
process.stdin.on('end', () => {
    let resp;
    try {
        resp = JSON.parse(rawData.trim());
    } catch(e) {
        console.error('ERROR:INVALID_RESPONSE:API返回了无效的JSON');
        process.exit(1);
    }

    if (resp.error) {
        const err = resp.error;
        const type = err.type || 'unknown';
        const msg = err.message || err.code || 'unknown';
        console.error('ERROR:' + type + ':' + msg);
        process.exit(1);
    }

    if (!resp.data || !resp.data[0]) {
        console.error('ERROR:NO_DATA:API响应中没有data字段');
        process.exit(1);
    }

    const item = resp.data[0];
    const format = process.env.PARSE_FORMAT || 'url';

    if (format === 'url') {
        if (!item.url) {
            console.error('ERROR:NO_URL:API未返回图片URL');
            process.exit(1);
        }
        console.log('URL:' + item.url);
    } else {
        if (!item.b64_json) {
            console.error('ERROR:NO_B64:API未返回Base64数据');
            process.exit(1);
        }
        console.log('B64_LENGTH:' + item.b64_json.length);
    }

    if (item.revised_prompt) {
        console.log('REVISED_PROMPT:' + item.revised_prompt);
    }
    console.log('SUCCESS');
});
NODESCRIPT

PARSE_FORMAT="$FORMAT" PARSED=$(node "$NODE_PARSER" <<< "${RESPONSE}") || true

# ── Check for errors ─────────────────────────────────────

if echo "$PARSED" | grep -q "^ERROR:"; then
    ERROR_LINE=$(echo "$PARSED" | grep "^ERROR:" | head -1)
    ERROR_TYPE="${ERROR_LINE#ERROR:}"
    ERROR_TYPE="${ERROR_TYPE%%:*}"
    ERROR_MSG="${ERROR_LINE#ERROR:*}"

    case "$ERROR_TYPE" in
        INVALID_RESPONSE)
            echo "错误：API 返回了无效的响应"
            echo "$RESPONSE" | head -3
            ;;
        NO_DATA)
            echo "错误：API 响应中没有 data 字段"
            echo "$RESPONSE" | head -3
            ;;
        NO_URL|NO_B64)
            echo "错误：${ERROR_MSG}"
            ;;
        *)
            echo "API 错误 (${ERROR_TYPE}):"
            echo "$ERROR_MSG" | head -c 500
            echo ""
            echo ""
            echo "原始响应:"
            echo "$RESPONSE" | head -5
            ;;
    esac
    exit 1
fi

# ── Output result ─────────────────────────────────────────

if echo "$PARSED" | grep -q "^URL:"; then
    IMAGE_URL=$(echo "$PARSED" | grep "^URL:" | head -1 | sed 's/^URL://')
    echo "图片已生成！"
    echo "URL: ${IMAGE_URL}"

    # Show revised prompt
    REVISED=$(echo "$PARSED" | grep "^REVISED_PROMPT:" | head -1 | sed 's/^REVISED_PROMPT://') || true
    if [[ -n "$REVISED" ]]; then
        echo ""
        echo "API 优化提示词: ${REVISED}"
    fi

    # Download if --output specified
    if [[ -n "$OUTPUT_FILE" ]]; then
        DIR=$(dirname "$OUTPUT_FILE")
        if [[ "$DIR" != "." ]]; then
            mkdir -p "$DIR" 2>/dev/null || true
        fi
        if curl -sS -o "$OUTPUT_FILE" "$IMAGE_URL" 2>/dev/null; then
            echo "已保存到: ${OUTPUT_FILE}"
        else
            echo "警告：下载图片到 ${OUTPUT_FILE} 失败"
        fi
    fi

elif echo "$PARSED" | grep -q "^B64_LENGTH:"; then
    B64_LEN=$(echo "$PARSED" | grep "^B64_LENGTH:" | head -1 | sed 's/^B64_LENGTH://')
    echo "图片 Base64 数据已返回（长度: ${B64_LEN} 字符）"

    if [[ -n "$OUTPUT_FILE" ]]; then
        echo "正在保存到 ${OUTPUT_FILE} ..."
        node -e "
let rawData = '';
process.stdin.setEncoding('utf8');
process.stdin.on('data', chunk => rawData += chunk);
process.stdin.on('end', () => {
    const resp = JSON.parse(rawData.trim());
    const b64 = resp.data[0].b64_json;
    const buf = Buffer.from(b64, 'base64');
    const fs = require('fs');
    fs.writeFileSync(process.argv[1], buf);
    console.log('已保存到: ' + process.argv[1]);
})
" "$OUTPUT_FILE" <<< "${RESPONSE}" 2>/dev/null || echo "警告：Base64 保存到文件失败"
    fi

    # Show revised prompt
    REVISED=$(echo "$PARSED" | grep "^REVISED_PROMPT:" | head -1 | sed 's/^REVISED_PROMPT://') || true
    if [[ -n "$REVISED" ]]; then
        echo ""
        echo "API 优化提示词: ${REVISED}"
    fi
fi

echo ""
echo "[完成]"
