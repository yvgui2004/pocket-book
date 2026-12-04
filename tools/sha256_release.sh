#!/usr/bin/env bash
# 给 Release 里的安装包生成校验和。
# 用法：tools/sha256_release.sh build/app/outputs/flutter-apk/*.apk
# 会为每个文件写一个同名 .sha256；发版时和 APK 一起上传。
set -euo pipefail

if [ "$#" -eq 0 ]; then
  echo "usage: $0 <file> [file...]" >&2
  exit 1
fi

for file in "$@"; do
  dir=$(dirname "$file")
  base=$(basename "$file")
  (cd "$dir" && sha256sum "$base" >"$base.sha256")
  echo "wrote $dir/$base.sha256"
done
