# Personal Typeless (iOS)

개인용 AI 음성 키보드 앱(**Typeless 스타일**)의 iOS 네이티브 프로젝트입니다.  
**Mac 없이 Windows + GitHub Actions(macOS 러너) + TestFlight**로 빌드·서명·배포할 수 있도록 구성되어 있습니다.

---

## 주요 기능 (v1 MVP)

1. **스마트 받아쓰기 (Dictation)**
   - 말버릇("음", "어", "그", "um", "uh") 및 반복어 자동 제거
   - 문장 중간 말실수 자가교정 ("내일 3시에, 아 아니 4시에 만나자" → "내일 4시에 만나자")
   - 나열된 항목 자동 줄바꿈/서식 정리 및 한·영 자연 혼용 지원
2. **음성 명령 모드 (AI 명령 — 작성 & 편집)**
   - **새 글 작성**: 선택된 글 없이 "금요일 오후 미팅 가능한지 정중하게 메일 써줘"라고 말하면 바로 초안 입력
   - **선택 글 편집 (Speak to Edit)**: 텍스트를 드래그 선택한 상태에서 "더 공손하게 바꿔줘", "영어로 번역해줘" 등으로 즉시 교체
   - AI 입력 직후 **원탭 실행 취소(↩︎)** 지원
3. **개인 사전 (Personal Dictionary)**
   - 고유명사, 사람 이름, 회사/프로젝트명, 영어 전문용어 + 발음 힌트를 등록하면 Gemini 프롬프트에 자동 반영
4. **라이브 액티비티 / 다이나믹 아일랜드 백그라운드 녹음 유지**
   - 처음 한 번 키보드에서 `백그라운드 음성 세션 켜기`를 누르면 컨테이너 앱이 `AVAudioEngine` + **Live Activity(Dynamic Island)**를 활성화
   - 이후 카카오톡·메모·메일 등 어떤 앱에서도 **앱 전환 없이 키보드에서 바로 녹음/변환/입력** 가능
   - 배터리 보호용 무활동 자동 종료(기본 15분) 및 잠금화면/다이나믹 아일랜드 즉시 종료 지원

---

## 아키텍처 개요

```text
[TypelessKeyboard (키보드 익스텐션)]
   │  1) 선택 텍스트/커서 문맥 저장 (App Group)
   │  2) Darwin Notification으로 녹음 시작/종료 신호 전송
   ▼
[TypelessApp (컨테이너 앱 - 백그라운드 오디오 세션 + Live Activity)]
   │  3) AVAudioEngine으로 AAC(.m4a) 캡처 (블루투스/HFP WAV 자동 폴백)
   │  4) Gemini API (generateContent inlineData) 1단계 전사+다듬기
   │  5) 결과 텍스트를 App Group에 저장 후 Darwin Notification 전송
   ▼
[TypelessKeyboard]
   └─ 6) textDocumentProxy.insertText()로 즉시 입력 (선택 텍스트 자동 교체)
```

- **외부 의존성 0개**: Apple 순정 프레임워크(`SwiftUI`, `AVFoundation`, `ActivityKit`, `WidgetKit`, `Security`)만 사용
- **보안**: Gemini API 키는 메인 앱의 iOS **Keychain**에만 저장되며 외부 중계 서버가 없습니다.

---

## Windows에서 Mac 없이 TestFlight로 배포하는 방법 (최초 1회 설정 ~5분)

Apple의 **Cloud Managed Distribution Signing**을 사용하므로 Windows에서 `.p12` 인증서나 프로비저닝 프로파일을 수동으로 만들 필요가 없습니다. 웹 브라우저에서 아래 3단계만 한 번 설정하면, 이후 GitHub Actions 버튼 클릭 한 번으로 내 아이폰 TestFlight에 자동 배포됩니다.

### 1단계: Apple Developer Portal 설정 (웹 브라우저)

본인만의 고유 Bundle ID 접두사를 먼저 정합니다 (예: `com.yourname.typeless`).

