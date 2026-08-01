#!/bin/bash
# Get yuque.com cookies from Chrome using chrome-cli (macOS only).
# Prerequisite: Chrome > View > Developer > "Allow JavaScript from Apple Events" must be enabled.
# Install chrome-cli: brew install chrome-cli (or compiled from source)
#
# Usage: bash get_yuque_cookies.sh
# Output: key=value lines for --cookie use

set -e

# Ensure chrome-cli is available
if ! command -v chrome-cli &>/dev/null; then
    echo "ERROR: chrome-cli not found. Install: brew install chrome-cli" >&2
    exit 1
fi

# Find or open a yuque tab, then read cookies via JS
RESULT=$(chrome-cli execute '
(function() {
    var cookies = document.cookie.split("; ");
    var result = [];
    for (var i = 0; i < cookies.length; i++) {
        var parts = cookies[i].split("=");
        if (parts[0] === "_yuque_session" || parts[0] === "yuque_ctoken" || parts[0] === "acw_tc") {
            result.push(parts[0] + "=" + parts[1]);
        }
    }
    return result.join("\n");
})();
' 2>&1)

if [ -z "$RESULT" ]; then
    # JS execution failed - likely Apple Events not enabled
    # Open yuque dashboard and try to get cookies from page source
    chrome-cli open 'https://www.yuque.com/dashboard' 2>/dev/null
    sleep 3

    # Retry JS execution
    RESULT=$(chrome-cli execute '
(function() {
    var cookies = document.cookie.split("; ");
    var result = [];
    for (var i = 0; i < cookies.length; i++) {
        var parts = cookies[i].split("=");
        if (parts[0] === "_yuque_session" || parts[0] === "yuque_ctoken" || parts[0] === "acw_tc") {
            result.push(parts[0] + "=" + parts[1]);
        }
    }
    return result.join("\n");
})();
' 2>&1)

    if [ -z "$RESULT" ]; then
        echo "ERROR: Cannot read cookies. Enable: Chrome > View > Developer > Allow JavaScript from Apple Events" >&2
        echo "HINT: Or provide cookies manually: _yuque_session, yuque_ctoken, acw_tc" >&2
        exit 1
    fi
fi

echo "$RESULT"
