# 한결 (HangyeolIME) — 작업 규칙

NavilIME for Mac(Manwoo Yi, GPLv3)의 포크. 원작자 크레딧과 GPLv3는 유지한다.

## 빌드·설치
- 빌드해서 쓸 때는 항상 `Tools/build-ime.sh` (Release) 를 쓴다. 진단이 필요할 때만 `Tools/build-ime.sh Debug`.
  - 로컬 인증서 확인/생성 → 빌드 → `/Library/Input Methods` 설치(관리자 인증 창) → 실행 확인 → 실패 시 직전 설치본으로 롤백.
  - 입력기가 죽으면 사용자가 한글을 못 친다. 설치 후 실행 확인 없이 끝내지 않는다.
  - `~/Library/Input Methods`로 되돌리지 않는다. 거기 두면 다른 앱이 보안 입력을 놓지 않았을 때 한결만 비활성된다(스크립트 머리말).
    설치마다 관리자 인증 창이 뜨므로 사용자가 맥 앞에 있어야 한다.
- 한글 엔진(`HangyeolIME/Hangul/`)을 고쳤으면 `Tools/hangul-test.sh`로 출력이 기준과 같은지 확인한다.
- Debug 빌드는 os_log에 입력 내용이 평문으로 남는다. 진단이 끝나면 Release로 되돌려 설치한다.

## 서명 원칙: 로컬 인증서
- 서명은 로그인 키체인의 자체 서명 인증서 `HangyeolIME Local Signing`이 기본이다(`HangyeolIME/Signing.xcconfig`).
  손쉬운 사용 권한이 서명 신원에 묶이므로, 신원을 고정해야 재빌드해도 권한이 유지된다.
- ad-hoc 서명이나 키체인의 다른 사람 인증서로 서명하지 않는다.
- 인증서가 없으면 `Tools/setup-signing.sh`로 만든다(이미 있으면 건너뜀). 새로 만들면 사용자가 권한을 한 번 다시 허용해야 한다고 알린다.
- 이 인증서는 Team ID가 없어 Debug의 `.debug.dylib` 분리를 막아 둠(`ENABLE_DEBUG_DYLIB = NO`). 되돌리지 않는다.

## 사용자 화면
- 재현·테스트를 위해 사용자 앱을 활성화하거나 키 입력을 주입하거나 입력 소스를 바꾸지 않는다.
  필요한 정보는 Debug 로그(`/usr/bin/log stream --predicate 'subsystem == "com.jaeyunjun.HangyeolIME"' --level debug`)로 얻고,
  키 입력은 사용자에게 부탁한다.

## 입력기 메뉴
- IMK는 `menu()`를 키마다 부른다. 메뉴를 바꾸면(항목·제목·숨김 무엇이든) 앱의 입력 세션이 끊긴다.
  키마다 자모가 따로 확정되거나, 앱이 재실행될 때까지 영문으로 고정된다(카카오톡 실측).
  메뉴는 만든 뒤 절대 바꾸지 않는다(`InputMenu`). 상태는 창(`PermissionWindow`)에서 보여준다.

## 버전·릴리스
- 규칙은 DEVELOPMENT.md "버전과 릴리스". 변경 내용은 `CHANGELOG.md`의 `## [Unreleased]`에 날짜별 `###` 항목으로 쌓는다.
- 릴리스는 사용자가 요청할 때만: 버전 절로 옮기고 `MARKETING_VERSION`을 목표 버전으로 맞춰 커밋·push한 뒤
  `Tools/release.sh`. 새 버전은 `-alpha.N`(pre-release)로 내고, 사용자가 써 보고 문제없다고 하면 같은 커밋을 정식으로.
- 이미 낸 태그는 옮기거나 지우지 않는다. 문제가 발견되면 노트에 "알려진 문제"를 덧붙인다.

## 저장소 관리
- 개인 저장소라 `main`에 바로 커밋하고 push한다.
  `main`은 GitHub ruleset으로 강제 push·삭제만 막아 두었다. `--force`가 필요해 보이면 하지 말고 사용자에게 묻는다.
- 커밋 메시지는 한국어 `종류: 요약`. 종류는 기능·수정·변경·제거·정리·보안·문서·도구·설정.
  본문에는 무엇을 왜 바꿨는지와 실측 근거를 적는다.
- 동작이 바뀌는 커밋은 같은 커밋에서 `CHANGELOG.md`의 `## [Unreleased]`도 고친다.
