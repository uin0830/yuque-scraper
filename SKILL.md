---
name: yuque-scraper
description: 抓取语雀（yuque.com）文章并保存为本地 Markdown 文件。当用户提供语雀文档 URL（yuque.com 域名），或说保存/导出/下载/爬取/备份语雀文章时触发。通过 chrome-cli 在浏览器中自动调用 API，无需手动复制 Cookie。需要 Chrome + chrome-cli +「允许 Apple 事件中的 JavaScript」。
---

# 语雀文章抓取器

将语雀文档自动抓取并转换为 Markdown。

## 前置条件（一次性设置）

- Google Chrome 已登录语雀
- chrome-cli 已安装（`brew install chrome-cli` 或从源码编译）
- Chrome 菜单栏 → 查看 → 开发者 → 勾选「允许 Apple 事件中的 JavaScript」

## 抓取流程

### 自动模式（首选）

使用 `scripts/fetch_yuque_doc.sh` 一键抓取：

```bash
bash scripts/fetch_yuque_doc.sh "<yuque_url>" "<output_dir>"
```

脚本自动完成：
1. Chrome 打开文档页面
2. 从页面 HTML 提取 doc_id / book_id / title
3. 通过浏览器同步 XHR 调内部 API（自动携带 HttpOnly Cookie）
4. Lake 格式 → Markdown 转换

示例：
```bash
bash scripts/fetch_yuque_doc.sh \
  "https://www.yuque.com/user-xxx/repo-yyy/doc-slug" \
  /Users/xuxin/Desktop
```

### 手动模式（备选）

当 chrome-cli 不可用时，让用户提供 Cookie 后用 curl 抓取。

**Step 1: 获取 Cookie**

让用户打开语雀 → F12 → Application → Cookies，复制：
- `_yuque_session`
- `yuque_ctoken`
- `acw_tc`

**Step 2: 提取文档元数据**

```bash
curl -sL "https://www.yuque.com/{namespace}/{repo}/{docslug}" \
  --cookie "_yuque_session=...; yuque_ctoken=...; acw_tc=..." \
  -H "User-Agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/150.0.0.0 Safari/537.36" \
  -H "Accept: text/html,application/xhtml+xml" \
  -H "Accept-Language: zh-CN,zh;q=0.9"
```

从 `window.appData` 中提取 `doc.id` 和 `book.id`。

**Step 3: 获取文档正文**

```bash
curl -s "https://www.yuque.com/api/docs/{doc_id}?book_id={book_id}" \
  --cookie "_yuque_session=...; yuque_ctoken=...; acw_tc=..." \
  -H "User-Agent: Mozilla/5.0 ..." \
  -H "Referer: https://www.yuque.com/{namespace}/{repo}/{docslug}" \
  -H "x-requested-with: XMLHttpRequest"
```

响应 `data.content` 为 Lake 格式。保存为 `.html` 文件。

**Step 4: 转换**

```bash
python3 scripts/lake_to_markdown.py <lake_content.html> <output.md>
```

## Lake 格式要点

文档正文使用 Lake 格式（语雀内部的 HTML-like 富文本）。关键特征：

- **`<card>` 元素**：代码块/图表/图片以 `<card>` 存储，`value="data:..."` 属性经过 URL 编码。编码状态下所有 JSON 引号均为 `%22`，用 `[^"]*` 正则安全提取后 URL 解码再 JSON 解析：
  - `name="codeblock"` → ` ```lang\ncode\n``` `
  - `name="diagram"` → `![title](url)`
  - `name="image"` → `![alt](src)`
  - `name="hr"` → `---`
- **HTML 标签**：`<h1>`-`<h6>`、`<p>`、`<strong>`、`<em>`、`<code>`、`<a>`、`<ul>/<ol>/<li>`、`<blockquote>`、`<table>`
- **Lake 特有**：去除 `<span>`、`data-lake-id`/`id`、`<!doctype lake>`、`<meta>`

转换由 `scripts/lake_to_markdown.py` 处理，做的是纯正则替换，不依赖 HTML 解析器。

## 注意事项

- chrome-cli 的 `execute -t` 标志在某些版本不可靠，改用 `activate -t` + `execute`（无 `-t`）的方式
- 页面是 React SPA，`chrome-cli open` 后需等待 4-5 秒确保加载完成
- 同步 XHR（`XMLHttpRequest` with `false`）在浏览器中自动携带 HttpOnly Cookie，这是绕过 `document.cookie` 限制的关键
- Lake 格式可能被语雀更新，遇到新 card 类型时可能需要调整转换脚本
- 大文档（>100KB Lake 内容）注意 token 限制
- 图片仅保留 URL 引用，不下载