1. [Apple Developer > Identifiers](https://developer.apple.com/account/resources/identifiers/list) 접속
2. **App Groups** 선택 → `+` 버튼으로 1개 생성:
   - Identifier: `group.com.yourname.typeless`
3. **App IDs** 선택 → `+` 버튼으로 아래 **3개 App ID** 생성 (모두 **Capabilities > App Groups** 체크 후 위에서 만든 `group.com.yourname.typeless` 연결):
   - 메인 앱: `com.yourname.typeless`
   - 커스텀 키보드: `com.yourname.typeless.keyboard`
   - 라이브 액티비티: `com.yourname.typeless.liveactivity`
4. [Apple Developer > Membership](https://developer.apple.com/account#MembershipDetailsCard)에서 **Team ID** (영문+숫자 10자리) 메모

### 2단계: App Store Connect 앱 생성 & API 키 발급

1. [App Store Connect > 나의 앱](https://appstoreconnect.apple.com/apps) → `+` → **신규 앱** 생성:
   - 플랫폼: `iOS`
   - 이름: 원하는 앱 이름 (예: `My Personal Typeless`)
   - 번들 ID: 1단계에서 만든 `com.yourname.typeless` 선택
   - SKU: 임의 고유 문자열 (예: `personal-typeless-001`)
2. [App Store Connect > 사용자 및 액세스 > 통합 > App Store Connect API](https://appstoreconnect.apple.com/access/integrations/api) 이동:
   - **팀 키 (Team Keys)** → `+` 버튼 → 권한은 **앱 관리자 (App Manager)** 또는 **관리자 (Admin)** 선택 후 생성
   - 생성 후 화면 상단의 **Issuer ID** 복사
   - 생성된 키의 **Key ID** 복사 및 `.p8` 파일 다운로드 (**1회만 다운로드 가능하니 안전하게 보관**)

### 3단계: GitHub 저장소 Secrets & Variables 등록

이 프로젝트를 본인 GitHub 비공개(Private) 저장소에 올린 뒤, 저장소의 **Settings > Secrets and variables > Actions**에서 등록합니다:

#### Secrets (4개 필수)
| Secret 이름 | 넣을 값 |
|---|---|
| `APPLE_TEAM_ID` | Apple Developer 10자리 Team ID |
| `APP_STORE_CONNECT_API_KEY_ID` | App Store Connect API Key ID (10자리) |
| `APP_STORE_CONNECT_API_ISSUER_ID` | App Store Connect API Issuer ID (UUID) |
| `APP_STORE_CONNECT_API_KEY_P8` | 다운로드한 `AuthKey_XXXX.p8` 파일의 텍스트 전체 (`-----BEGIN PRIVATE KEY-----` 포함 그대로 붙여넣기 가능) |

#### Variables (1개)
| Variable 이름 | 넣을 값 |
|---|---|
| `BUNDLE_ID_PREFIX` | 1단계에서 정한 고유 Bundle ID (예: `com.yourname.typeless`) |

*(또는 `Config.xcconfig`의 `BUNDLE_ID_PREFIX`를 직접 수정해 커밋해도 됩니다.)*

### 4단계: TestFlight 배포 실행!

1. GitHub 저장소의 **Actions** 탭 → **Build & Upload to TestFlight** 워크플로우 선택 → **Run workflow** 클릭!
   - 또는 Windows 터미널에서 버전 태그를 푸시해도 자동 배포됩니다: `git tag v1.0.0 && git push origin v1.0.0`
2. 약 5~8분 뒤 App Store Connect 처리가 끝나면 아이폰의 **TestFlight** 앱에 알림이 도착합니다 (`ITSAppUsesNonExemptEncryption = false` 설정이 포함되어 있어 수출 규정 클릭 없이 바로 설치 가능).
3. TestFlight에서 본인 계정을 **내부 테스터(Internal Testing)** 그룹에 추가해 두면, 이후 새 빌드가 올라올 때마다 앱 심사 없이 즉시 아이폰에 업데이트됩니다.

---

## 아이폰 설치 후 초기 설정

1. 설치된 **Typeless** 앱 실행 → **설정** 탭에서 [Google AI Studio](https://aistudio.google.com/apikey)에서 발급받은 **Gemini API 키** 입력 후 `연결 테스트` 확인
2. **키보드 설정** 탭 안내에 따라 아이폰 `설정 > Typeless > 키보드`에서:
   - `Typeless` 키보드 활성화
   - **`전체 접근 허용 (Allow Full Access)` 활성화** (App Group 통신 및 세션 실행에 필수)
3. 카카오톡·메모·메일 등에서 지구본(🌐) 키로 **Typeless** 키보드 선택 → 최초 1회 `백그라운드 음성 세션 켜기` 탭 → 왼쪽 상단 `◀`으로 복귀 후 바로 음성 받아쓰기 & AI 명령 사용!

---

## 프로젝트 구조

```text
.
├── .github/workflows/
│   ├── ci.yml                             # Push/PR 자동 시뮬레이터 빌드 & 유닛 테스트
│   └── testflight.yml                     # macOS 러너 Cloud Signing & TestFlight 자동 업로드
├── scripts/
│   └── reapply_archive_entitlements.sh    # 무서명 아카이브에 3개 타깃 App Group 권한 주입
├── Config.xcconfig                        # Bundle ID / App Group 기본 설정
├── project.yml                            # XcodeGen 프로젝트 & Scheme 명세
├── Resources/Assets.xcassets              # 1024x1024 앱 아이콘 및 AccentColor
├── Sources/
│   ├── Shared/                            # 공용 모델, App Group, Darwin IPC, 프롬프트, Gemini 클라이언트
│   ├── TypelessApp/                       # 메인 컨테이너 앱 (백그라운드 오디오, Live Activity, UI)
│   ├── TypelessKeyboard/                  # 커스텀 키보드 익스텐션
│   └── TypelessLiveActivity/              # 다이나믹 아일랜드 / 잠금화면 위젯 익스텐션
└── Tests/
    └── PersonalTypelessTests.swift        # 단위 테스트
```
