# motion_test.ko / DTB の再ビルド & SDカード配置 手順書

対象: `motion_test.c`（HPS側 Linux カーネルモジュール）と device-tree をソースから再ビルドし、
DE10-Nano の SDカードに配置して動作確認するまでの手順。

**講義第7回（IoT7: デバイスドライバの開発）の手順をベースにしており、講義の `int_test.ko` を
ビルド・実行できた環境がそのまま使えます。** 講義との差分は
「int_test → motion_test に置き換わること」と「device-tree にマージする内容がこのプロジェクトの
`soc_system.dts` になること（+1箇所の compatible 修正）」だけです。

前提（講義第7回で構築済みのはずのもの）:
- WSL 上に Moodle 配布の `linux_socfpga-6.12.42.tar.gz` を展開した `linux-socfpga` ディレクトリがあり、
  `zImage` / `modules` のビルドが完了している
- SoC EDS のクロスコンパイル環境（`embedded_command_shell.sh`）が使える
- SDカードは講義で使った実習用のもの（boot用FATパーティション + Linux ext4パーティション）

---

## 0. 全体像

```
[このリポジトリ]                    [講義第7回の作業ディレクトリ（WSL）]
motion_test.c  ─────コピー────▶  motiontest/  ──make──▶  motion_test.ko ─┐
Makefile       ─────コピー────▶  （devtest と同じ構成）                  │
                                                                          ├──▶ SDカード
soc_system.dts ──マージ+1行修正─▶ linux-socfpga/…/socfpga_cyclone5.dtsi   │    (boot用FAT)
                                     │                                    │
                                     └─make(DTBコンパイル)─▶ …sockit.dtb ─┘
zImage: 講義でビルド済みのものをそのまま使う（再ビルド不要）
```

---

## 1. 【重要】device-tree マージ前に知っておくべきバグ

このリポジトリの `soc_system.dts`（Platform Designer の `soc_system.sopcinfo` から
sopc2dts で生成したもの）では、`motion_avalon_slave_0` ノードの `compatible` が

```
compatible = "unknown,unknown-1.0";
```

になっています。一方 `motion_test.c` のドライバは

```c
static struct of_device_id motion_driver_dt_ids[] = {
    { .compatible = "ov7670,motion-avalon-slave-1.0" },
    { /* end of table */ }
};
```

で待ち受けています。講義スライド25「デバイスドライバ データ構造の確認」の通り、
**この2つの文字列が完全一致しないとドライバとハードウェアが結びつかず、`probe()` が呼ばれません**
（`insmod` 自体は成功してしまうので気づきにくい）。

これは講義で dipsw_pio の compatible を `altr,pio-25.10` に書き換えて他のPIOと区別したの
（スライド17）と同じ話です。原因は Component Editor で `motion_avalon_slave` を作成した際に
Author（ベンダー）情報が空欄で、sopc2dts が正しい compatible を組み立てられなかったこと。
恒久対応は Platform Designer 側の設定修正ですが未実施なので、**当面は device-tree マージ時に
毎回手で修正します**（手順3に含めてあります）。

---

## 2. motion_test.ko のビルド（講義スライド21「デバイスドライバのビルド」相当）

### 2-1. ドライバ用ディレクトリを作る

講義で `linux-socfpga` の隣に `devtest` を作ったのと同じように、`motiontest` ディレクトリを
作り、このリポジトリの2ファイルをコピーします。

```bash
cd <linux-socfpgaのあるディレクトリ>
mkdir motiontest
cp <このリポジトリ>/motion_test.c <このリポジトリ>/Makefile motiontest/
```

配置はこうなります（`linux-socfpga` と `motiontest` が並ぶように）:

```
作業ディレクトリ/
├── linux-socfpga/
└── motiontest/
    ├── Makefile
    └── motion_test.c
```

### 2-2. クロスコンパイル環境に入る（講義スライド10と同じ）

```bash
QUARTUS_ROOTDIR_OVERRIDE=/mnt/c/altera_lite/25.1std/quartus/ /mnt/c/intelFPGA/20.1/embedded/embedded_command_shell.sh
```

（改行せず1行で。パスは自分の環境のインストール先に合わせる）

### 2-3. make

```bash
cd motiontest
make
```

`motion_test.ko` ができれば成功です。Makefile はカーネルソースが `../linux-socfpga` にある
前提になっているので、別の場所にある場合は `make KDIR=/path/to/linux-socfpga` としてください。

> **注意**: `linux-socfpga` 側で講義スライド10の
> `make CROSS_COMPILE=arm-linux-gnueabihf- ARCH=arm zImage` /
> `... modules` が完了していることが前提です（外部モジュールのビルドには
> カーネル本体のビルド生成物が必要）。講義第7回で `int_test.ko` をビルドできた
> ツリーならそのまま使えます。

---

## 3. device-tree の修正（講義スライド16〜17「Device-treeの用意/修正(1)」相当）

### 3-1. soc_system.dts の用意

このリポジトリに生成済みの `soc_system.dts` があるので、基本的にはそれをそのまま使えます。

Platform Designer 側（`soc_system.qsys`）を変更した場合のみ、講義スライド16と同じ方法で
再生成してください（クロスコンパイル環境で、このプロジェクトのディレクトリにて）:

```bash
sopc2dts.exe --input soc_system.sopcinfo --output soc_system.dts --type dts
```

