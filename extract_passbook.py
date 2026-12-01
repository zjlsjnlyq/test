#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""从活期储蓄帐页 TXT 中提取黄色字段，按红色表格输出一行一户。"""

from __future__ import annotations

import argparse
import csv
import re
from pathlib import Path

CTRL = re.compile(r"\x1b\[[0-9;]*[A-Za-z]|[\x0c\x0e\x0f]")

RE_ORG = re.compile(
    r"(?:中国信用合作|信用合作)[（(]([^)）]+)[)）]|中国信用合作[（(]([^)）]*)"
)
RE_HEADER = re.compile(
    r"户\s*名\s*[:：]\s*(.*?)\s+"
    r"帐\s*号\s*[:：]\s*(\S*)\s+"
    r"(?:印密状态\s*[:：]\s*(.*?)\s+)?"
    r"存折号码\s*[:：]\s*(\S*)"
)
RE_HEADER_ALT = re.compile(
    r"户\s*名\s*[:：]\s*(.*?)\s+"
    r"账\s*号\s*[:：]\s*(\S*)\s+"
    r"(?:印密状态\s*[:：]\s*(.*?)\s+)?"
    r"存折号码\s*[:：]\s*(\S*)"
)
# 表格竖线可能是 Unicode 盒线、竖线、全角竖线
RE_ROW = re.compile(
    r"[┃|｜]\s*(\d{8})\s*[┃|｜]\s*([^┃|｜]*?)\s*[┃|｜]\s*([^┃|｜]*?)\s*[┃|｜]\s*([^┃|｜]*?)\s*[┃|｜]\s*([^┃|｜]*?)\s*[┃|｜]"
)

HEADERS = ["序号", "机构", "户名", "帐号", "印密状态", "存折号码", "日期", "摘要", "余额"]
SKIP_NAME = ("提取结果", "新建文本文档", "extract_passbook")


def read_text_auto(path: Path) -> tuple[str, str]:
    data = path.read_bytes()
    markers = ("户名", "帐号", "账号", "中国信用", "存折号码", "活期储蓄", "储蓄帐页", "储蓄账页")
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


def parse_org(part: str) -> str:
    m = RE_ORG.search(part)
    if not m:
        return ""
    g = next((x for x in m.groups() if x), "")
    return re.sub(r"\s+", "", g.strip())


def extract_file(path: Path) -> tuple[list[dict], str]:
    raw, enc = read_text_auto(path)
    raw = clean(raw)
    parts = re.split(r"(?=中国信用合作)|(?=活期储蓄帐页)|(?=活期储蓄账页)", raw)
    if len(parts) <= 1:
        parts = re.split(r"(?=户\s*名\s*[:：])", raw)
    rows: list[dict] = []
    for part in parts:
        if not re.search(r"户\s*名\s*[:：]", part):
            continue
        org = parse_org(part)
        unified = part.replace("：", ":")
        hdr = RE_HEADER.search(unified) or RE_HEADER_ALT.search(unified)
        if not hdr:
            continue
        name, acct, seal, booklet = hdr.group(1), hdr.group(2), hdr.group(3), hdr.group(4)
        name = (name or "").strip()
        acct = (acct or "").strip()
        seal = (seal or "").strip()
        booklet = (booklet or "").strip()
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
    return rows, enc


def list_txt_files(inputs: list[Path]) -> list[Path]:
    files: list[Path] = []
    for p in inputs:
        if p.is_dir():
            files.extend(sorted(p.rglob("*.txt")))
            files.extend(sorted(p.rglob("*.TXT")))
        elif p.is_file():
            files.append(p)
    seen: set[Path] = set()
    out: list[Path] = []
    for f in files:
        rp = f.resolve()
        if rp in seen:
            continue
        if any(k in f.name for k in SKIP_NAME):
            continue
        seen.add(rp)
        out.append(f)
    return out


def collect(inputs: list[Path], verbose: bool = True) -> list[dict]:
    files = list_txt_files(inputs)
    print(f"扫描到 TXT {len(files)} 个")
    for f in files[:30]:
        print(f"  - {f}")
    if len(files) > 30:
        print(f"  ... 还有 {len(files) - 30} 个")

    out: list[dict] = []
    seq = 1
    for f in files:
        recs, enc = extract_file(f)
        if verbose:
            print(f"  [{enc}] {f.name}: {len(recs)} 户")
        if verbose and not recs:
            sample, _ = read_text_auto(f)
            sample = clean(sample)[:240].replace("\r", " ").replace("\n", " / ")
            print(f"    未能识别，文件开头: {sample}")
        for rec in recs:
            rec["序号"] = str(seq)
            seq += 1
            out.append(rec)
    return out


def write_table(rows: list[dict], dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    cols = HEADERS
    with dest.open("w", encoding="utf-8-sig", newline="") as f:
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
    ansi = dest.with_name(dest.stem + "_ANSI.txt")
    with ansi.open("w", encoding="gbk", newline="", errors="replace") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\r\n")
        w.writerow(cols)
        for r in rows:
            w.writerow([r.get(c, "") for c in cols])


def main() -> None:
    ap = argparse.ArgumentParser(description="提取活期储蓄帐页 TXT 为表格")
    ap.add_argument("paths", nargs="*", type=Path, default=[Path(".")])
    ap.add_argument("-o", "--output", type=Path, default=Path("新建文本文档.txt"))
    args = ap.parse_args()
    inputs = args.paths or [Path(".")]
    rows = collect(inputs)
    write_table(rows, args.output)
    print(f"共提取 {len(rows)} 户 -> {args.output}")
    print(f"ANSI(记事本可双击): {args.output.with_name(args.output.stem + '_ANSI.txt')}")
    if not rows:
        print("结果为 0：请确认 python 后面的文件夹就是帐页 TXT 所在目录。")
        print("命令示例: python extract_passbook.py D:\\laozhangye -o D:\\laozhangye\\新建文本文档.txt")


if __name__ == "__main__":
    main()
