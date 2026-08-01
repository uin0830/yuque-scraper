#!/usr/bin/env python3
"""
Convert Yuque Lake format HTML content to Markdown.

Lake format is Yuque's internal rich-text format. It consists of:
  - Standard HTML tags (h1-h6, p, strong, em, a, ul/ol/li, table, blockquote, etc.)
  - <card> elements with URL-encoded JSON data for code blocks, diagrams, images, etc.
  - Lake-specific attributes (data-lake-id, id) and wrappers (<span>, <meta>)

Usage:
  python3 lake_to_markdown.py <input_lake.html> <output.md>
  python3 lake_to_markdown.py <input_lake.html>  # prints to stdout
"""

import sys
import re
import json
import urllib.parse
from html import unescape as html_unescape


def extract_cards_and_convert(content: str) -> str:
    """
    Extract <card> elements from Lake content and replace with Markdown.

    Cards in Lake format have URL-encoded JSON in their value="data:..." attribute.
    Since all JSON quotes are %22 in encoded form, we can safely use [^"]* to match
    the entire value before URL-decoding.
    """
    result = []
    pos = 0

    for m in re.finditer(r'<card\s[^>]*?>', content):
        full_tag = m.group(0)
        start = m.start()

        # Add text before this card
        result.append(content[pos:start])
        pos = m.end()

        # Handle paired </card> tags (some cards are not self-closing)
        if not full_tag.endswith('/>'):
            close_pos = content.find('</card>', pos)
            if close_pos >= 0:
                full_tag = content[start:close_pos + len('</card>')]
                pos = close_pos + len('</card>')

        # Extract card name
        name_m = re.search(r'name="([^"]*)"', full_tag)
        card_name = name_m.group(1) if name_m else 'unknown'

        # Extract URL-encoded value
        val_m = re.search(r'value="data:([^"]*)"', full_tag)

        if val_m:
            encoded = val_m.group(1)
            decoded = urllib.parse.unquote(encoded)
            try:
                data = json.loads(decoded)
                result.append(_card_to_markdown(card_name, data))
            except json.JSONDecodeError:
                result.append(f'[card:{card_name}]')
        elif card_name == 'hr':
            result.append('\n---\n')
        else:
            result.append('')

    result.append(content[pos:])
    return ''.join(result)


def _card_to_markdown(name: str, data: dict) -> str:
    """Convert a single card element to Markdown."""
    if name == 'codeblock':
        code = data.get('code', '')
        mode = data.get('mode', '')
        lang = '' if mode == 'plain' else mode
        return f'\n```{lang}\n{code}\n```\n'
    elif name == 'diagram':
        url = data.get('url', '')
        title = data.get('title', '')
        if url:
            return f'\n![{title}]({url})\n'
        return ''
    elif name == 'image':
        src = data.get('src', '')
        alt = data.get('title', data.get('alt', ''))
        return f'\n![{alt}]({src})\n'
    elif name == 'hr':
        return '\n---\n'
    return ''


def _convert_table(match: re.Match) -> str:
    """Convert HTML <table> to Markdown table."""
    rows = re.findall(r'<tr[^>]*>(.*?)</tr>', match.group(0), re.DOTALL)
    md_rows = []
    for ri, row in enumerate(rows):
        cells = re.findall(r'<t[dh][^>]*>(.*?)</t[dh]>', row, re.DOTALL)
        cells = [re.sub(r'<[^>]+>', '', c).strip() for c in cells]
        if not cells:
            continue
        md_rows.append('| ' + ' | '.join(cells) + ' |')
        if ri == 0:
            md_rows.append('| ' + ' | '.join(['---'] * len(cells)) + ' |')
    return '\n' + '\n'.join(md_rows) + '\n'


def _blockquote_convert(match: re.Match) -> str:
    """Convert HTML <blockquote> to Markdown blockquote."""
    inner = match.group(1)
    lines = [l for l in inner.strip().split('\n') if l.strip()]
    if not lines:
        return '\n'
    return '\n> ' + '\n> '.join(lines) + '\n'


def lake_to_markdown(content: str) -> str:
    """Convert Lake format HTML content to Markdown."""

    # Phase 1: Replace <card> elements with Markdown equivalents
    content = extract_cards_and_convert(content)

    # Phase 2: Remove Lake-specific elements and attributes
    content = re.sub(r'<!doctype[^>]*>', '', content)
    content = re.sub(r'<meta[^>]*/?>', '', content)
    content = re.sub(r'\s*(?:data-lake-id|id)="[^"]*"', '', content)
    content = re.sub(r'</?span[^>]*>', '', content)

    # Phase 3: Convert HTML to Markdown
    # Tables (before headings to avoid interfering)
    content = re.sub(r'<table[^>]*>.*?</table>', _convert_table, content, flags=re.DOTALL)

    # Headings
    for i in range(1, 7):
        content = re.sub(
            rf'<h{i}[^>]*>(.*?)</h{i}>',
            r'\n\n' + '#' * i + r' \1\n',
            content,
        )

    # Inline formatting
    content = re.sub(r'<strong[^>]*>(.*?)</strong>', r'**\1**', content)
    content = re.sub(r'<b[^>]*>(.*?)</b>', r'**\1**', content)
    content = re.sub(r'<em[^>]*>(.*?)</em>', r'*\1*', content)
    content = re.sub(r'<i[^>]*>(.*?)</i>', r'*\1*', content)
    content = re.sub(r'<code[^>]*>(.*?)</code>', r'`\1`', content)
    content = re.sub(r'<del[^>]*>(.*?)</del>', r'~~\1~~', content)
    content = re.sub(r'<s[^>]*>(.*?)</s>', r'~~\1~~', content)

    # Links
    content = re.sub(r'<a[^>]*href="([^"]*)"[^>]*>(.*?)</a>', r'[\2](\1)', content)

    # Lists
    content = re.sub(r'<li[^>]*>(.*?)</li>', r'- \1\n', content)
    content = re.sub(r'</?[ou]l[^>]*>', '\n', content)

    # Blockquotes
    content = re.sub(
        r'<blockquote[^>]*>(.*?)</blockquote>',
        _blockquote_convert,
        content,
        flags=re.DOTALL,
    )

    # Paragraphs
    content = re.sub(r'<p[^>]*>(.*?)</p>', r'\n\1\n', content)

    # Line breaks
    content = re.sub(r'<br\s*/?>', '\n', content)

    # Remove any remaining HTML tags
    content = re.sub(r'<[^>]+>', '', content)

    # Phase 4: Post-processing
    content = html_unescape(content)

    # Collapse 3+ blank lines to 2
    content = re.sub(r'\n{3,}', '\n\n', content)

    # Strip leading/trailing whitespace
    content = content.strip()

    return content


def main():
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <input_lake.html> [output.md]")
        sys.exit(1)

    input_path = sys.argv[1]
    output_path = sys.argv[2] if len(sys.argv) > 2 else None

    with open(input_path, 'r', encoding='utf-8') as f:
        lake_content = f.read()

    markdown = lake_to_markdown(lake_content)

    if output_path:
        with open(output_path, 'w', encoding='utf-8') as f:
            f.write(markdown)
        print(f"Saved: {output_path} ({len(markdown)} chars)")
    else:
        print(markdown)


if __name__ == '__main__':
    main()
