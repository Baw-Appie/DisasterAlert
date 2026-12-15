# DisasterAlert

> **"재난 정보를 더 많이 전달하는 것이 아니라, 각자가 필요한 정보를 알아보기 쉽게 전달합니다."**

**DisasterAlert**는 수많은 재난문자 속에서 내가 사는 곳, 가족이 있는 곳, 그리고 내가 관심을 두고 있는 상황에 맞춰 지금 나에게 꼭 필요한 재난 정보만 선별해 확인하고 검색할 수 있도록 돕는 **iOS 맞춤형 재난 정보 앱**입니다.

---

## 1. 프로젝트 개요

| 항목 | 내용 |
| :--- | :--- |
| **팀명 / 인원** | **undefined** (2인 팀) |
| **과제 주제** | **전례 없는 (Unprecedented)** |
| **한 문장 정의** | *국가 단위로 일방향 발송되던 재난문자를 개인·가족의 생활권과 키워드 선택권을 결합해 '내가 직접 수신 범위를 설계하는 맞춤형 안전 큐레이션'으로 재정의한 서비스* |
| **코드 제출 마감** | **2026년 12월 20일(일) 23:59** *(12월 21일 00:00 이후 기능 코드 커밋 절대 금지)* |
| **최종 발표일** | **2026년 12월 23일(수)** *(마감 이후에는 `README.md` 및 발표 자료만 수정 가능)* |

---

## 2. 기획 배경 및 핵심 기능

재난문자는 일상과 안전에 직결되는 중요한 정보이지만, 현재 나와 무관한 지역이나 반복적인 내용까지 무차별적으로 수신하다 보면 정작 주의 깊게 확인해야 할 알림을 놓치기 쉽습니다. **DisasterAlert**는 사용자가 수신 및 조회 범위를 스스로 설계할 수 있도록 다음 핵심 기능을 제공합니다.

1. **관심 지역 맞춤 설정 및 생활권 관리**: 내 거주지뿐 아니라 가족이 거주하는 지역 등 여러 관심 지역을 직접 선택하고 별칭(우리 집, 부모님 댁 등)·생활권 배지·빠른 필터 칩으로 즉시 전환 확인
2. **포함·제외 키워드 필터링 및 안전 옵션**:
   - 집중해서 보고 싶은 주제(**포함 키워드**)와 반복해서 도착하는 불필요한 내용(**제외 키워드**) 설정
   - 한 재난문자에 포함 키워드와 제외 키워드가 동시에 들어 있을 경우 **포함 키워드를 우선 적용**하여 중요 정보를 놓치지 않도록 처리
   - 위급재난 문자의 필터 예외(항상 표시) 여부 역시 **사용자가 직접 선택(On/Off)**할 수 있도록 옵션 제공
3. **현재 위치 기반 주변 재난문자 조회**: 기기 현재 위치를 기준으로 주변 지역의 재난문자를 즉시 확인
4. **지나간 재난문자 통합 검색**: 날짜, 지역, 재난 종류(태풍, 호우, 화재 등), 기억나는 단어로 과거 이력 재확인 (offset 페이지네이션 지원)
5. **재난문자 상세 확인 및 오프라인 보기**: 목록에서 항목 선택 시 재난문자 전문(상세 내용), 발송 시각, 재난 유형 및 대상 지역 확인, 네트워크 장애 시 로컬 캐시 기반 오프라인 열람 지원
6. **실시간 맞춤 푸시 알림 및 상세 딥링크 (APNs 연동)**: 초기 MVP 조기 완료 후 확장 구현([ADR-004](./docs/TEAM_GROUND_RULES.md)) — 서버가 안전디딤돌 실시간 FCM 스트림을 수신하여 기기별 관심 지역·포함 우선 키워드·위급재난 예외 설정에 맞춰 HTTP/2 APNs(Critical Alert 지원)로 즉시 재배포하고, iOS 앱에서 APNs 디바이스 토큰 등록·설정 자동 동기화 및 푸시 알림 탭 시 재난문자 상세 화면 딥링크(콜드 스타트 포함) 지원

---

## 3. 기술 스택 및 아키텍처 요약

| 구분 | 사용 기술 및 도구 |
| :--- | :--- |
| **iOS 클라이언트** | **Swift, SwiftUI** (`CoreLocation` 현재 위치 연동, `UserNotifications` APNs 기기 등록 및 설정 동기화, 로컬 오프라인 캐시) |
| **백엔드 서버** | **Node.js (Fastify), PostgreSQL 17, Prisma 7** (재난안전데이터 수집·정제 REST API + 안전디딤돌 FCM 실시간 수신 → HTTP/2 APNs 재배포) |
| **데이터 소스** | **재난안전데이터 공유 플랫폼 (`DSSP-IF-00247`)** 및 **안전디딤돌 실시간 FCM 스트림** |
| **코드 품질 / CI** | **SwiftLint** (iOS), **ESLint / Prettier** (Node.js), **GitHub Actions CI** |
| **AI 활용 및 표준 기술** | AI 코딩 에이전트, **`ios-simulator-skill`** (iOS 시뮬레이터 빌드·실행 및 UI 동작 검증) |

