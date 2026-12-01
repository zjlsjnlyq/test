#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从活期储蓄帐页 TXT 中提取黄色字段，按红色表格输出一行一户。"""

from __future__ import annotations

import argparse
import csv
import re
from pathlib import Path

# 去掉打印控制符、分页符
CTRL = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|[\x0c\x0e\x0f]")

RE_ORG = re.compile(r"中国信用合作[（(]([^)）]+)[)）]")
RE_HEADER = re.compile(
    r"户名:\s*(.*?)\s+"
    r"帐号:\s*(\S*)\s+"
    r"印密状态:\s*(.*?)\s+"
    r"存折号码:\s*(\S*)"
)
# 明细行：日期(8位) + 摘要 + 借方 + 贷方 + 余额 + 利息 + 操作员
RE_ROW = re.compile(
    r"┃\s*(\d{8})\s*┃\s*([^┃]*?)\s*┃\s*([^┃]*?)\s*┃\s*([^┃]*?)\s*┃\s*([^┃]*?)\s*┃"
)

HEADERS = ["序号", "机构", "户名", "帐号", "印密状态", "存折号码", "日期", "摘要", "余额"]


def read_text_auto(path: Path) -> tuple[str, str]:
    """按内容识别编码。记事本默认按 ANSI(GBK) 打开，UTF-8 无 BOM 会乱码。"""
    data = path.read_bytes()
    markers = ("户名", "帐号", "中国信用", "存折号码", "活期储蓄")
    best_text, best_enc, best_score = None, "gb18030", -1
    for enc in ("utf-8-sig", "utf-8", "gb18030", "gbk"):
        try:
            text = data.decode(enc)
        except UnicodeDecodeError:
            continue
        score = sum(text.count(m) for m in markers)
        if score > best_score:
            best_text, best_enc, best_score = text, enc, score
    if best_text is None:
        return data.decode("gb18030", errors="replace"), "gb18030"
    return best_text, best_enc


def clean(text: str) -> str:
    return CTRL.sub("", text)


def parse_amount(raw: str) -> str:
    s = (raw or "").strip().replace(",", "").replace("，", "")
    if not s:
        return ""
    try:
        n = float(s)
        if n == int(n):
            return str(int(n))
        return f"{n:.2f}".rstrip("0").rstrip(".")
    except ValueError:
        return s


def extract_file(path: Path) -> list[dict]:
    raw, _enc = read_text_auto(path)
    raw = clean(raw)
    parts = re.split(r"(?=中国信用合作)", raw)
    rows: list[dict] = []
    for part in parts:
        if "户名:" not in part and "户名：" not in part:
            continue
        org_m = RE_ORG.search(part)
        org = re.sub(r"\s+", "", org_m.group(1).strip()) if org_m else ""
        hdr = RE_HEADER.search(part.replace("：", ":"))
        if not hdr:
            continue
        name, acct, seal, booklet = (x.strip() for x in hdr.groups())
        first = RE_ROW.search(part)
        date = summary = balance = ""
        if first:
            date = first.group(1).strip()
            summary = first.group(2).strip()
            balance = parse_amount(first.group(5))
        rows.append(
            {
                "机构": org,
                "户名": name,
                "帐号": acct,
                "印密状态": seal,
                "存折号码": booklet,
                "日期": date,
                "摘要": summary,
                "余额": balance,
                "来源文件": path.name,
            }
        )
    return rows


def collect(inputs: list[Path]) -> list[dict]:
    files: list[Path] = []
    for p in inputs:
        if p.is_dir():
            files.extend(sorted(p.glob("*.txt")))
            files.extend(sorted(p.glob("*.TXT")))
        elif p.is_file():
            files.append(p)
    seen: set[Path] = set()
    out: list[dict] = []
    seq = 1
    for f in files:
        rp = f.resolve()
        if rp in seen or f.name.startswith("提取"):
            continue
        seen.add(rp)
        for rec in extract_file(f):
            rec["序号"] = str(seq)
            seq += 1
            out.append(rec)
    return out


def write_table(rows: list[dict], dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    cols = HEADERS
    # 制表符分隔，Excel 可直接打开；同时写一份 | 线表格方便预览
    tsv = dest
    with tsv.open("w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\r\n")
        w.writerow(cols)
        for r in rows:
            w.writerow([r.get(c, "") for c in cols])

    preview = dest.with_name(dest.stem + "_预览.txt")
    widths = {c: max(len(c), max((len(str(r.get(c, ""))) for r in rows), default=0)) for c in cols}
    def fmt(row: dict | None) -> str:
        src = {c: c for c in cols} if row is None else row
        return "| " + " | ".join(str(src.get(c, "")).ljust(widths[c]) for c in cols) + " |"

    lines = [fmt(None), "|" + "|".join("-" * (widths[c] + 2) for c in cols) + "|"]
    lines.extend(fmt(r) for r in rows)
    preview.write_text("\n".join(lines) + "\n", encoding="utf-8-sig")
    # 中文 Windows 记事本/老 Excel 双击常用 ANSI(GBK)
    ansi = dest.with_name(dest.stem + "_ANSI.txt")
    with ansi.open("w", encoding="gbk", newline="", errors="replace") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\r\n")
        w.writerow(cols)
        for r in rows:
            w.writerow([r.get(c, "") for c in cols])


def main() -> None:
    ap = argparse.ArgumentParser(description="提取活期储蓄帐页 TXT 为表格")
    ap.add_argument("paths", nargs="*", type=Path, default=[Path("samples")])
    ap.add_argument("-o", "--output", type=Path, default=Path("output/提取结果.txt"))
    args = ap.parse_args()
    rows = collect(args.paths or [Path("samples")])
    write_table(rows, args.output)
    print(f"共提取 {len(rows)} 户 -> {args.output}")
    print(f"ANSI(记事本可双击): {args.output.with_name(args.output.stem + '_ANSI.txt')}")


if __name__ == "__main__":
    main()
