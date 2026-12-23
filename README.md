# ir-light-raspi

Raspberry Pi から赤外線で照明・エアコンを操作するソフト。コマンド 1 つで送信できる。

M5Stack（ESP32）版の [ir-light](https://github.com/bigw00d/ir-light) で解析したコードを使い、Raspberry Pi 向けに作り直したもの。送受信にはカーネルの `pwm-ir-tx` / `gpio-ir` と `ir-ctl` を使う。

## 操作対象

| 機器 | コマンド | 動作 | 実機確認 |
|---|---|---|---|
| コイズミ照明 `KRH-TG-9A` | `koizumi-on` / `koizumi-off` | 全灯 / 消灯 | 済み |
| DAIKIN `ARC478A114`（小型エアコン） | `daikin-small-heat23` / `daikin-small-off` | 暖房 23℃ / 停止 | 済み |
| DAIKIN `ARC472A124`（大型エアコン） | `daikin-large-heat23` / `daikin-large-off` | 暖房 23℃ / 停止 | 運転のみ済み（※） |
| ニトリ照明 `CI01/CI02/CI03専用` | `nitori-on` / `nitori-toggle` | 全灯 / 電源の切り替え | Raspberry Pi からは未確認（M5Stack では確認済み） |

※ 大型用の信号を送ると、**近くの小型エアコンも動く**。純正リモコンでも同じように混信する。大型は近くから送ったときだけ動作した。

## 動作環境

- Raspberry Pi 3 Model B、Raspberry Pi OS Lite 64-bit（Debian 13 trixie）で確認
- `ir-ctl`（`v4l-utils` パッケージ）
- PWM を送信に使うため、**アナログ音声出力は無効になる**

## 配線

| 機能 | GPIO | 物理ピン |
|---|---|---|
| IR 送信 | GPIO18 | 12 |
| IR 送信の電源（5V / GND） | - | 2 / 14 |
| IR 受信 | GPIO23 | 16 |
| IR 受信の電源（**3.3V** / GND） | - | 1 / 9 |

**M5Stack 版の回路とは抵抗の値が違う。** 詳しくは [docs/wiring.md](docs/wiring.md) を参照。

## 導入

```bash
sudo apt install v4l-utils git
git clone https://github.com/bigw00d/ir-light-raspi.git
cd ir-light-raspi
sudo bash install.sh
sudo reboot
```

- 操作できるのは `sudo` を実行したユーザー。変えるときは `sudo bash install.sh --user ユーザー名`
- `/boot/firmware/config.txt` を書き換える。元の内容は `config.txt.before-ir-light` に残る
- 元に戻すときは `sudo bash install.sh --uninstall`

## 使い方

```bash
ir-light koizumi-on
ir-light            # コマンドの一覧を表示
```

続けて送ると機器が 2 つ目を取りこぼすことがあるため、3 秒ほど空ける。

```bash
ir-light koizumi-off; sleep 3; ir-light koizumi-on
```

## リモコンの読み取り

```bash
sudo stdbuf -oL ir-ctl -d /dev/lirc-rx --timeout=100000 --receive | tee signal.txt
```

リモコンのボタンを押し、数秒待って `Ctrl+C` で止める。記録は次で復号できる。

```bash
python3 tools/ir-decode.py signal.txt
```

`+115 -107520` のような短い数字だけの行は、照明などによるノイズ。

## コマンドの追加

1. リモコンを読み取り、`docs/ir-codes.md` に記録する
2. `src/make-codes.sh` に波形を追加する（ファイル名がコマンド名になる）
3. `bash tests/run.sh` で確認し、`sudo bash install.sh` で更新する（再起動は不要）

## 仕組みと権限

- 送信は専用ユーザー `irlight` で行う。ログインはできず、`video` グループにも入れないので、カメラには触れない
- 操作するユーザーが `irlight` として実行できるのは、登録したコマンドだけ
- ネットワークの待ち受けはない

## 構成

- `install.sh` … 導入・更新・取り消し
- `src/` … 送信プログラム、波形の作成、udev ルール
- `tools/ir-decode.py` … 受信した信号の復号（NEC / AEHA / DAIKIN）
- `captures/` … 純正リモコンの受信記録
- `tests/run.sh` … 送信波形と受信記録の照合（Raspberry Pi がなくても実行できる）
- `docs/` … 配線と赤外線コード

## 今後

- [ ] ニトリ照明を Raspberry Pi から確認
- [ ] 冷房や温度変更など、DAIKIN のほかの操作
- [ ] スマホなどからの操作
- [ ] 人感センサー（SB412A）との連動
