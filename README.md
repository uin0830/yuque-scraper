# yuque-scraper

一键抓取语雀（yuque.com）文章并保存为 Markdown 文件。

## 前置条件

- macOS + Google Chrome
- Chrome 已登录语雀
- Chrome → 查看 → 开发者 → 勾选「允许 Apple 事件中的 JavaScript」
- [chrome-cli](https://github.com/prasmussen/chrome-cli) 已安装

## 使用

```bash
bash scripts/fetch_yuque_doc.sh "https://www.yuque.com/namespace/repo/docslug" ./output/
```

脚本自动通过浏览器会话调语雀内部 API，无需手动复制 Cookie。

## 文件

- `scripts/fetch_yuque_doc.sh` — 一键自动抓取
- `scripts/get_yuque_cookies.sh` — 单独提取 Cookie
- `scripts/lake_to_markdown.py` — Lake 格式 → Markdown 转换器
