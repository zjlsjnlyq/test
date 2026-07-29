#!/usr/bin/env bash
# Stapler protruding / uneven staple checklist (read-only guidance).
# Usage: ./scripts/Check-StaplerProtruding.sh
set -euo pipefail

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok() { printf '  [OK] %s\n' "$*"; }
fix() { printf '  [!] %s\n' "$*"; }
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

bold "订书机钉子突出 / 出钉不整齐 — 自检"
printf '对照实物逐项回答；本脚本只给建议，不会改动任何设备。\n\n'
printf '详细说明见: docs/stapler-staple-protruding.md\n\n'

issues=0

bold "1. 装钉方向"
if ask "钉尖（开口平头一侧）是否朝下、朝向纸张？"; then
  ok "装钉方向看起来正确"
else
  fix "取出钉条重装：钉尖朝下，推钉块顶住钉条尾部"
  issues=$((issues + 1))
fi

bold "2. 钉号匹配"
if ask "当前钉子规格是否与订书机机身标注一致（如 24/6、10#）？"; then
  ok "钉号匹配"
else
  fix "更换机身标注的钉号；混用规格是出钉歪斜的常见原因"
  issues=$((issues + 1))
fi

bold "3. 钉砧模式"
if ask "钉砧是否处于「向内弯折 / 订牢」模式（不是开脚外张）？"; then
  ok "钉砧方向正确"
else
  fix "旋转或翻转钉砧到内弯订牢一侧；开脚模式会让钉脚「突出来」"
  issues=$((issues + 1))
fi

bold "4. 纸厚与按压"
if ask "用远少于额定页数的纸、垂直一次压到底，是否仍不整齐？"; then
  fix "若薄纸仍歪：继续后面的钉道/机件检查"
  issues=$((issues + 1))
else
  ok "减页或改善按压后可恢复整齐 — 先前可能超厚或斜压"
fi

bold "5. 钉道清洁"
if ask "钉道 / 出钉口是否干净、无碎钉纸屑，且钉条能顺畅滑动？"; then
  ok "钉道状态正常"
else
  fix "清空钉仓，清理出钉口后换新钉条再试"
  issues=$((issues + 1))
fi

bold "6. 机件磨损"
if ask "机头与钉砧是否对得准、按压时无明显左右晃动？"; then
  ok "铰链与对位看起来正常"
else
  fix "对位不准或铰链松旷时，建议更换订书机"
  issues=$((issues + 1))
fi

printf '\n'
bold "结果"
if [[ "${issues}" -eq 0 ]]; then
  printf '未勾出明显项。若问题仍在：换一排新钉试订；仍失败则多半是出钉口/钉砧磨损。\n'
else
  printf '发现 %s 项优先处理点。按上面 [!] 建议逐项修正后再试订。\n' "${issues}"
fi

printf '\n完成。\n'