### 3-2. socfpga_cyclone5.dtsi へのマージ

講義スライド17と同じ作業です。対象ファイル:

```
linux-socfpga/arch/arm/boot/dts/intel/socfpga/socfpga_cyclone5.dtsi
```

1. `soc_system.dts` から以下の範囲を丸ごとコピーする:
   ```
   hps_0_bridges: bridge@0xc0000000 {
       ….
   }; //end bridge@0xc0000000 (hps_0_bridges)
   ```
2. `socfpga_cyclone5.dtsi` の `soc { … }` の中に挿入する。
   **講義第7回で sample_fpga02 用の `hps_0_bridges` ブロックを既に挿入してある場合は、
   それを削除してこちらに差し替えてください**（同名ノードが2つあるとコンパイルできません）。
3. 挿入した範囲から `interrupt-parent` の行をすべて削除する（講義と同じ）。
4. **【手順1のバグ対応】** 挿入した範囲の中の `motion_avalon_slave_0: unknown@0x0 { ... }` にある
   ```
   compatible = "unknown,unknown-1.0";
   ```
   を
   ```
   compatible = "ov7670,motion-avalon-slave-1.0";
   ```
   に書き換える（講義で dipsw_pio を `altr,pio-25.10` に直したのと同じ位置づけの修正）。

> 講義スライド18〜19の `&i2c0`（加速度計）と `&gmac1`（Ethernet）の修正は
> `socfpga_cyclone5_sockit.dts` 側の話なので、講義第7回で修正済みのツリーを
> 使っていればそのまま生きています。追加作業は不要です。

### 3-3. DTB のコンパイル（講義スライド20と同じ）

```bash
cd linux-socfpga
make ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- CONFIG_DTB_SOURCE=arch/arm/boot/dts/intel/socfpga/socfpga_cyclone5_sockit.dts intel/socfpga/socfpga_cyclone5_sockit.dtb
```

（改行せず1行で）

生成物: `arch/arm/boot/dts/intel/socfpga/socfpga_cyclone5_sockit.dtb`

---

## 4. SDカードへのコピー（講義スライド22と同じ）

| ファイル | コピー元 | コピー先 |
|---|---|---|
| zImage | 講義でビルド済みのもの（`linux-socfpga/arch/arm/boot/zImage`） | boot用FATパーティション（講義で置き換え済みならそのまま） |
| DTB | `linux-socfpga/arch/arm/boot/dts/intel/socfpga/socfpga_cyclone5_sockit.dtb` | boot用FATパーティションに **`socfpga_cyclone5_de10_nano.dtb` という名前で**コピー（既存ファイルを置き換える。**元のファイルは別名で残しておく**） |
| ドライバ | `motiontest/motion_test.ko` | boot用FATパーティションにコピー |

---

## 5. 実行と動作確認（講義スライド23・31相当）

1. **FPGAの書き込み**: このプロジェクト（ov7670）の回路を Quartus Programmer から書き込む。
   講義と同じく、**電源を入れ直して再起動するたびに書き込みが必要**。
2. **ドライバの組み込み**:
   ```bash
   insmod /media/FAT/motion_test.ko
   ```
   （マウントポイントは環境に合わせる。`lsmod` で組み込み確認、`rmmod motion_test` で取り外し）
3. **dmesg でログ確認**:
   ```bash
   dmesg | tail -30
   ```
   - `motion_probe` に続いて `r->start = 0x...`, `irq = ...`, `STATUS: ...` などが出れば
     ドライバとハードウェアの結びつけ成功。
   - **`motion_probe` 系のログが一切出ない場合** → 手順3-2の compatible 修正漏れの可能性大。
     DTBが正しく置き換わっているかも確認（コピー先ファイル名・パーティション）。
   - `insmod` が `File exists` で失敗 → すでにロード済み。`rmmod motion_test` してから再実行。
4. **割り込みの確認**: カメラの前で手を振るなどして動きを起こすと
   ```
   motion_driver: irq=... count=... center=(x,y) dt=...ms velocity=(vx,vy)px/s
   ```
   が出力される（countがしきい値5000を超えたフレームのみ通知される仕様）。
   `cat /proc/interrupts` で `motion_driver` の行のカウントが増えていくことも確認できる。
   1秒間割り込みが無いと「速度計算用の座標をリセットします」のログが出るのは正常動作。

---

## 6. 何を変更したら何を再ビルドするか

| 変更 | 必要な作業 |
|---|---|
| `motion_test.c` を編集 | 手順2（make）→ `.ko` をSDカードへ再コピー |
| `soc_system.qsys`（Platform Designer）を変更 | Generate HDL → 手順3-1（sopc2dts）→ 3-2（マージ・compatible修正）→ 3-3（DTB）→ SDカードへ再コピー。FPGA回路の再コンパイル・書き込みも忘れずに |
| カーネル（`linux-socfpga`）を更新 | zImage/modules を再ビルド後、手順2をやり直し（vermagic 不一致防止のため `.ko` は必ず作り直す） |

> **vermagic について**: `.ko` は「どのカーネルソース・configでビルドしたか」が埋め込まれており、
> 実行中のカーネルと一致しないと `insmod` 時に `version magic mismatch` で拒否されます。
> 講義配布の同じ `linux-socfpga` ツリーでビルドしている限りは問題になりません。
