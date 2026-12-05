#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"

MSG="${1:-chore(rules): sync unified proxy rules}"

echo ">>> 1/4 编译 Clash 与 Shadowrocket 规则并执行安全校验..."
python3 build.py

echo ">>> 2/4 检查并推送到 GitHub (yanxilabs/proxy-rules)..."
if [ -n "$(git status --porcelain)" ]; then
  git add -A
  git commit -m "$MSG"
  git push
else
  echo "规则无变化，跳过 Git 提交与推送。"
fi

U60_WORK="/Users/pengyanxi/Documents/Codex/2026-12-01/w"
ICLOUD_DIR="$HOME/Library/Mobile Documents/iCloud~com~liguangming~Shadowrocket/Documents"

echo ">>> 3/4 更新本地 Shadowrocket 配置与 iCloud..."
if [ -d "$HOME/Library/Mobile Documents/iCloud~com~liguangming~Shadowrocket" ]; then
  mkdir -p "$ICLOUD_DIR"
  cp "$ROOT/shadowrocket/unified.conf" "$ICLOUD_DIR/unified.conf"
  echo "已同步 shadowrocket/unified.conf 至 iCloud Shadowrocket 目录。"
fi
if [ -f "$U60_WORK/work/optimize_profile.py" ] && [ -s /tmp/sub.yaml ]; then
  python3 "$U60_WORK/work/optimize_profile.py" /tmp/sub.optimized.yaml >/dev/null
  cp /tmp/sub.optimized.yaml "$U60_WORK/outputs/clash-profile-optimized.yaml"
  python3 "$U60_WORK/work/clash_to_shadowrocket.py" \
    "$U60_WORK/outputs/clash-profile-optimized.yaml" \
    "$U60_WORK/outputs/shadowrocket-optimized.conf"
  if [ -d "$HOME/Library/Mobile Documents/iCloud~com~liguangming~Shadowrocket" ]; then
    mkdir -p "$ICLOUD_DIR"
    cp "$U60_WORK/outputs/shadowrocket-optimized.conf" "$ICLOUD_DIR/shadowrocket-optimized.conf"
    echo "已同步 shadowrocket-optimized.conf 至 iCloud Shadowrocket 目录。"
  fi
else
  echo "提示：未检测到 /tmp/sub.yaml 或 U60 转换脚本，跳过 shadowrocket-optimized.conf 重生成。"
fi

echo ">>> 4/4 检查 U60 Pro 是否在线并触发 rule-providers 热刷新..."
KEY="$HOME/.ssh/u60pro_ed25519"
[ -f "$KEY" ] || KEY="$U60_WORK/work/fakehome/.ssh/id_ed25519"
if [ -f "$KEY" ] && ping -c 1 -W 1000 192.168.0.1 >/dev/null 2>&1; then
  ssh -i "$KEY" -o IdentitiesOnly=yes -o LogLevel=ERROR -o StrictHostKeyChecking=no -p 2222 root@192.168.0.1 '
    SOCK=/data/local/tmp/openui-clash/home/mihomo.sock
    if [ -S "$SOCK" ]; then
      for p in custom-direct custom-reject custom-ai-gemini dcard taiwan custom-proxy; do
        curl -sS --unix-socket "$SOCK" -X PUT "http://localhost/providers/rules/$p" >/dev/null || true
      done
      echo "已通知 U60 Pro Mihomo 热刷新 5 个 rule-providers。"
    fi
  '
else
  echo "U60 Pro 当前未连接，设备联网后将在 1 小时内自动拉取最新规则。"
fi
