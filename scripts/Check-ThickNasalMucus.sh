#!/usr/bin/env bash
# Deep/thick nasal mucus self-check (read-only guidance).
# Usage: ./scripts/Check-ThickNasalMucus.sh
set -euo pipefail

bold() { printf '\033[1m%s\033[0m\n' "$*"; }
ok() { printf '  [OK] %s\n' "$*"; }
note() { printf '  [·] %s\n' "$*"; }
warn() { printf '  [!] %s\n' "$*"; }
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

bold "鼻子深处鼻涕粘稠 — 自检"
printf '本脚本只做生活因素对照，不诊断、不处方。\n'
printf '详细说明见: docs/thick-deep-nasal-mucus.md\n\n'

flags=0
urgent=0

bold "1. 警示症状（优先）"
if ask "是否有反复带血、恶臭、单侧持续堵塞、高热或严重面部胀痛？"; then
  warn "建议尽快就医，不要只按「粘稠」自行处理"
  urgent=1
  flags=$((flags + 1))
else
  ok "未报告警示症状"
fi

bold "2. 环境干燥"
if ask "是否长期待在空调/暖气房，或晨起明显更粘？"; then
  note "干燥会降低黏液含水量 → 深处更易浓缩变稠；可尝试加湿与盐水喷雾"
  flags=$((flags + 1))
else
  ok "环境因素不突出"
fi

bold "3. 近期感冒或过敏"
if ask "是否处于感冒后期，或有过敏性鼻炎发作？"; then
  note "炎症细胞与黏蛋白增多会让涕变黄绿且粘，恢复期常见"
  flags=$((flags + 1))
else
  ok "无明显急性炎症背景"
fi

bold "4. 水分与用药"
if ask "是否饮水偏少，或在用抗组胺药 / 利尿相关药物？"; then
  note "全身或局部「水少」会让浆液层变薄、感觉更粘"
  flags=$((flags + 1))
else
  ok "水分与用药因素不明显"
fi

bold "5. 生理对照"
if ask "是否只是深处略粘、能擤出、白天活动后好转？"; then
  note "符合「路径长、停留久、水分浓缩」的常见生理现象"
else
  note "若持续加重或影响睡眠/嗅觉，建议结合上文警示项考虑就诊"
  flags=$((flags + 1))
fi

printf '\n'
bold "结果"
if [[ "${urgent}" -eq 1 ]]; then
  printf '存在需重视的警示项：优先线下就医评估。\n'
elif [[ "${flags}" -eq 0 ]]; then
  printf '未勾出明显加重因素；深处略粘可以是正常浓缩现象。\n'
else
  printf '标出 %s 项相关因素。可先从补水、湿润空气、生理盐水冲洗入手；详见文档。\n' "${flags}"
fi

printf '\n完成。\n'
