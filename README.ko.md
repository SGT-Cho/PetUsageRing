# PetUsageRing for Codex `/pet` on macOS

PetUsageRing은 macOS에서 Codex App `/pet` 아바타 주변에 반투명 사용량 링을
표시하는 네이티브 동반 앱입니다.

언어: [English](README.md) | 한국어

대화형 설치 중에는 확인을 받은 뒤 현재 GitHub CLI 계정으로
[SGT-Cho/PetUsageRing](https://github.com/SGT-Cho/PetUsageRing)에 스타를
누를 수 있습니다.

이 프로젝트는 Windows 프로젝트
[himomohi/Codexy-pet-usages-ring](https://github.com/himomohi/Codexy-pet-usages-ring)에서
영감을 받은 macOS 구현입니다.

## 기능

- `/pet` 주변에 바깥 5h 사용량 링과 안쪽 주간 사용량 링을 표시합니다.
- `~/.codex/.codex-global-state.json`에서 Codex App의 pet 위치를 읽습니다.
- 현재 `mascot` bounds의 큰 쪽을 기준으로 링 크기를 자동 조절하므로, 정상적인
  Codex `/pet` bounds를 기록하는 커스텀 pet도 따라갑니다.
- 로컬 Codex 토큰으로 실시간 사용량을 읽고, 실패하면 로컬 SQLite 로그를
  fallback으로 사용합니다.
- 투명하고 클릭을 가로채지 않는 AppKit 오버레이를 사용합니다.
- 메뉴 막대에서 표시, 새로고침, 설정, 로그 열기, 종료를 제공합니다.
- macOS용 설치, 시작, 중지, 상태, 설정, 진단, 제거 명령을 제공합니다.

## 요구 사항

- macOS 13 이상.
- Codex App 설치 및 로그인.
- `swiftc`가 포함된 Xcode 또는 Command Line Tools.
- 링이 보이려면 Codex `/pet` 오버레이가 열려 있어야 합니다.

## 빠른 시작

```sh
./Install.command
```

또는:

```sh
./bin/macos/install.sh
```

설치 위치:

```text
~/Library/Application Support/CodexPetLimitRingsMac
```

설치 스크립트는 Swift helper를 컴파일하고 로그인 시작용 LaunchAgent를 만든 뒤
helper를 시작합니다.

일상적인 명령과 설정 방법은 [사용법](docs/usage.ko.md)을 참고하세요.

## 명령

더블클릭 실행 파일:

```text
Install.command
Start.command
Stop.command
Status.command
Settings.command
Uninstall.command
```

쉘 명령:

```sh
./bin/macos/start.sh
./bin/macos/stop.sh
./bin/macos/status.sh
./bin/macos/settings.sh
./bin/macos/diagnose.sh
./bin/macos/uninstall.sh
```

설치 옵션:

```sh
./bin/macos/install.sh --no-start-codex
./bin/macos/install.sh --no-startup --no-start
./bin/macos/install.sh --no-live-usage
./bin/macos/install.sh --no-star-prompt
```

설치 파일까지 삭제:

```sh
./bin/macos/uninstall.sh --remove-files
```

`--remove-files`는 잘못된 경로 삭제를 막기 위해 설치 마커가 있을 때만
동작합니다.

## 설정

```sh
./Settings.command
```

또는:

```sh
./bin/macos/settings.sh
```

설정 파일:

```text
~/Library/Application Support/CodexPetLimitRingsMac/settings.json
```

실행 중인 helper는 설정 파일 변경을 자동으로 다시 읽습니다.

상단 메뉴바의 `Dashboard` 항목에서도 같은 로컬 대시보드를 열 수 있으며 색상,
투명도, 표시 배경, 텍스트, 간격, 링 표시 방식, 페이드 값을 조정할 수 있습니다.

## 개인정보

앱이 읽는 로컬 Codex 파일:

- `~/.codex/.codex-global-state.json`
- `~/.codex/auth.json`
- `~/.codex/logs_2.sqlite` 또는 `~/.codex/logs_1.sqlite`

실시간 사용량은 로컬 Codex access token을 다음 요청에만 사용합니다.

```text
https://chatgpt.com/backend-api/wham/usage
```

실시간 네트워크 사용량 조회를 끄려면 `--no-live-usage`를 사용하세요.

설정 페이지는 임시 `127.0.0.1` 서버와 랜덤 세션 토큰을 사용하며 로컬
`settings.json`만 수정합니다.

## 참고

- 공식 OpenAI 또는 Codex 기능이 아닙니다.
- 실시간 사용량 endpoint는 문서화된 third-party API가 아니므로 바뀔 수 있습니다.
- `/pet`이 열려 있을 때만 링이 표시됩니다.

## 크레딧

- [himomohi/Codexy-pet-usages-ring](https://github.com/himomohi/Codexy-pet-usages-ring)에서
  영감을 받았습니다.
- [petergpt/codex-pet-limit-rings](https://github.com/petergpt/codex-pet-limit-rings)의
  Codex pet 사용량 링 아이디어도 참고했습니다.
