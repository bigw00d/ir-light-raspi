#!/bin/bash
# 送信用の波形を復号し、純正リモコンの記録（captures/）や既知のコードと比べる。
# ラズパイがなくても実行できる: bash tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
bash src/make-codes.sh "$T"
dec() { python3 tools/ir-decode.py "$1"; }
ng=0
check() { if [ "$2" = "$3" ]; then echo "OK  $1"; else echo "NG  $1"; ng=1; fi; }
aeha3() { printf '%s\n%s\n%s' "AEHA $1" "AEHA $1" "AEHA $1"; }

check koizumi-on          "$(dec "$T/koizumi-on")"          "$(dec captures/krh-tg-9a-on.txt)"
check koizumi-off         "$(dec "$T/koizumi-off")"         "NEC 0xFF006E80"
check nitori-on           "$(dec "$T/nitori-on")"           "$(aeha3 '13 17 52')"
check nitori-toggle       "$(dec "$T/nitori-toggle")"       "$(aeha3 '13 17 28')"
check daikin-small-heat23 "$(dec "$T/daikin-small-heat23")" "$(dec captures/arc478a114-heat23-on.txt)"
check daikin-small-off    "$(dec "$T/daikin-small-off")"    "$(dec captures/arc478a114-off.txt)"
check daikin-large-heat23 "$(dec "$T/daikin-large-heat23")" "$(dec captures/arc472a124-heat23-on.txt)"
check daikin-large-off    "$(dec "$T/daikin-large-off")"    "$(dec captures/arc472a124-off.txt)"
for f in "$T"/*; do
    # カーネルの送信上限（500ms）と、最後が pulse で終わることの確認
    us=$(awk '{ t += $2 } END { print t }' "$f")
    if [ "$us" -ge 500000 ] || ! tail -1 "$f" | grep -q '^pulse'; then echo "NG  形式: $f"; ng=1; fi
done
exit $ng
