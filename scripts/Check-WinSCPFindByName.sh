#!/usr/bin/env bash
# WinSCP find-by-name quick checklist (read-only guidance).
# Usage: ./scripts/Check-WinSCPFindByName.sh
set -euo pipefail

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok() { printf '  [OK] %s\n' "$*"; }
tip() { printf '  [·] %s\n' "$*"; }
ask() {
  local prompt="$1"
  local reply
  while true; do
    read -r -p "  ${prompt} [y/n]: " reply
    case "${reply}" in
      [Yy]*) return 0 ;;
      [Nn]*) return 1 ;;
      *) printf '  请输入 y 或 n。\n' ;;
    esac
  done
}

bold "WinSCP 按名字查找 — 路径选择"
printf '本脚本只帮助选对功能入口，不连接任何服务器。\n'
printf '详细说明见: docs/winscp-find-file-by-name.md\n\n'

bold "1. 搜索范围"
if ask "是否需要在子目录里递归查找（不知道在哪一层）？"; then
  tip "用菜单: Commands / 命令 → Find Files / 查找文件"
  tip "File mask 示例: *关键字*   或  *.log"
  tip "设好 Search in 起始目录后点 Start；可用 Focus 在面板定位"
else
  tip "若人已在目标文件夹: 用当前面板 Filter / 过滤 + 掩码即可（不递归）"
fi

bold "2. 掩码"
if ask "是否只记得名字里的一段关键字（不是完整文件名）？"; then
  tip "用两端星号: *关键字* ；多种类型可用 *.txt;*.md"
else
  tip "完整名直接填 config.json；扩展名用 *.log"
fi

bold "3. 能力边界"
if ask "是否要按文件内容（文件里面的文字）搜索？"; then
  tip "Find Files 对话框不支持内容搜索；需用官方文本递归搜索扩展"
else
  ok "按文件名/掩码搜索即可，走 Find Files 或 Filter"
fi

printf '\n'
bold "最短操作"
printf '  Commands → Find Files → File mask 填 *名字* → Start\n'
printf '\n完成。\n'
