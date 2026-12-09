#!/usr/bin/env bash
# 명시 설치한 패키지와 버전을 linux/arch/packages 에 기록한다.
# pacman 훅이 root 로 실행하므로 파일 소유자는 repo 디렉토리 소유자에 맞춘다.
set -euo pipefail

ARCH_DIR="$(dirname "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")")"
OUT="$ARCH_DIR/packages"

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
pacman -Qe > "$tmp"

if ! cmp -s "$tmp" "$OUT"; then
  install -m 644 -o "$(stat -c %u "$ARCH_DIR")" -g "$(stat -c %g "$ARCH_DIR")" "$tmp" "$OUT"
fi
