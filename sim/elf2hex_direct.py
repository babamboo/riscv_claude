#!/usr/bin/env python3
"""
elf2hex_direct.py - ELFファイルを直接パースして $readmemh 対応HEXに変換する
objcopy 不要版

使い方:
  python3 elf2hex_direct.py <elf_dir> <hex_dir>
"""

import struct
import sys
import os
import glob


def parse_elf32(elf_path):
    """ELF32ファイルからLOADセグメントを抽出する"""
    with open(elf_path, "rb") as f:
        data = f.read()

    # ELFヘッダ検証
    if data[:4] != b'\x7fELF':
        raise ValueError(f"Not an ELF file: {elf_path}")

    ei_class = data[4]
    if ei_class != 1:
        raise ValueError(f"Not ELF32: {elf_path}")

    ei_data = data[5]
    if ei_data != 1:
        raise ValueError(f"Not little-endian: {elf_path}")

    # ELF32 ヘッダパース
    (e_type, e_machine, e_version, e_entry, e_phoff, e_shoff,
     e_flags, e_ehsize, e_phentsize, e_phnum, e_shentsize, e_shnum,
     e_shstrndx) = struct.unpack_from('<HHIIIIIHHHHHH', data, 16)

    segments = []
    for i in range(e_phnum):
        offset = e_phoff + i * e_phentsize
        (p_type, p_offset, p_vaddr, p_paddr, p_filesz, p_memsz,
         p_flags, p_align) = struct.unpack_from('<IIIIIIII', data, offset)

        # PT_LOAD = 1
        if p_type == 1 and p_filesz > 0:
            seg_data = data[p_offset:p_offset + p_filesz]
            segments.append({
                'vaddr': p_vaddr,
                'paddr': p_paddr,
                'data': seg_data,
                'filesz': p_filesz,
                'memsz': p_memsz,
            })

    return e_entry, segments


def segments_to_hex(segments, hex_path, base_addr=None):
    """LOADセグメントを $readmemh 形式で出力する（0ベースアドレス）"""
    if not segments:
        print(f"[WARN] No LOAD segments found")
        return 0

    # 最小アドレスを求める（通常 0x80000000）
    min_addr = min(s['paddr'] for s in segments)
    if base_addr is None:
        base_addr = min_addr

    # メモリイメージを構築
    max_end = max(s['paddr'] + s['memsz'] for s in segments)
    total_size = max_end - base_addr

    mem = bytearray(total_size)
    for seg in segments:
        offset = seg['paddr'] - base_addr
        mem[offset:offset + seg['filesz']] = seg['data']

    # 4バイト境界にパディング
    remainder = len(mem) % 4
    if remainder:
        mem += b'\x00' * (4 - remainder)

    num_words = len(mem) // 4

    with open(hex_path, 'w') as f:
        # 0ベースアドレス
        f.write("@00000000\n")
        for i in range(num_words):
            word = struct.unpack_from('<I', mem, i * 4)[0]
            f.write(f"{word:08x}\n")

    return num_words


def main():
    if len(sys.argv) < 3:
        print("使い方: python3 elf2hex_direct.py <elf_dir> <hex_dir>")
        sys.exit(1)

    elf_dir = sys.argv[1]
    hex_dir = sys.argv[2]

    os.makedirs(hex_dir, exist_ok=True)

    # rv32ui-p-* パターンのELFファイルを検索
    elf_files = []
    for f in sorted(os.listdir(elf_dir)):
        full = os.path.join(elf_dir, f)
        if f.startswith('rv32ui-p-') and '.' not in f and os.path.isfile(full):
            elf_files.append(full)

    if not elf_files:
        print(f"[ERROR] No rv32ui-p-* ELF files found in {elf_dir}")
        sys.exit(1)

    pass_count = 0
    fail_count = 0

    print("=" * 60)
    print(f" ELF -> HEX conversion (direct, no objcopy)")
    print(f"  Input:  {elf_dir}")
    print(f"  Output: {hex_dir}")
    print("=" * 60)

    for elf_path in elf_files:
        base = os.path.basename(elf_path)
        hex_path = os.path.join(hex_dir, base + '.hex')

        try:
            entry, segments = parse_elf32(elf_path)
            num_words = segments_to_hex(segments, hex_path)
            print(f"[OK]   {base}  ({num_words} words)")
            pass_count += 1
        except Exception as e:
            print(f"[FAIL] {base}  ({e})")
            fail_count += 1

    print()
    print("=" * 60)
    print(f"  PASS: {pass_count}  FAIL: {fail_count}")
    print(f"  Output: {hex_dir}")
    print("=" * 60)

    sys.exit(1 if fail_count > 0 else 0)


if __name__ == "__main__":
    main()