전체 데이터 흐름(공공 API 동기화 · 안전디딤돌 FCM → APNs 재배포 · 임시 알림 캐시)은 **[전체 시스템 구조도 (SYSTEM_ARCHITECTURE.md)](./docs/SYSTEM_ARCHITECTURE.md)**에 정리했습니다.

---

## 4. 프로젝트 초기 규칙 문서 안내

코드를 작성하기 전 팀 **undefined**가 합의하고 프로젝트 종료 시까지 일관되게 준수하는 규칙 문서입니다.

- **[프로젝트 헌장 및 범위 합의 (PROJECT_CHARTER.md)](./docs/PROJECT_CHARTER.md)**
  - '전례 없는' 주제 해석, MVP(P0)·고도화(P1 및 실시간 푸시 확장)·향후 로드맵 구분, 주차별 마일스톤, 발표 필수 요소 체크리스트
- **[팀 그라운드 룰 및 운영 습관 (TEAM_GROUND_RULES.md)](./docs/TEAM_GROUND_RULES.md)**
  - 2인 팀 소통 규칙, 역할 분담, 데일리 스탠드업, 30분 도움 요청 룰, 주간 KPT 회고, 초기 의사결정 기록(ADR)
- **[코드 컨벤션 및 SwiftLint 규칙 (CODE_CONVENTION.md)](./docs/CODE_CONVENTION.md)**
  - 도메인 용어 사전, SwiftUI & Node.js 네이밍·폴더 구조, `SwiftLint` 자동화 원칙, 커밋 컨벤션
- **[브랜치 전략 및 PR·태스크 보드 규칙 (GIT_AND_PR_RULES.md)](./docs/GIT_AND_PR_RULES.md)**
  - 이슈 기반 브랜치 전략, 2인 팀 상호 코드 리뷰 기준, GitHub Projects 보드 운영, 코드 프리즈 규정
- **[전체 시스템 구조도 (SYSTEM_ARCHITECTURE.md)](./docs/SYSTEM_ARCHITECTURE.md)**
  - iOS ↔ Node.js 서버 ↔ 공공 API & 안전디딤돌 FCM → APNs 전체 흐름, 임시 알림 캐시 수명 주기, 저장 위치·장애 대응·현재 한계
- **[AI 활용 및 트러블슈팅 기록 가이드 (AI_AND_TROUBLESHOOTING_GUIDE.md)](./docs/AI_AND_TROUBLESHOOTING_GUIDE.md)**
  - `ios-simulator-skill` 등 AI 표준 기술 활용 내역과 트러블슈팅·AI 오답 교정 사례 기록 템플릿
- **[테스트 방법 및 결과 요약 (TEST_RESULTS_SUMMARY.md)](./docs/TEST_RESULTS_SUMMARY.md)**
  - 핵심 정책·기능별(포함 우선·위급재난 선택·다조건 검색·오프라인 캐시·FCM→APNs·4대 예외 상태) 테스트 파일·방법·통과 결과 요약표
- **[라이브 데모 시나리오 (LIVE_DEMO_SCENARIO.md)](./docs/LIVE_DEMO_SCENARIO.md)**
  - 최종 발표 라이브 시연 동선, 사전 점검·Go/No-Go 판단, 장애 시 백업 영상·GIF·스크린샷 전환 기준
- **[최종 발표 자료 (docs/presentation/)](./docs/presentation/)**
  - 발표 슬라이드(`index.html`, 브라우저로 열기), 발표 대본(`SCRIPT.md`), 리허설 준비·기록(`REHEARSAL.md`), 예상 질문과 답변(`QNA.md`)
- **[AI 에이전트 작업 지침 (AGENTS.md)](./AGENTS.md)**
  - 코딩 에이전트가 본 저장소에서 작업할 때 준수해야 할 기술 스택·도메인 정책·코드 프리즈 규칙

### GitHub 협업 템플릿
- [PR 템플릿](./.github/PULL_REQUEST_TEMPLATE.md)
- [기능 구현 이슈 템플릿](./.github/ISSUE_TEMPLATE/feature_request.md)
- [버그 리포트 이슈 템플릿](./.github/ISSUE_TEMPLATE/bug_report.md)

---

## 5. 로컬 실행 가이드

> **채점 기준 준수 사항**: 외부 평가자가 `README.md`만 보고도 프로젝트를 바로 실행할 수 있도록 초기 보일러플레이트 구성 직후 실제 명령어와 환경 변수 예시를 상세히 유지합니다.

### 5.1 저장소 클론 및 Node.js 서버 실행 (`server/`)

#### 방법 A: Docker 기반 Dev Container 사용 (권장)
1. 저장소를 클론한 뒤 VS Code / Cursor에서 열기
2. **Reopen in Container** 선택 (`.devcontainer/`가 Node.js 24, `pnpm`, PostgreSQL 17, Prisma 7 클라이언트 생성 및 마이그레이션을 자동 준비)
3. 컨테이너 터미널에서 서버 실행:
   ```bash
   cd server
   pnpm run dev
   ```

