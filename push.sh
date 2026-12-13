#!/usr/bin/env bash
set -euo pipefail
cd /Users/mrok/Documents/Coding/Flutter/FlClash

# 用法：./push.sh [版本号] [强制更新版本号|none]
#   不带参数：沿用 pubspec.yaml 当前版本，不强制更新
#   带参数：  如 ./push.sh 1.2.8 1.2.7，会先把 pubspec.yaml 改成 1.2.8，
#             并让 CI 把强制更新版本设为 1.2.7（低于该版本的客户端必须更新）
VERSION="${1:-}"
FORCE_VERSION="${2:-none}"
if [ -n "$VERSION" ]; then
  VERSION="${VERSION#v}"
  python3 - "$VERSION" <<'PY'
import re, sys
version = sys.argv[1]
path = 'pubspec.yaml'
content = open(path, encoding='utf-8').read()
content = re.sub(r'(?m)^version:[ \t]*.*$', f'version: {version}', content, count=1)
open(path, 'w', encoding='utf-8').write(content)
PY
else
  VERSION=$(sed -n 's/^version:[[:space:]]*//p' pubspec.yaml | head -n 1 | cut -d+ -f1)
fi
[ -n "$VERSION" ] || { echo "无法确定版本号"; exit 1; }
# macOS 自带 bash 3.2，不支持 ${var,,}，用 case 归一化
case "$(echo "$FORCE_VERSION" | tr '[:upper:]' '[:lower:]')" in
  none|"") FORCE_VERSION="none" ;;
esac
TAG="v$VERSION"
echo "==> 版本 ${VERSION}，tag ${TAG}，强制更新版本 ${FORCE_VERSION}"

# 代理端口未监听时自动直连，避免 "Failed to connect 127.0.0.1:7897"
if nc -z 127.0.0.1 7897 2>/dev/null; then
  echo "==> 使用代理 127.0.0.1:7897"
  GIT=(git)
else
  echo "==> 代理未启动，直连推送"
  GIT=(git -c http.proxy= -c https.proxy=)
fi

echo "==> 提交改动"
# 不用 git add .：避免把未跟踪的 core 目录（体积很大）一起提交
git add -u
git add push.sh .github/workflows/build.yaml worker.js pubspec.yaml 2>/dev/null || true
if git diff --cached --quiet; then
  echo "==> 没有需要提交的改动（强制更新版本不会生效，仍为上次值）"
else
  # 第二段 force= 由 CI 读取，用于设置 Worker 的强制更新版本
  git commit -m "chore: 版本升级至 $VERSION" -m "force=$FORCE_VERSION"
fi

echo "==> 重建 tag $TAG"
if git rev-parse "$TAG" >/dev/null 2>&1; then
  git tag -d "$TAG"
fi
git tag "$TAG"

# 远端已存在同名 tag 且指向旧提交时先删除，否则 push 会被拒绝
if "${GIT[@]}" ls-remote --tags origin "$TAG" | grep -q .; then
  echo "==> 删除远端旧 tag $TAG"
  "${GIT[@]}" push origin ":refs/tags/$TAG"
fi

echo "==> 推送 main"
"${GIT[@]}" push origin main

echo "==> 推送 tag $TAG"
"${GIT[@]}" push origin "$TAG"

echo "==> 校验远端 tag"
git ls-remote --tags origin "$TAG"

echo "==> 完成，GitHub Actions 构建已触发"
