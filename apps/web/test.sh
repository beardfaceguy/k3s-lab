#!/usr/bin/env bash
# Check the site through each node's address, without going through DNS:
#   ./test.sh NODE_ADDRESS [NODE_ADDRESS...]
# Every file must arrive byte for byte as it is in site/.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
(($#)) || { echo "usage: $0 NODE_ADDRESS..." >&2; exit 2; }
host=wint3rmute.com fails=0
body=$(mktemp); trap 'rm -f "$body"' EXIT

check() { # NAME EXPECTED ACTUAL
    if [[ $2 == "$3" ]]; then echo "ok    $1"; else echo "FAIL  $1: expected '$2', got '$3'"; fails=$((fails + 1)); fi
}
get() { curl -s -m 5 -o "$body" -w '%{http_code} %{content_type}' -H "Host: $host" "http://$1$2"; }

for node in "$@"; do
    check "$node /" "200 text/html" "$(get "$node" /)"
    check "$node / is index.html" "$(sha256sum <site/index.html)" "$(sha256sum <"$body")"
    check "$node /style.css" "200 text/css" "$(get "$node" /style.css)"
    check "$node /style.css contents" "$(sha256sum <site/style.css)" "$(sha256sum <"$body")"
    check "$node /main.js" "200 application/javascript" "$(get "$node" /main.js)"
    check "$node /main.js contents" "$(sha256sum <site/main.js)" "$(sha256sum <"$body")"
    got=$(get "$node" /no-such-page); check "$node missing page" 404 "${got%% *}"
    got=$(get "$node" /..data/index.html); check "$node hidden files stay hidden" 404 "${got%% *}"
done
echo "$fails failed"
((fails == 0))