#### 방법 B: Docker Compose PostgreSQL + 로컬 Node.js 실행
```bash
git clone https://github.com/Baw-Appie/DisasterAlert.git
cd DisasterAlert
docker compose up -d postgres

cd server
cp .env.example .env   # SAFETYDATA_API_KEY, DATABASE_URL, APNs(.p8), DIDIMDOL_RECEIVER_ENABLED, TEST_PUSH_API_KEY 등 설정
pnpm install
pnpm run prisma:migrate:deploy
pnpm run dev
```

서버 린트 및 테스트 검증:
```bash
cd server
pnpm run lint
pnpm test
```

### 5.2 iOS 앱 실행 (`ios/`)

#### 검증 환경
| 항목 | 값 |
| :--- | :--- |
| macOS / Xcode | macOS 27.3 / Xcode 27.3 |
| 권장 시뮬레이터 | `iPhone 18 Pro` (iOS 27.3) |
| 최소 지원 버전 | iOS 17.0 (`IPHONEOS_DEPLOYMENT_TARGET`) |
| 외부 의존성 | 없음 (Swift Package·CocoaPods 미사용, 별도 `.xcworkspace` 없음) |
| 번들 ID / 스킴 | `com.stella-it.DisasterAlert` / `DisasterAlert` |

#### 실행 순서
1. Xcode에서 **`ios/DisasterAlert.xcodeproj`**를 엽니다.
2. 상단 스킴을 `DisasterAlert`, 실행 대상을 `iPhone 18 Pro` 시뮬레이터로 선택하고 실행합니다 (`Cmd + R`).
   - 시뮬레이터 빌드는 팀 계정 없이도 `Sign to Run Locally`로 서명되어 실행됩니다. Xcode가 서명 오류를 표시하면 `DisasterAlert` 타깃 → **Signing & Capabilities**에서 Team을 본인 계정 또는 `None`으로 바꿉니다. 실기기 설치와 실제 APNs 수신에만 Apple 개발자 계정이 필요합니다.
3. 첫 실행 시 알림·위치 권한을 허용하면 `맞춤 알림`, `주변 알림`, `통합 검색`, `설정` 탭을 모두 확인할 수 있습니다.

#### 연결 서버 (기본값: 운영 서버)
앱은 별도 설정 없이 **운영 서버 `https://disasteralert.appie.dev`**에 연결됩니다(`ios/Config/Info.plist`의 `DisasterAlertAPIBaseURL`). 로컬 서버를 띄우지 않아도 실제 재난문자 데이터로 바로 확인할 수 있습니다.

5.1의 로컬 서버(`http://127.0.0.1:3000`)에 붙이려면 아래 두 방법 중 하나를 사용합니다. 시뮬레이터는 Mac의 `127.0.0.1`에 그대로 접속하며, 로컬 HTTP 접속은 `NSAllowsLocalNetworking`으로 허용되어 있습니다.

- **방법 A — 앱 내 개발자 모드**: `설정` 탭 → `개발자 설정 > 개발자 모드` → `개발자 모드 사용` 켜기 → `데이터 연동 서버`에 `http://127.0.0.1:3000` 입력 후 `서버 주소 저장`. 개발자 모드를 끄면 저장한 주소는 무시되고 운영 서버로 돌아갑니다.
- **방법 B — 환경 변수**: Xcode `Product > Scheme > Edit Scheme… > Run > Arguments > Environment Variables`에 `DISASTER_ALERT_API_BASE_URL=http://127.0.0.1:3000`을 추가합니다. 터미널에서는 아래처럼 실행합니다.
  ```bash
  SIMCTL_CHILD_DISASTER_ALERT_API_BASE_URL=http://127.0.0.1:3000 \
    xcrun simctl launch --terminate-running-process booted com.stella-it.DisasterAlert
  ```

서버 주소 우선순위는 `개발자 모드의 커스텀 주소(개발자 모드가 켜진 경우만) → DISASTER_ALERT_API_BASE_URL → Info.plist → 운영 기본값`입니다(`APIConfiguration.currentBaseURL`).

#### 푸시 알림 확인
- 실제 APNs 수신은 실기기와 서버의 APNs 키(`.p8`) 설정이 필요합니다.
- 시뮬레이터에서는 서버 재배포와 같은 형식의 페이로드를 주입해 푸시 탭 → 상세 딥링크를 확인할 수 있습니다. 페이로드와 명령은 [라이브 데모 시나리오 부록 A](./docs/LIVE_DEMO_SCENARIO.md#부록-a-콜드-스타트-푸시-페이로드)에 있습니다.

#### 린트 및 단위 테스트
```bash
# SwiftLint (CI와 같은 --strict 기준)
cd ios && swiftlint lint --strict

# iOS 단위 테스트 (저장소 루트에서 실행, XCTest 72개)
xcodebuild test \
  -project ios/DisasterAlert.xcodeproj \
  -scheme DisasterAlert \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

`ios-simulator-skill`로 같은 테스트를 실행하는 방법과 시뮬레이터 시나리오 검증 명령은 [테스트 방법 및 결과 요약 §4](./docs/TEST_RESULTS_SUMMARY.md#4-재현-방법)에 있습니다.
