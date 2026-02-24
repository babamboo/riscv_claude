#!/usr/bin/env python3
"""
bin2hex.py - バイナリファイルを $readmemh 対応HEX形式に変換する

使い方:
  python bin2hex.py <input.bin> <output.hex> [--word-size 4]

word-size: メモリのワード幅（バイト単位）。32bitCPUは4を指定。
アドレスタグ (@address) 付きで出力するため、
メモリの開始アドレスが0x80000000でない場合も正しくロードされる。
"""

import argparse


def bin2hex(input_path: str, output_path: str, word_size: int = 4,
            base_addr: int = 0x80000000):
    with open(input_path, "rb") as f:
        data = f.read()

    if len(data) == 0:
        print(f"[WARN] 入力ファイルが空です: {input_path}")

    # word_size バイト境界にパディング
    remainder = len(data) % word_size
    if remainder:
        data += b'\x00' * (word_size - remainder)

    num_words = len(data) // word_size

    with open(output_path, "w") as f:
        # 開始アドレスをワード単位で記載
        word_addr = base_addr // word_size
        f.write(f"@{word_addr:08x}\n")

        for i in range(num_words):
            chunk = data[i * word_size:(i + 1) * word_size]
            value = int.from_bytes(chunk, byteorder='little')
            f.write(f"{value:08x}\n")

    print(f"[OK] {input_path} → {output_path}  "
          f"({num_words} words, base=0x{base_addr:08x})")


def main():
    parser = argparse.ArgumentParser(
        description="バイナリファイルを $readmemh 対応HEX形式に変換する")
    parser.add_argument("input",  help="入力バイナリファイル (.bin)")
    parser.add_argument("output", help="出力HEXファイル (.hex)")
    parser.add_argument("--word-size", type=int, default=4,
                        help="ワード幅（バイト）。デフォルト: 4")
    parser.add_argument("--base-addr", type=lambda x: int(x, 0),
                        default=0x80000000,
                        help="メモリ開始アドレス。デフォルト: 0x80000000")
    args = parser.parse_args()
    bin2hex(args.input, args.output, args.word_size, args.base_addr)


if __name__ == "__main__":
    main()
