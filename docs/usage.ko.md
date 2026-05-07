# 사용법

언어: [English](usage.md) | 한국어

## `/pet` 시작

Codex App을 열고 로그인한 뒤 다음 명령을 실행하세요.

```text
/pet
```

링은 Codex pet 오버레이가 열려 있을 때만 표시됩니다.

## 설치

더블클릭:

```text
Install.command
```

또는 터미널에서:

```sh
./bin/macos/install.sh
```

설치 위치:

```text
~/Library/Application Support/CodexPetLimitRingsMac
```

설치 스크립트는 Swift helper를 빌드하고, 로그인 시작용 LaunchAgent를 등록한 뒤
helper를 시작합니다.

대화형 설치 중에는 현재 인증된 GitHub CLI 계정으로
[SGT-Cho/PetUsageRing](https://github.com/SGT-Cho/PetUsageRing)에 스타를 누를지
묻습니다. API를 호출하기 전에 사용할 계정명이 표시됩니다.

## 메뉴바

설치 후 메뉴바 아이템에서 다음 작업을 할 수 있습니다.

- 링 표시/숨김
- 사용량 즉시 새로고침
- Dashboard 열기
- 로그 열기
- helper 종료

## Dashboard

다음을 실행하거나:

```text
Settings.command
```

메뉴바 아이템에서 `Dashboard`를 선택하세요.

설정 가능한 항목:

- 5h 링과 주간 링 색상
- 경고/주의 색상
- 투명도
- 표시 배경과 텍스트 색상
- 텍스트 크기와 줄 높이
- pet과 링 사이 간격
- 링을 항상 표시할지, hover 때만 표시할지
- hover 범위와 fade 시간

설정 파일:

```text
~/Library/Application Support/CodexPetLimitRingsMac/settings.json
```

실행 중인 helper는 이 파일 변경을 자동으로 다시 읽습니다.

## 명령

```sh
./bin/macos/start.sh
./bin/macos/stop.sh
./bin/macos/status.sh
./bin/macos/settings.sh
./bin/macos/diagnose.sh
./bin/macos/uninstall.sh
```

자주 쓰는 설치 옵션:

```sh
./bin/macos/install.sh --no-startup --no-start
./bin/macos/install.sh --no-live-usage
./bin/macos/install.sh --no-start-codex
./bin/macos/install.sh --no-star-prompt
```

설치 파일까지 삭제:

```sh
./bin/macos/uninstall.sh --remove-files
```

## 문제 해결

링이 보이지 않으면:

- Codex App에 로그인되어 있는지 확인
- `/pet`이 열려 있는지 확인
- `./bin/macos/status.sh` 실행
- `./bin/macos/diagnose.sh` 실행
- `logs/rings.log` 확인

커스텀 pet 크기가 이상하면 `diagnose.sh`를 실행해서 Codex가 해당 pet의 정상적인
`mascot` rectangle을 기록하는지 확인하세요.
