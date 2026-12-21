# Personal Typeless (iOS PWA + Native iOS)

Gemini API 기반 개인용 AI 음성 입력 앱(**Typeless 스타일**)입니다.  
**비용 0원·만료 없음**으로 바로 아이폰에 추가해 쓸 수 있는 **모바일 웹앱(PWA)**과, 추후 Apple Developer Program 가입 시 TestFlight로 올릴 수 있는 **네이티브 iOS 커스텀 키보드 앱**을 모두 포함합니다.

---

## 핵심 기능

- **스마트 받아쓰기**: 필러("음", "어", "그", "um") 제거, 말실수 자가교정, 자동 줄바꿈/서식, 한·영 혼용 지원
- **✨ AI 음성 명령 (작성 & 편집)**:
  - 빈 입력창에서 말하면 새 초안 작성 ("금요일 미팅 가능한지 정중하게 메일 써줘")
  - 입력창에 텍스트가 있으면 음성 지시로 바로 편집 ("더 공손하게 바꿔줘", "자연스러운 영어로 번역해줘")
- **개인 사전**: 자주 쓰는 고유명사·이름·영어 전문용어 + 발음 힌트 등록 (Gemini 프롬프트 자동 반영)
- **완전 개인 보안**: 별도 중계 서버 없이 내 아이폰에서 Google Gemini API와 직접 통신하며, API 키는 내 기기에만 저장됩니다.

---

## 방법 A (추천 · 비용 0원): 아이폰 모바일 웹앱(PWA) 바로 배포하기

`web/` 폴더는 빌드 과정이 없는 순정 정적 PWA입니다. 아래 **둘 중 편한 방식**으로 1분 만에 무료 HTTPS 주소를 만들고 아이폰 홈 화면에 추가할 수 있습니다.

### 옵션 1: GitHub Pages로 무료 배포 (저장소 Public일 때)
1. GitHub 저장소 **Settings → Pages** 이동
2. **Build and deployment → Source** 를 **`GitHub Actions`** 로 선택
3. **Actions → Deploy PWA to GitHub Pages → Run workflow** 클릭 *(이후 `web/` 수정 푸시 시 자동 재배포)*
4. 생성된 주소(`https://her-it-age.github.io/typeless/`)를 아이폰 **Safari**로 열기!

> **참고**: GitHub 무료 플랜에서 Private 저장소는 GitHub Pages가 제한됩니다. 코드에 API 키 등 비밀 정보가 전혀 없으므로 Public으로 바꾸시거나, Private을 유지하고 싶으시면 아래 **옵션 2(Vercel 무료)**를 쓰시면 됩니다.

### 옵션 2: Vercel로 무료 배포 (Private 저장소 유지 가능)
1. [vercel.com](https://vercel.com) 에 GitHub 계정으로 로그인 → **Add New → Project**
2. `her-it-age/typeless` 저장소 선택
3. **Root Directory**를 **`web`** 으로 설정 → **Deploy** 클릭!
4. 생성된 `https://xxx.vercel.app` 주소를 아이폰 **Safari**로 열기!

### 아이폰 홈 화면에 앱처럼 설치하고 쓰기
1. 아이폰 **Safari**에서 배포된 주소 열기
2. 하단 **공유 버튼(□↑)** → **홈 화면에 추가** → **추가**
3. 홈 화면에 생긴 **Typeless** 앱 실행 → 하단 **⚙️ 설정** 탭에서 [Google AI Studio](https://aistudio.google.com/apikey) API 키 입력 후 `연결 테스트` 확인
4. 이제 마이크를 눌러 말하면 Gemini가 문장을 다듬고 바로 복사/공유할 수 있습니다!

---

## 방법 B (추후 업그레이드): 네이티브 iOS 커스텀 키보드 + Live Activity (TestFlight)

PWA를 써보시고 시스템 전역 커스텀 키보드가 필요해져 Apple Developer Program(연 129,000원)에 가입하시면, 이 저장소의 `Sources/` + `.github/workflows/testflight.yml`로 Mac 없이 바로 TestFlight 배포가 가능합니다.

1. Apple Developer Portal에서 App Group(`group.com.herjustgo.typeless`) + App ID 3개(`com.herjustgo.typeless`, `.keyboard`, `.liveactivity`) 생성 및 연결
2. App Store Connect에서 앱 생성 및 App Store Connect API 키(`.p8`) 발급
3. GitHub Secrets 4개(`APPLE_TEAM_ID`, `APP_STORE_CONNECT_API_KEY_ID`, `APP_STORE_CONNECT_API_ISSUER_ID`, `APP_STORE_CONNECT_API_KEY_P8`) 등록
4. **Actions → Build & Upload to TestFlight → Run workflow** 실행

---

## 프로젝트 구조

```text
.
├── web/                                   # 무료 모바일 웹앱 (iOS PWA)
│   ├── index.html                         # 모바일 앱 UI (음성 / 사전·기록 / 설정)
│   ├── manifest.webmanifest               # 홈 화면 설치용 PWA 매니페스트
│   ├── sw.js                              # 오프라인 셸 캐시 Service Worker
│   ├── css/styles.css                     # iOS Safe Area 다크 UI 스타일
│   ├── js/
│   │   ├── app.js                         # 메인 컨트롤러 (녹음/편집/복사/공유/사전/기록)
│   │   ├── recorder.js                    # iOS Safari(audio/mp4) & WebM 호환 녹음기 + 파형
│   │   ├── gemini.js                      # Gemini REST API + 프롬프트 빌더
│   │   └── store.js                       # localStorage 영구 저장소
│   └── icons/                             # 180 / 192 / 512px 앱 아이콘
├── .github/workflows/
│   ├── pages.yml                          # web/ → GitHub Pages 자동 배포
│   ├── ci.yml                             # iOS 네이티브 빌드 & 유닛 테스트
│   └── testflight.yml                     # iOS 네이티브 Cloud Signing & TestFlight 배포
├── Sources/                               # 네이티브 iOS SwiftUI 앱 + 키보드 + Live Activity
└── Tests/                                 # 네이티브 Swift 단위 테스트
```
