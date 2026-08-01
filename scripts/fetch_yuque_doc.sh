#!/bin/bash
# Fetch a Yuque doc via chrome-cli + browser session (no manual cookies needed).
# Prerequisite: Chrome > View > Developer > "Allow JavaScript from Apple Events" enabled.
#               chrome-cli installed (brew install chrome-cli).
#
# Usage: bash fetch_yuque_doc.sh <yuque_url> <output_dir>
# Example: bash fetch_yuque_doc.sh https://www.yuque.com/ns/repo/docslug /tmp/out

set -e

YUQUE_URL="${1:?Usage: $0 <yuque_url> <output_dir>}"
OUTPUT_DIR="${2:?Usage: $0 <yuque_url> <output_dir>}"

mkdir -p "$OUTPUT_DIR"

# Parse URL: https://www.yuque.com/{namespace}/{repo}/{docslug}
NAMESPACE=$(echo "$YUQUE_URL" | sed -E -n 's|https?://www\.yuque\.com/([^/]*)/.*|\1|p')
REPO=$(echo "$YUQUE_URL" | sed -E -n 's|https?://www\.yuque\.com/[^/]*/([^/]*)/.*|\1|p')
DOCSLUG=$(echo "$YUQUE_URL" | sed -E -n 's|https?://www\.yuque\.com/[^/]*/[^/]*/([^/?]*).*|\1|p')

if [ -z "$NAMESPACE" ] || [ -z "$REPO" ] || [ -z "$DOCSLUG" ]; then
    echo "ERROR: Cannot parse URL: $YUQUE_URL" >&2
    echo "Expected: https://www.yuque.com/{namespace}/{repo}/{docslug}" >&2
    exit 1
fi

echo "[1/4] Opening doc page..."
chrome-cli open "$YUQUE_URL" 2>/dev/null
sleep 4  # Wait for page to load (SPA needs time)

# Get the active tab ID (should be the one we just opened)
TAB_INFO=$(chrome-cli info 2>&1)
TAB_ID=$(echo "$TAB_INFO" | grep "^Id:" | awk '{print $2}')
echo "  Tab ID: $TAB_ID"

echo "[2/4] Extracting doc metadata from page source..."
# Get page source and extract appData
PAGE_SOURCE=$(chrome-cli source -t "$TAB_ID" 2>&1)

DOC_ID=$(echo "$PAGE_SOURCE" | python3 -c "
import sys, re, json, urllib.parse
html = sys.stdin.read()
m = re.search(r'window\.appData\s*=\s*JSON\.parse\(decodeURIComponent\(\"([^\"]+)\"\)\)', html)
if m:
    data = json.loads(urllib.parse.unquote(m.group(1)))
    doc = data.get('doc', {})
    print(doc.get('id', ''))
" 2>&1)

BOOK_ID=$(echo "$PAGE_SOURCE" | python3 -c "
import sys, re, json, urllib.parse
html = sys.stdin.read()
m = re.search(r'window\.appData\s*=\s*JSON\.parse\(decodeURIComponent\(\"([^\"]+)\"\)\)', html)
if m:
    data = json.loads(urllib.parse.unquote(m.group(1)))
    book = data.get('book', {})
    print(book.get('id', ''))
" 2>&1)

DOC_TITLE=$(echo "$PAGE_SOURCE" | python3 -c "
import sys, re, json, urllib.parse
html = sys.stdin.read()
m = re.search(r'window\.appData\s*=\s*JSON\.parse\(decodeURIComponent\(\"([^\"]+)\"\)\)', html)
if m:
    data = json.loads(urllib.parse.unquote(m.group(1)))
    doc = data.get('doc', {})
    print(doc.get('title', 'untitled'))
" 2>&1)

if [ -z "$DOC_ID" ] || [ -z "$BOOK_ID" ]; then
    echo "ERROR: Could not extract doc_id/book_id from page source" >&2
    echo "  doc_id=$DOC_ID, book_id=$BOOK_ID" >&2
    exit 1
fi

echo "  Title: $DOC_TITLE"
echo "  Doc ID: $DOC_ID"
echo "  Book ID: $BOOK_ID"

echo "[3/4] Fetching doc body via browser API (HttpOnly cookies auto-included)..."
# Activate the tab first (chrome-cli execute -t is unreliable, but works on active tab)
chrome-cli activate -t "$TAB_ID" 2>/dev/null
sleep 1
# Use synchronous XHR in browser to call the internal API
API_RESPONSE=$(chrome-cli execute "
var xhr = new XMLHttpRequest();
xhr.open('GET', 'https://www.yuque.com/api/docs/$DOC_ID?book_id=$BOOK_ID', false);
xhr.setRequestHeader('x-requested-with', 'XMLHttpRequest');
xhr.send();
xhr.responseText;
" 2>&1)

# Extract the Lake content and metadata
echo "$API_RESPONSE" | python3 -c "
import sys, json
data = json.load(sys.stdin)
doc_data = data['data']
content = doc_data['content']
title = doc_data['title']
with open('$OUTPUT_DIR/doc_title.txt', 'w') as f:
    f.write(title)
with open('$OUTPUT_DIR/doc_content.html', 'w') as f:
    f.write(content)
print(f'  Content: {len(content)} chars')
print(f'  Title: {title}')
print(f'  Codeblocks: {doc_data.get(\"editor_meta\", \"\")}')
" 2>&1

echo "[4/4] Converting Lake format to Markdown..."
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
python3 "$SCRIPT_DIR/lake_to_markdown.py" \
    "$OUTPUT_DIR/doc_content.html" \
    "$OUTPUT_DIR/$DOC_TITLE.md" 2>&1

echo ""
echo "Done! Output: $OUTPUT_DIR/$DOC_TITLE.md"
