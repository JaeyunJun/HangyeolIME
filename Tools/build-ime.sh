#!/bin/sh
# HangyeolIME를 빌드해 /Library/Input Methods 에 설치한다.
#
#   Tools/build-ime.sh            # Release (평소 쓰는 빌드)
#   Tools/build-ime.sh Debug      # Debug (os_log 진단 로그가 남는다 — 입력 내용 포함)
#
# 서명은 항상 로컬 인증서(Signing.xcconfig)로 해서 손쉬운 사용 권한이 유지된다.
# 설치 뒤 실제로 뜨는지 확인하고, 안 뜨면 직전 설치본으로 되돌린다 — 입력기가 죽으면
# 그 입력 소스로는 아무것도 칠 수 없기 때문이다.
#
# 설치 위치가 /Library(관리자 전용)인 이유: macOS는 입력 소스마다 "보안 입력 중에도 쓸 수 있나"
# (TSMInputSourcePropertyIsSecure)를 매기는데, 시스템 입력기와 번들 경로가 /Library/Input Methods/
# 로 시작하는 입력기만 참이다(HIToolbox islGetInputSourceIsSecureCandidate). ~/Library 에 두면
# 다른 앱이 보안 입력을 놓지 않은 동안 입력 메뉴에서 한결만 비활성되고 ⌘Space도 먹지 않았다(실측).
# 그래서 설치할 때마다 macOS 관리자 인증 창이 뜬다.
set -e
CONFIG="${1:-Release}"
ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEST="/Library/Input Methods/HangyeolIME.app"
OLD_DEST="$HOME/Library/Input Methods/HangyeolIME.app"
WORK=$(mktemp -d)
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
trap 'rm -rf "$WORK"' EXIT

# 관리자 권한으로 $DEST 를 $1 번들로 바꿔 놓고 root 소유로 만든다. 인증 창은 한 번만 뜬다.
install_as_admin() {
  osascript \
    -e 'on run argv' \
    -e 'set d to quoted form of item 1 of argv' \
    -e 'do shell script "/bin/rm -rf " & d & " && /usr/bin/ditto " & quoted form of item 2 of argv & " " & d & " && /usr/sbin/chown -R root:wheel " & d with prompt "한결 입력기를 /Library/Input Methods 에 설치합니다." with administrator privileges' \
    -e 'end run' "$DEST" "$1" > /dev/null
}

"$ROOT/Tools/setup-signing.sh"

echo "빌드: $CONFIG"
xcodebuild -project "$ROOT/HangyeolIME.xcodeproj" -scheme HangyeolIME -configuration "$CONFIG" \
  -derivedDataPath "$WORK/dd" build > "$WORK/build.log" 2>&1 || {
  grep -E 'error:' "$WORK/build.log" || tail -20 "$WORK/build.log"
  echo "빌드 실패"; exit 1
}
APP="$WORK/dd/Build/Products/$CONFIG/HangyeolIME.app"
codesign -dr - "$APP" 2>&1 | grep -q 'certificate leaf' || {
  echo "로컬 인증서로 서명되지 않았습니다(ad-hoc?). 설치하지 않습니다."; exit 1
}

# 직전 설치본. /Library 에 없으면(처음 옮기는 경우) 옛 ~/Library 설치본으로 되돌린다.
if [ -d "$DEST" ]; then
  ditto "$DEST" "$WORK/backup/HangyeolIME.app"
elif [ -d "$OLD_DEST" ]; then
  ditto "$OLD_DEST" "$WORK/backup/HangyeolIME.app"
fi

echo "설치: 관리자 인증 창에서 허용해 주세요"
install_as_admin "$APP" || { echo "설치 취소 또는 실패 — 기존 설치본을 그대로 둡니다."; exit 1; }

# 같은 번들 ID의 사본이 ~/Library 에 남아 있으면 LaunchServices가 어느 쪽을 띄울지 알 수 없다.
if [ -d "$OLD_DEST" ]; then
  "$LSREGISTER" -u "$OLD_DEST" 2>/dev/null || true
  rm -rf "$OLD_DEST"
  echo "옛 설치본(~/Library/Input Methods) 제거"
fi
# xcodebuild가 임시 폴더의 빌드 결과를 LaunchServices에 등록해 둔다. 그대로 두면 지워진 경로의
# 옛 등록이 남아, 번들 ID를 바꿨을 때 입력 소스가 옛 ID로 묶여 선택되지 않았다(실측).
"$LSREGISTER" -u "$APP" 2>/dev/null || true
"$LSREGISTER" -f "$DEST"
pkill -x HangyeolIME || true
sleep 0.5
open -g "$DEST"
sleep 3

if pgrep -x HangyeolIME > /dev/null; then
  VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist")
  echo "설치 완료: $VERSION ($CONFIG, $(git -C "$ROOT" describe --tags --always --dirty)) — 실행 확인됨"
else
  echo "새 빌드가 실행되지 않습니다. 직전 설치본으로 되돌립니다."
  if [ -d "$WORK/backup/HangyeolIME.app" ] && install_as_admin "$WORK/backup/HangyeolIME.app"; then
    "$LSREGISTER" -f "$DEST"
    open -g "$DEST"
  fi
  exit 1
fi
