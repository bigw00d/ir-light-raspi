#!/usr/bin/env python3
"""ir-ctl で受信した信号、または送信用の波形ファイルを復号して表示する。

使い方: ir-decode.py ファイル...      （ファイルを省くと標準入力）
対応: NEC、AEHA（DAIKIN を含む）。短いノイズは無視する。
"""
import re
import sys

MIN_BITS = 16


def signals(text):
    """[mark, space, mark, ...] のリストを、受信 1 回ごとに返す"""
    if re.search(r"^pulse \d+", text, re.M):
        yield [int(x) for x in re.findall(r"^(?:pulse|space) (\d+)", text, re.M)]
        return
    for line in text.splitlines():
        if re.match(r"\s*\+\d+ -\d+", line):
            yield [abs(int(x)) for x in re.findall(r"[+-]\d+", line)]


def frames(values):
    """5ms を超える無信号でフレームに分ける"""
    cur = []
    for i, v in enumerate(values):
        if i % 2 and v > 5000:
            yield cur
            cur = []
        else:
            cur.append(v)
    if cur:
        yield cur


def decode(f):
    if len(f) < 2 * MIN_BITS:
        return None
    head, space = f[0], f[1]
    if 7500 <= head <= 10500 and 3800 <= space <= 5200:
        kind, limit = "NEC", 1120
    elif 2600 <= head <= 4300 and 1200 <= space <= 2200:
        kind, limit = "AEHA", (head + space) / 12 * 2
    else:
        return None
    bits = [int(s > limit) for s in f[3::2]]
    data = [sum(b << k for k, b in enumerate(bits[i:i + 8]))
            for i in range(0, len(bits) - 7, 8)]
    if kind == "NEC":
        return "NEC 0x%08X" % int.from_bytes(bytes(data[:4]), "little")
    out = "AEHA " + " ".join("%02X" % b for b in data)
    if data[:3] == [0x11, 0xDA, 0x27]:
        ok = sum(data[:-1]) & 0xFF == data[-1]
        out += "  [DAIKIN 検査値 %s]" % ("OK" if ok else "NG")
    return out


def main():
    texts = [open(p, encoding="utf-8").read() for p in sys.argv[1:]] or [sys.stdin.read()]
    found = False
    for text in texts:
        for sig in signals(text):
            for f in frames(sig):
                r = decode(f)
                if r:
                    found = True
                    print(r)
    return 0 if found else 1


if __name__ == "__main__":
    sys.exit(main())
