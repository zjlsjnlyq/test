#!/usr/bin/env bash
# Recover / inspect Safari incomplete ".download" packages on macOS.
# Default: list package contents. With --extract: copy the payload out.
set -euo pipefail

usage() {
  cat <<'EOF'
用法:
  Recover-SafariDownload.sh [选项] <path-to-something.download> [...]

选项:
  --extract          将包内目标文件复制到输出目录（默认：.download 同级目录）
  --out <dir>        指定提取输出目录（需配合 --extract）
  --force            提取时若目标已存在则覆盖
  -h, --help         显示帮助

说明:
  Safari 的 .download 是 Package（目录）。本脚本只检查/复制，不删除原包，
  也不修改 Safari 配置。提取后请自行校验文件完整性。
EOF
}

EXTRACT=0
FORCE=0
OUT_DIR=""
PATHS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --extract) EXTRACT=1; shift ;;
    --out)
      [[ $# -ge 2 ]] || { echo "错误: --out 需要目录参数" >&2; exit 2; }
      OUT_DIR=$2
      shift 2
      ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage; exit 0 ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do PATHS+=("$1"); shift; done
      break
      ;;
    -*)
      echo "未知选项: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      PATHS+=("$1")
      shift
      ;;
  esac
done

if [[ ${#PATHS[@]} -eq 0 ]]; then
  usage >&2
  exit 2
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "警告: 当前不是 macOS。脚本仍会按目录包处理，但 Safari 行为仅适用于 Darwin。" >&2
fi

human_size() {
  local bytes=$1
  if command -v numfmt >/dev/null 2>&1; then
    numfmt --to=iec --suffix=B "$bytes" 2>/dev/null && return
  fi
  awk -v b="$bytes" 'BEGIN {
    split("B KB MB GB TB", u, " ");
    s = b + 0;
    i = 1;
    while (s >= 1024 && i < 5) { s /= 1024; i++ }
    printf "%.1f%s\n", s, u[i]
  }'
}

is_payload_candidate() {
  local name=$1
  case "$name" in
    Info.plist|*.plist|.DS_Store|__MACOSX) return 1 ;;
  esac
  return 0
}

inspect_one() {
  local pkg=$1
  local abs
  abs=$(cd "$(dirname "$pkg")" && pwd)/$(basename "$pkg")

  echo "==== $abs"

  if [[ ! -e "$abs" ]]; then
    echo "状态: 不存在"
    echo
    return 1
  fi

  if [[ ! -d "$abs" ]]; then
    echo "状态: 存在但不是目录/包（可能不是 Safari .download Package）"
    echo "类型: $(file -b "$abs" 2>/dev/null || echo unknown)"
    echo
    return 1
  fi

  if [[ "$abs" != *.download ]]; then
    echo "警告: 路径不以 .download 结尾，仍按包目录处理"
  fi

  local pkg_size
  pkg_size=$(du -sk "$abs" 2>/dev/null | awk '{print $1 * 1024}')
  echo "包大小约: $(human_size "${pkg_size:-0}")"

  echo "包内条目:"
  local -a payloads=()
  local entry size
  # Include hidden files except . and ..
  while IFS= read -r -d '' entry; do
    local base
    base=$(basename "$entry")
    if [[ -d "$entry" ]]; then
      size=$(du -sk "$entry" 2>/dev/null | awk '{print $1 * 1024}')
      echo "  [dir]  $base  ($(human_size "${size:-0}"))"
    else
      size=$(stat -f%z "$entry" 2>/dev/null || stat -c%s "$entry" 2>/dev/null || echo 0)
      echo "  [file] $base  ($(human_size "${size:-0}"))"
      if is_payload_candidate "$base"; then
        payloads+=("$entry")
      fi
    fi
  done < <(find "$abs" -mindepth 1 -maxdepth 1 -print0 | sort -z)

  if [[ ${#payloads[@]} -eq 0 ]]; then
    echo "结论: 未发现可提取的目标文件（下载可能尚未写入，或布局异常）"
    echo
    return 1
  fi

  echo "候选目标文件数: ${#payloads[@]}"
  local p
  for p in "${payloads[@]}"; do
    size=$(stat -f%z "$p" 2>/dev/null || stat -c%s "$p" 2>/dev/null || echo 0)
    if [[ "${size:-0}" -eq 0 ]]; then
      echo "  - $(basename "$p"): 大小为 0，基本可判定未下完"
    else
      echo "  - $(basename "$p"): 可尝试提取后校验（大小非 0 不代表完整）"
    fi
  done

  if [[ "$EXTRACT" -eq 1 ]]; then
    local dest_root
    if [[ -n "$OUT_DIR" ]]; then
      dest_root=$OUT_DIR
    else
      dest_root=$(dirname "$abs")
    fi
    mkdir -p "$dest_root"

    for p in "${payloads[@]}"; do
      local dest="$dest_root/$(basename "$p")"
      if [[ -e "$dest" && "$FORCE" -ne 1 ]]; then
        echo "跳过提取（已存在）: $dest  （加 --force 可覆盖）"
        continue
      fi
      cp -p "$p" "$dest"
      echo "已提取: $dest"
    done
    echo "提示: 请校验完整性后再打开；确认无误后可手动删除原 .download 包"
  else
    echo "提示: 加 --extract 可将候选文件复制出来"
  fi
  echo
}

rc=0
for pkg in "${PATHS[@]}"; do
  if ! inspect_one "$pkg"; then
    rc=1
  fi
done
exit "$rc"
