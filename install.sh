#!/bin/bash
# Raspberry Pi に赤外線の送受信機能を追加する
#
#   sudo bash install.sh [--user 操作するユーザー]   導入・更新
#   sudo bash install.sh --uninstall                 元に戻す
#
# 自動では再起動しない。config.txt の変更は次の起動から有効。
set -euo pipefail

TX_GPIO=18        # PWM0。変更するときは pwm-ir-tx の対応ピンを確認すること
RX_GPIO=23
CONF=/boot/firmware/config.txt
OVL=/boot/firmware/overlays
LIB=/usr/local/lib/ir-light
BIN=/usr/local/bin/ir-light
UDEV=/etc/udev/rules.d/71-ir-light.rules
SUDOERS=/etc/sudoers.d/ir-light
SVCUSER=irlight
BEGIN='# >>> ir-light >>>'
END='# <<< ir-light <<<'
SRC=$(cd "$(dirname "$0")" && pwd)/src

die() { echo "エラー: $*" >&2; exit 1; }

strip_block() {   # 前回このスクリプトが追記した部分だけを取り除く
    sed -i "/^${BEGIN}\$/,/^${END}\$/d" "$CONF"
}

[ "$(id -u)" = 0 ] || die "sudo を付けて実行してください"
[ -f "$CONF" ] || die "$CONF がありません"

OPERATOR=${SUDO_USER:-}
case "${1:-}" in
    "") ;;
    --user) OPERATOR=${2:-} ;;
    --uninstall)
        strip_block
        rm -f "$UDEV" "$SUDOERS" "$BIN"
        rm -rf "$LIB"
        udevadm control --reload || true
        if id "$SVCUSER" >/dev/null 2>&1; then userdel "$SVCUSER"; fi
        echo "元に戻しました。次の起動から赤外線は無効になります。"
        exit 0 ;;
    *) die "不明な引数: $1" ;;
esac

# ---- 事前確認（ここまでは何も変更しない） ----
[[ $OPERATOR =~ ^[a-z_][a-z0-9_-]*$ && $OPERATOR != root ]] ||
    die "操作するユーザーを --user で指定してください"
id "$OPERATOR" >/dev/null 2>&1 || die "ユーザー $OPERATOR がありません"
for o in pwm-ir-tx gpio-ir; do
    [ -f "$OVL/$o.dtbo" ] || die "$OVL/$o.dtbo がありません"
done
for c in ir-ctl flock sudo visudo udevadm; do
    command -v "$c" >/dev/null || die "$c が見つかりません（ir-ctl は v4l-utils に入っています）"
done

[ -e "$CONF.before-ir-light" ] || cp "$CONF" "$CONF.before-ir-light"

# ---- 専用ユーザー（ログイン不可、video グループには入れない） ----
id "$SVCUSER" >/dev/null 2>&1 ||
    useradd --system --user-group --no-create-home --home-dir /nonexistent \
            --shell /usr/sbin/nologin "$SVCUSER"

# ---- プログラムと波形 ----
rm -rf "$LIB/codes"
install -d -m 755 "$LIB" "$LIB/codes"
install -m 755 "$SRC/ir-send" "$LIB/ir-send"
install -m 755 "$SRC/ir-light" "$BIN"
bash "$SRC/make-codes.sh" "$LIB/codes"
chmod 644 "$LIB"/codes/*

# ---- 操作するユーザーが irlight として実行できるのは、登録したコマンドだけ ----
TMP=$(mktemp)
trap 'rm -f "$TMP"' EXIT
for f in "$LIB"/codes/*; do
    echo "$OPERATOR ALL=($SVCUSER) NOPASSWD: $LIB/ir-send $(basename "$f")"
done > "$TMP"
visudo -cf "$TMP" >/dev/null || die "sudoers の検査に失敗しました"
install -m 440 -o root -g root "$TMP" "$SUDOERS"

# ---- デバイスの権限と固定名 ----
install -m 644 "$SRC/71-ir-light.rules" "$UDEV"
udevadm control --reload || true
udevadm trigger --action=change --subsystem-match=lirc || true

# ---- 起動設定 ----
strip_block
[ -z "$(tail -c1 "$CONF")" ] || echo >> "$CONF"
cat >> "$CONF" <<EOF
$BEGIN
[all]
dtparam=audio=off
dtoverlay=pwm-ir-tx,gpio_pin=$TX_GPIO
dtoverlay=gpio-ir,gpio_pin=$RX_GPIO
$END
EOF

echo "導入しました（送信 GPIO$TX_GPIO、受信 GPIO$RX_GPIO、操作するユーザー $OPERATOR）。"
echo "初めて導入したときは、再起動すると有効になります。"
echo "元の設定の控え: $CONF.before-ir-light"
