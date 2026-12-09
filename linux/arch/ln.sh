#!/bin/bash

# 스크립트 파일의 디렉토리 경로 가져오기
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

function linker() {
  local origin=$1
  local target=$2
  if [ -L "$target" ] ||  [ -e "$target" ]; then
    rm -rf $target
  fi
  ln -s "$(realpath $origin)" "$target"
}

linker "$SCRIPT_DIR/.blerc" $HOME/.blerc
linker "$SCRIPT_DIR/.bashrc" $HOME/.bashrc

# .config/
for dir in "$SCRIPT_DIR/.config/"*/; do
  linker $(realpath $dir) $HOME/.config/$(basename $dir)
done

# .local/ (디렉토리는 다른 앱과 공유하므로 파일 단위로 링크)
for sub in bin share/applications; do
  mkdir -p "$HOME/.local/$sub"
  for f in "$SCRIPT_DIR/.local/$sub/"*; do
    linker "$f" "$HOME/.local/$sub/$(basename "$f")"
  done
done

# hwp/hwpx 는 rhwp 뷰어로 열기 (뷰어는 rhwp-open 첫 실행 때 ~/.local/share/rhwp-viewer 에 받아 로컬 서빙)
xdg-mime default rhwp-open.desktop application/x-hwp application/x-hwpx application/x-hwp+zip application/vnd.hancom.hwp application/vnd.hancom.hwpx

# limits (io_uring memlock 상향, 다음 로그인부터 적용. pam이 root로 읽으므로 복사)
sudo install -m 644 "$SCRIPT_DIR/limits/memlock.conf" /etc/security/limits.d/90-memlock.conf

# 절전: BT 키보드 깨우기 + 깨어난 원인 로그 (sudo 필요, 장치 경로는 bt-wakeup.rules 참고. 재부팅 후 적용)
sudo ln -sf "$(realpath $SCRIPT_DIR/power/bt-wakeup.rules)" /etc/udev/rules.d/90-bt-wakeup.rules
sudo ln -sf "$(realpath $SCRIPT_DIR/power/pm-debug.conf)" /etc/tmpfiles.d/pm-debug.conf

# 패키지를 설치, 삭제, 업데이트할 때마다 packages 목록 갱신 (sudo 필요)
sudo mkdir -p /etc/pacman.d/hooks
sudo ln -sf "$(realpath $SCRIPT_DIR/pacman/update-packages.sh)" /usr/local/bin/soon-setup-packages
sudo ln -sf "$(realpath $SCRIPT_DIR/pacman/packages.hook)" /etc/pacman.d/hooks/soon-setup-packages.hook

# logid (logiops 설치된 경우만, sudo 필요)
if command -v logid &> /dev/null; then
  sudo ln -sf "$(realpath $SCRIPT_DIR/logid/logid.cfg)" /etc/logid.cfg
  sudo ln -sf "$(realpath $SCRIPT_DIR/logid/restart.rules)" /etc/udev/rules.d/99-logid-restart.rules
  sudo udevadm control --reload
fi
