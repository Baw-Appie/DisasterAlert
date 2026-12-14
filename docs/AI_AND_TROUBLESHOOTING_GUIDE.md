# AI 활용 및 트러블슈팅 기록 가이드 (AI_AND_TROUBLESHOOTING_GUIDE)

본 문서는 프로젝트 핵심 평가 항목인 **기술력(AI 활용 과정 및 Skill 등 AI 표준 기술 적용)**과 **도전과 해결(문제 해결 과정 및 AI 오답 교정 사례)**을 팀 **undefined**가 체계적으로 실천하고 기록하기 위한 가이드입니다.

---

## 1. AI 도구 및 표준 기술(`ios-simulator-skill`) 활용 원칙

### 1.1 AI 활용 기본 원칙
1. **이해 없는 복붙 금지**: AI가 생성한 SwiftUI 및 Node.js 코드는 작성자가 동작 원리와 엣지 케이스를 완전히 이해하고 검증한 뒤에만 커밋합니다.
2. **규칙 문서 기반 지시**: AI에게 작업을 요청할 때 `AGENTS.md`, `docs/CODE_CONVENTION.md`, `docs/PROJECT_CHARTER.md`를 기준으로 삼게 하여 도메인 정책(`포함 키워드 우선`, `위급재난 예외 사용자 선택 제공` 등)과 `SwiftLint` 규칙을 일관되게 준수합니다.
3. **핵심 로직 테스트 동반**: 키워드 우선순위 판별, 지역 매칭, 다조건 검색 쿼리 등 핵심 비즈니스 로직 작성 시 경계값 단위 테스트를 함께 작성하여 검증합니다.

### 1.2 AI 표준 기술 활용: `ios-simulator-skill`
본 프로젝트에서는 AI 표준 기반 기술인 **`ios-simulator-skill`**을 iOS 개발 및 검증 워크플로우에 활용합니다.

- **주요 활용 목적**:
  - SwiftUI 화면 구현 및 수정 후 에이전트가 직접 iOS Simulator에서 앱을 빌드·실행하여 레이아웃과 화면 전환을 검증
  - 관심 지역 선택, 포함/제외 키워드 등록, 위급재난 예외 토글, 다조건 검색 등 사용자 시나리오의 실제 UI 인터랙션 테스트 자동화
  - PR 첨부 및 발표 자료용 시뮬레이터 화면 확인 효율화

---

## 2. AI 활용 내역 기록부 (상시 업데이트)

발표 자료와 평가 대응에 바로 활용할 수 있도록 의미 있는 AI 활용 사례가 생길 때마다 아래 표에 누적 기록합니다.

| 날짜 | 작업 단계 / 기능 | 사용한 AI 도구 / 표준 기술 | 어떻게 활용했는가 (프롬프트 전략 / 검증 방식) | 얻은 효과 |
| :--- | :--- | :--- | :--- | :--- |
| `2026-11-25` | 프로젝트 초기 규칙 설계 | 코딩 에이전트 | 과제 공지·필수 진행항목과 팀 undefined의 기술 스택(SwiftUI, SwiftLint, Node.js, 재난안전데이터 공유 플랫폼)·필터 정책을 결합해 초기 문서 체계 구축 | 초기 협업 표준 및 ADR 정립 시간 단축 |
| `2026-11-26` | 기본 SwiftUI 클라이언트 UI 및 법정동 계층 구축 | 코딩 에이전트 + iOS Simulator 검증 | `AGENTS.md`·`CODE_CONVENTION.md` 기준으로 안전 알림 기록·상세·설정(시·도→시·군·구→읍·면·동, 포함 우선 키워드 필터, 긴급알림 예외) 구현 및 시뮬레이터 단위 테스트 실행 | 표준 도메인 분리 구조 및 16개 시·도 법정동 데이터 정합성 확보 |
| `2026-12-02` | 재난안전데이터(`DSSP-IF-00247`) Node.js API 및 iOS 클라이언트 실데이터 연동 (`#13`) | 코딩 에이전트 + 실시간 API 검증 + iOS Simulator 검증 | 실제 `safetydata.go.kr`(`dataSn=228`) 응답을 대조해 오름차순 페이징·발송기관 후위 표기·일반구 상위 시 매핑 규칙을 도출하고 Fastify 조회/검색 API 및 SwiftUI 피드·주변·통합검색 탭을 연동 | 공공 API 실데이터 정합성 확보 및 서버·iOS 통합 테스트 자동화 |
| `2026-12-02` | 재난문자 목록 offset 페이지네이션 및 좁은 화면 레이아웃 개선 (`#15`) | 코딩 에이전트 + 상호 코드 리뷰 + iOS Simulator 시각 검토 | 공통 `AlertPaginationController` 설계 및 코드 리뷰·시뮬레이터 검증으로 Task 취소 오탐, 요청 경합, 좁은 화면·큰 글자 헤더 깨짐을 단계적으로 교정 | 3개 탭(맞춤·주변·검색) 일관된 페이징 UX 및 경합 방지 단위 테스트 확보 |
| `2026-12-03` | 맞춤 알림 피드 로컬 캐싱 및 오프라인 보기 배너 (`#17`) | 코딩 에이전트 + 단위 테스트 (`AlertFeedCacheTests`) | 원자적 JSON 파일 캐시(`FileAlertFeedCache`)와 서버 `syncedAt` 전달 경로를 설계하고 콜드 스타트·새로고침 실패·복구 시나리오를 테스트 주도 검증 | 네트워크 장애 시에도 최근 재난문자 오프라인 열람 및 마지막 동기화 시각 안내 구현 |
| `2026-12-04` | 안전디딤돌 FCM 실시간 수신 및 기기별 APNs 재배포 (`#25`) | 코딩 에이전트 + PostgreSQL/Prisma 7 통합 테스트 | `push-receiver-v2` 단일 FCM 수신과 Prisma 7 영속화(`FcmReceiverRepository`), 포함 우선(`include_and_exclude`)·위급재난 예외·일반구 매칭 푸시 필터 엔진 구현 및 단위/통합 테스트 검증 | 인앱 피드와 동일한 도메인 정책을 유지하는 실시간 푸시 재배포 파이프라인 완성 |
| `2026-12-05` | iOS APNs 기기 등록 및 필터 설정 자동 동기화 (`#27`) | 코딩 에이전트 + `ios-simulator-skill` 검증 + 단위 테스트 | `embedded.mobileprovision` 기반 APNs 환경 자동 판별, 10자리→5자리 법정동코드 매핑, 350ms 디바운스·시퀀스 번호 동기화 관리자 구현 및 시뮬레이터 상태 UI 검증 | 설정 변경 시 서버와 안전하게 동기화되는 APNs 등록 흐름 및 경계값 테스트 스위트 2종 확보 |
| `2026-12-06` | iOS 운영 서버 주소 적용 및 개발자 모드 분리 (`#29`) | 코딩 에이전트 + `SwiftLint --strict` + `xcodebuild test` + iOS Simulator(`simctl`) 캡처 검증 | 기본 서버를 운영 주소로 바꾸면서 "디버그 UI만 숨기면 예전에 저장한 로컬 주소로 요청이 계속 나가는" 경로를 찾아 `APIConfigurationTests`(개발자 모드 게이트·주소 정규화·토글 영속화 3개)로 고정하고, 운영 서버 실데이터 목록·일반 설정(개발자 모드 꺼짐)·개발자 모드 켜짐 화면 3종을 시뮬레이터 캡처로 확인 | 일반 사용자는 별도 설정 없이 운영 서버에 연결되고, 개발자 모드를 끄면 로컬 테스트 주소가 남아 있어도 운영 서버로 자동 복귀 |
| `2026-12-07` | 관심 지역 별칭·생활권 배지 및 빠른 필터 칩 (`#31`) | 코딩 에이전트 + `ios-simulator-skill` 검증 | `SubscribedRegion` 별칭 모델 확장, 피드 빠른 필터 바·배지 컴포넌트 구현 및 시뮬레이터 다중 화면 검증 | 다중 생활권(우리 집·부모님 댁 등)을 한눈에 구분하고 즉시 전환하는 UX 고도화 |
| `2026-12-07` | 푸시 알림 탭 → 재난문자 상세 딥링크 (`#33`) | 코딩 에이전트 + SwiftLint 공식 Docker 이미지(`0.59.1`, `--strict`) + Linux Swift 툴체인 단위 테스트 | 서버 payload 필드(`smsTrsmSn`·`bAddrCd`)와 단건 조회 라우트를 근거로 "서버 상세 조회 → 없으면 payload 폴백" 상태 전이를 설계. Mac이 없는 환경이라 Foundation 계층(도메인·네트워크·라우터·뷰모델)만 임시 SwiftPM 패키지로 묶어 단위 테스트 21개를 실행하고, Xcode 빌드가 필요한 SwiftUI 파일은 PR에 미검증 항목으로 명시 | 콜드 스타트를 포함한 알림 탭 → 맞춤 알림 탭 전환 → 상세 진입 흐름 구현, 서버에 아직 없는 재난문자도 푸시 내용으로 표시하는 상태 전이를 단위 테스트로 고정 (실제 푸시 탭 확인은 PR 시점 미완료, 아래 사례 #8) |
| `2026-12-08` | 상세 화면 가족 공유·북마크 보관함·본문 자동 링크 (`#35`) | 코딩 에이전트 + `SwiftLint --strict` + `xcodebuild test` + iOS Simulator(`simctl`) 캡처 검증 | 이슈 #35·PR #36에 오탐 반례(`119번길`·`119명`·`110mm`·날짜·시각)와 `en_US` 로케일 문제를 정리하고, 오탐 반례는 `AlertMessageLinkFormatterTests` 3개 테스트(`AlertDetailFeaturesTests.swift` 전체 7개 중)의 입력·기대값으로 고정. `DebugLaunchRoute`(`detail`·`feed`·`bookmarks`·`bookmarksEmpty`)로 4개 상태를 렌더링해 캡처 검토 | 로케일과 무관하게 국내 전화번호·URL을 링크로 표시하고 오프라인 보관함 구현, 캡처 검토로 Large Title 가림 결함 교정 |
| `2026-12-08` | 실시간 푸시 수신 직후 `AlertsService` 임시 캐시 연동 (`#37`) | 코딩 에이전트 + `pnpm lint`·`pnpm test`(`buildApp` + `app.inject` 통합 시나리오) + GitHub Actions CI | 에이전트가 기존 수신기·파서·지역 카탈로그·iOS 폴백 코드를 먼저 읽고 `#33`부터 남아 있던 미검증 전제(`smsTrsmSn` = 공공 API `SN`)를 설계에 반영해 정리 규칙을 추가했고, 시계를 주입한 통합 테스트로 "수신 → 즉시 200 → 정식 교체 → 중복 제거 → 만료" 수명 주기를 고정 | 푸시 직후 탭해도 상세 200·목록 최상단 노출, 공공 API 반영 시 정식 데이터로 자동 교체 (서버 테스트 35개 중 34개 통과, DB 통합 1개는 환경상 건너뜀) |
| `2026-12-14` | 4주차 iOS 시뮬레이터 통합 검증 (필터 설정·검색·예외 상태·접근성) | **`ios-simulator-skill` v1.8.0** (`sim_health_check.sh`, `simctl_boot.py`, `build_and_test.py`, `screen_mapper.py`, `navigator.py`, `gesture.py`, `keyboard.py`, `privacy_manager.py`, `location.py`, `app_launcher.py`, `container.py`, `accessibility_audit.py`) | `npx skills add conorluddy/ios-simulator-skill`으로 표준 경로(`.agents/skills/ios-simulator-skill/`)에 설치하고 `iPhone 18 Pro` 시뮬레이터에서 접근성 트리 기반으로 앱 빌드·실행·단위 테스트(72/72), 포함 우선 키워드/위급재난 토글/UserDefaults 영속화, 다조건 검색·빈 결과, 위치 권한 거부→GPS 복구, 오프라인 캐시·네트워크 오류, WCAG 접근성 감사를 일괄 검증 | 스크린샷 캡처 위주 검증을 넘어 `ios-simulator-skill` 스크립트 기반 재현 가능한 UI·예외 상태·접근성·단위 테스트(72/72 통과, Critical/Warning 0건) 실행 근거 확보 (상세 기록은 아래 2.1 참고) |

### 2.1 `ios-simulator-skill` 4주차 통합 검증 실행 기록 (`2026-12-14`)

- **실행 환경**: macOS 27.3, Xcode 27.3, Python 3.15, `idb` / `idb-companion` 1.7.8, `ios-simulator-skill` v1.8.0 (`.agents/skills/ios-simulator-skill/`), 대상 시뮬레이터 `iPhone 18 Pro` (`C30AE966-62F8-4ECB-B09C-1F9C64154610`), 번들 ID `com.stella-it.DisasterAlert`
- **사전 점검 및 빌드·단위 테스트**:
  - `sim_health_check.sh`: 9개 환경 점검 항목 전원 통과 (`Environment is ready for iOS simulator testing`)
  - `simctl_boot.py --udid C30AE966-62F8-4ECB-B09C-1F9C64154610 --wait-ready`: `4.2s` 부팅 완료
  - `build_and_test.py --project ios/DisasterAlert.xcodeproj --scheme DisasterAlert --simulator "iPhone 18 Pro" --run`: `Build: SUCCESS (0 errors, 0 warnings) [xcresult-20261214-124920]`, `Launched: com.stella-it.DisasterAlert on iPhone 18 Pro (pid 7248)`
  - `build_and_test.py --project ios/DisasterAlert.xcodeproj --scheme DisasterAlert --simulator "iPhone 18 Pro" --test --no-parallel`: **`Tests: PASS (72/72 passed, 11.5s) [xcresult-20261214-130224]`**

| 검증 시나리오 | 사용한 `ios-simulator-skill` 스크립트 | 실행 내용 | 확인된 결과 |
| :--- | :--- | :--- | :--- |
| **1. 필터 설정 (포함 우선·위급재난 토글·영속화)** | `navigator.py`, `screen_mapper.py`, `container.py` | 설정 → 키워드 필터에서 제외 키워드(`기상청`)·포함 키워드(`고성군`)를 `--set-value`로 등록하고 `"포함·제외 키워드 함께 사용 (포함 우선)"` 선택. 설정 화면에서 `긴급알림(Critical Alert) 사용하기` 스위치를 `--expect 1` → `--expect 0`으로 왕복 토글 후 `container.py --userdefaults` 확인 | `com.undefined.disasteralert.filterRule.v1` 영속화 확인(`includeAndExclude`, `고성군`/`기상청`, `isEmergencyOverrideEnabled: true`). 피드 복귀 시 `고성군`과 `[기상청]`을 동시에 포함한 대설 재난문자 2건이 제외되지 않고 유지됨(포함 키워드 우선). 상세 화면(`--deep`)에서 본문 URL(`scbs033.kma.go.kr`) 자동 링크·`보관함에 저장`·`가족 공유` 노출 확인 |
| **2. 다조건 통합 검색 & 빈 결과(`Empty`) 예외 상태** | `navigator.py`, `gesture.py`, `keyboard.py`, `screen_mapper.py` | `통합 검색` 탭에서 `"대설"` 입력 후 `"조건으로 재난문자 검색"` 탭 및 `gesture.py --scroll down`으로 결과 확인. 이어서 `keyboard.py --dismiss` 후 미일치 키워드 `"존재하지않는재난키워드99999"` 검색 | `"대설"` 검색 시 당일 기상청 대설 재난문자 2건 노출 확인. 미일치 키워드 검색 시 재난문자 버튼 0건의 빈 결과 상태 전환 확인 |
| **3. 위치 권한 거부(`Permission Denied`) → GPS 복구** | `privacy_manager.py`, `location.py`, `navigator.py`, `screen_mapper.py` | `privacy_manager.py --revoke location --scenario "week4-integration" --step 1` 실행 후 `주변 알림` 탭 진입. 이어서 `--grant location --step 2`, `location.py --lat 37.5665 --lng 126.9780`(서울시청), `"위치 갱신"` 탭 실행 후 `location.py --clear`로 초기화 | 권한 거부 상태에서 `"위치 갱신"`, `"기기 설정 열기"`, `"관심 지역 설정하기"` 복구 UI 노출 확인. 권한 허용 및 서울 좌표 주입 후 서울특별시 주변 재난문자(`[서울교통공사]`, `[서울특별시]`, `[중랑구]`, `[구로구]`) 즉시 복구 확인 |
| **4. 오프라인 캐시 배너 & 네트워크 오류(`Error`) 상태** | `app_launcher.py`, `navigator.py`, `screen_mapper.py` | `app_launcher.py --restart com.stella-it.DisasterAlert --env DISASTER_ALERT_API_BASE_URL=http://127.0.0.1:1`로 응답 불가 API 환경 주입 후 `맞춤 알림` 및 `통합 검색` 탭 확인 | `맞춤 알림`에서 `"다시 시도"`와 함께 캐시된 재난문자 목록이 유지되는 오프라인 보기 상태 확인, `통합 검색`에서 `"다시 시도"` 네트워크 오류 복구 UI 확인 |
| **5. 접근성(WCAG) 감사** | `accessibility_audit.py` | 피드 정상 상태 및 오프라인 보기 상태에서 각각 접근성 감사 실행 | 정상 상태 `Critical: 0, Warning: 0, Info: 12`, 오프라인 상태 `Critical: 0, Warning: 0, Info: 10` (`no_identifier` 안내 외 치명·경고 0건) |

---

## 3. 도전과 해결 & AI 오답 교정 로그 (필수 기록!)

> **왜 지금 바로 적어야 하나요?**
> 개발 도중 겪은 난관과 **"AI가 틀렸을 때 어떻게 발견하고 바로잡았는지"**는 시간이 지나면 구체적인 에러 메시지와 원인을 잊어버리기 쉽습니다. 문제를 해결한 직후(또는 PR 작성 시) 아래 템플릿으로 즉시 남깁니다.

### 기록 템플릿 (복사하여 하단에 누적 추가)

```markdown
### [사례 #번호] 문제 제목 (YYYY-MM-DD, 관련 이슈/PR: #이슈번호)

1. **상황 및 마주친 문제**
   - 어떤 기능을 개발하던 중 어떤 문제(버그, 데이터 포맷 불일치, API 응답 지연, 레이아웃 이슈 등)가 발생했는가?

2. **AI의 초기 제안과 틀렸던 지점 (AI 오답 사례인 경우 필수 작성)**
   - AI가 처음 제시한 코드나 해결책은 무엇이었는가?
   - 왜 틀렸거나 DisasterAlert 정책에 맞지 않았는가?
     *(예: 재난안전데이터 공유 플랫폼 응답 필드명을 실제 스펙과 다르게 가정함, 포함 키워드와 제외 키워드 동시 매칭 시 제외를 우선 처리하여 정책과 반대로 동작함, SwiftLint 규칙에 위배되는 강제 언래핑 코드를 생성함 등)*

3. **원인 분석 및 해결 과정**
   - 어떤 검증(공식 API 응답 대조, 단위 테스트, SwiftLint 검사, ios-simulator-skill 실행 확인 등)을 통해 원인을 파악했는가?
   - 최종적으로 어떻게 문제를 바로잡았는가?

4. **검증 결과 및 배운 점**
   - 재발 방지를 위해 추가한 테스트 케이스나 규칙은 무엇인가?
```

---

## 4. 누적 트러블슈팅 로그

> **발표용 대표 난관**: [사례 #8] 실시간 푸시(FCM)와 공공 API(`DSSP-IF-00247`)의 반영 시차 해소 (`#33` + `#37`)
> 같은 재난문자가 서로 다른 두 경로(실시간 푸시 / 공공 API 조회)로 서로 다른 시점에 들어와 "푸시를 탭하면 상세가 없다(404)"는 구조적 빈틈이 있었고, 이를 iOS 폴백 상세와 서버 임시 알림 캐시(`isProvisional`)의 두 겹 구조로 메우고 통합 테스트로 수명 주기를 고정한 과정입니다(실제 FCM·공공 API 종단 검증은 남은 과제).

### [사례 #1] `code.go.kr` 법정동코드 파싱 시 세종특별자치시(`3611000000`) 누락 교정 (2026-11-26)

1. **상황 및 마주친 문제**
   - 설정 화면의 `시·도 → 시·군·구 → 읍·면·동` 알림지역 선택 기능을 위해 행정표준코드관리시스템(`code.go.kr`) 법정동코드 전체자료를 수집·정제하던 중, 시·도 개수가 예상(16개, 전남광주통합특별시 반영 기준)보다 1개 적은 15개로 생성됨.

2. **AI의 초기 제안과 틀렸던 지점**
   - 초기 파서 스크립트에서 10자리 법정동코드 중 뒤 8자리가 `00000000`인 행(`code[2:] == "00000000"`)만 광역 시·도로 분류함.
   - 그러나 **세종특별자치시**는 광역과 기초가 통합된 단층제 행정구역이어서 `3600000000` 코드가 존재하지 않고 `3611000000`으로만 등록되어 있어 시·도 목록에서 누락됨.

3. **원인 분석 및 해결 과정**
   - 생성된 `Regions.json`의 시·도 목록을 출력해 대조한 결과 `3611000000 세종특별자치시`가 빠진 것을 확인함.
   - 파서에 단층제 코드(`3611000000`) 분기 처리를 추가하여 `세종특별자치시 → 세종시 → 조치원읍/다정동 등` 3단계 선택 흐름이 다른 시·도와 동일하게 동작하도록 수정함(최종 16개 시·도, 256개 시·군·구, 5,067개 읍·면·동 반영).

4. **검증 결과 및 배운 점**
   - 재발 방지를 위해 `AlertFilterServiceTests`에 `testBundledRegionCatalogLoadsAllProvincesIncludingSejong()` 단위 테스트를 추가하여 번들 JSON 내 `세종특별자치시` 포함 여부를 자동 검증함.

### [사례 #2] 재난안전데이터(`DSSP-IF-00247`) 오름차순 페이징·발송기관 후위 표기·일반구 상위 시 매핑 보정 (2026-12-02)

1. **상황 및 마주친 문제**
   - `safetydata.go.kr` 행정안전부 긴급재난문자(`dataSn=228`, `DSSP-IF-00247`) API를 Node.js 서버 및 iOS 클라이언트에 연동하던 중 3가지 실제 데이터 특성 이슈를 발견함.
   - 첫째, `crtDt` 없이 `pageNo=1`을 호출하면 최신 알림이 아니라 **2023년 초기 알림부터 오름차순**으로 반환됨.
   - 둘째, 본문(`MSG_CN`)에 `[실제] 북한 항공기 추정 비행체 ... [경상북도]`처럼 선두 상태 태그(`[실제]`)와 말미 발송기관(`[경상북도]`)이 동시에 존재함.
   - 셋째, 법정동 카탈로그(`Regions.json`)에는 `수원시 영통구`처럼 일반구 단위로만 등록된 지자체가 공공 API 수신지역(`RCPTN_RGN_NM`)에서는 `"경기도 수원시"` 전체 단위로 내려오는 케이스가 존재함.

2. **AI의 초기 제안과 틀렸던 지점**
   - 일반적인 REST API 관례만 가정해 `pageNo=1` 조회만으로 최신 재난문자가 내려올 것이라 가정하거나, 정규식 `^\[([^\]]+)\]`로 문자열 맨 앞 대괄호만 추출하면 2023년 데이터가 노출되고 발송기관이 `"실제"`로 오분류될 위험이 있었음.
   - 또한 `targetDistrict == subscribedDistrict` 완전 일치만 검사하면 `"경기도 수원시"` 전체 알림이 `"경기도 수원시 영통구"` 구독자에게 누락됨.

3. **원인 분석 및 해결 과정**
   - 실제 `DSSP-IF-00247` 엔드포인트의 다건 샘플 응답을 직접 호출·분석하여 KST 기준 당월·전월 `crtDt=YYYYMM` 조회 및 `totalCount > rows.length` 시 마지막 페이지 추가 조회 로직을 `SafetyDataClient`에 반영함.
   - `SafetyDataParserService`에서 말미 `[기관명]`을 우선 추출하고 비기관 태그(`실제`, `훈련`, `대피명령` 등)를 제외하도록 구현함.
   - 서버 `RegionCatalogService`와 iOS `AlertFilterService` 양쪽에 일반구 상위 시(`수원시` ↔ `수원시 영통구`) 계층 매칭 및 전국 발령(`targetRegions` 빈 배열) 매칭을 추가함.

4. **검증 결과 및 배운 점**
   - 서버 `safety-data-parser.service.test.js`·`alerts.routes.test.js` 및 iOS `SafetyDataAPIDecodingTests`(`#29`에서 `AlertAPIDecodingTests`로 이름 변경)에 해당 경계 케이스 단위 테스트를 추가하여 재발을 방지함.

### [사례 #3] 목록 페이지네이션 비동기 취소(`Task.isCancelled`) 오탐 및 좁은 화면 헤더·하단 행 레이아웃 수정 (2026-12-02, 관련 이슈/PR: #15 / PR #16)

1. **상황 및 마주친 문제**
   - 맞춤 피드·주변 알림·통합 검색에 offset 페이지네이션과 전체 건수 표시를 도입한 뒤 리뷰 및 시뮬레이터 시각 검토 과정에서 3가지 문제가 드러남.
   - 첫째, 당겨서 새로고침이나 탭 전환으로 진행 중인 비동기 `Task`가 취소될 때 `CancellationError`가 사용자에게 네트워크 오류 메시지로 표시되었고, 새 조회 조건이 실패한 뒤 "더 보기"를 누르면 실패한 조건으로 추가 로드가 시도되거나 밀려서 버려진 위치 조회 결과가 주변 알림 캐시 키를 덮어쓰는 경합이 발생함.
   - 둘째, 좁은 화면 및 큰 글자(Dynamic Type) 환경에서 주변 알림·검색 결과 헤더가 잘리거나 한 줄에 겹쳐 표시됨.
   - 셋째, "더 보기" 버튼 내부의 진행 문구가 버튼 `tint` 색상을 상속받아 대비가 떨어졌고, 맞춤 알림 건수 요약이 필터 적용 전/후 건수를 혼동하게 표기됨.

2. **AI의 초기 제안과 틀렸던 지점**
   - 초기 생성된 `AlertPaginationController`는 `catch` 블록에서 `Task.isCancelled`를 구분하지 않고 모든 오류를 동일하게 `firstPageErrorMessage`에 기록했으며, `loadFirstPage`가 결과 반영 여부를 반환하지 않아 호출 측 ViewModel이 무효화된 응답을 식별할 수 없었음.
   - 헤더 UI 역시 고정 `HStack` 배치로 작성되어 Dynamic Type 확대 시 레이아웃이 무너졌고, SwiftUI `Button` 라벨의 기본 tint 상속에 따른 가독성 저하를 놓침.

3. **원인 분석 및 해결 과정**
   - 2인 상호 코드 리뷰와 iOS 시뮬레이터 시각 검증을 통해 취소·경합·시각 결함을 각각 분리해 수정함(`bef2939`, `09d9c58`).
   - `AlertPaginationController`에 `requestGeneration` 세대 카운터와 `loadFirstPage`의 `Bool` 반환값(최신 세대 반영 여부)을 도입하고, `Task.isCancelled` 시 오류 표시를 생략하며 마지막으로 성공한 `activeFetcher`만 유지하도록 교정함.
   - 주변 알림·검색 결과 헤더에는 `ViewThatFits`를 적용해 공간이 부족할 때 자동으로 2줄 배치되도록 전환했고, 하단 진행 문구 색상을 시스템 보조 회색으로 고정하며 맞춤 알림 요약을 `"불러온 최근 알림 M / N건 (필터 적용 전)"`으로 명확화함.

4. **검증 결과 및 배운 점**
   - `AlertPaginationTests`에 취소 처리·세대 경합·실패 후 마지막 성공 조건 유지 테스트를 추가하고 `SafetyDataAPIDecodingTests`(현 `AlertAPIDecodingTests`)의 검색 페이징 쿼리 테스트를 복원함(`545e6d2`).
   - 비동기 UI 상태 관리에서는 "요청 취소"와 "실제 네트워크 오류"를 반드시 분리해야 하며, 시뮬레이터 시각 검토가 정적 테스트로 잡히지 않는 대비·줄바꿈 결함을 조기에 걸러준다는 점을 확인함.

### [사례 #4] 오프라인 캐시 복원 시 `syncedAt` 동기화 시각 보존 및 오프라인 추가 페이지네이션 충돌 차단 (2026-12-03, 관련 이슈/PR: #17 / PR #18)

1. **상황 및 마주친 문제**
   - 네트워크 장애·일시적 서버 단절 시에도 최근 맞춤 재난문자를 확인할 수 있도록 로컬 캐시와 오프라인 보기 배너(`"마지막 동기화 YYYY.MM.dd HH:mm · 오프라인 보기"`)를 구현하던 중 두 가지 경계 케이스가 발생함.
   - 첫째, 앱을 오프라인 상태로 콜드 스타트해 로컬 캐시 스냅샷을 복원한 뒤 사용자가 목록 하단으로 스크롤하면, 서버 연결이 없는 상태에서 이전 `totalCount` 기준으로 추가 페이지 로드("더 보기")가 노출·시도될 위험이 있었음.
   - 둘째, 이미 온라인으로 데이터를 불러온 뒤 당겨서 새로고침이 실패해 오프라인 모드로 전환될 때 마지막 성공 동기화 시각(`syncedAt`)이 유실되거나, 앱 강제 종료 중 파일 쓰기가 중단되면 캐시 JSON이 깨질 위험이 있었음.

2. **AI의 초기 제안과 틀렸던 지점**
   - 단순 `UserDefaults` 저장이나 일반 파일 덮어쓰기는 대용량 목록 직렬화 및 부분 쓰기 손상에 취약하며, 캐시 복원 시 서버 `totalCount`와 `activeFetcher`를 그대로 두면 오프라인 상태에서 추가 페이지네이션 UI가 비정상 노출됨.

3. **원인 분석 및 해결 과정**
   - 앱 캐시 디렉터리에 `NSLock`과 `.atomic` 옵션을 적용한 `FileAlertFeedCache`를 구현하고 최대 저장 건수를 `AlertPageSize.serverMaximum`으로 제한하며, 디스크 쓰기 실패가 온라인 피드 동작을 방해하지 않도록 격리함.
   - `AlertDTO` → `AlertPage` → `CachedFeedSnapshot` 경로로 서버 `syncedAt` 타임스탬프를 일관되게 매핑하고, `AlertPaginationController.restoreCachedSnapshot(_:)`에서 `activeFetcher = nil` 및 `totalCount = snapshot.alerts.count`로 설정해 오프라인 보기 중 추가 페이지네이션을 안전하게 비활성화함.
   - `AlertFeedViewModel`에서 새로고침 실패 시 최초 성공 동기화 시각을 보존하고, 네트워크 복구로 조회에 성공하면 `OfflineFeedBannerView`를 즉시 해제하도록 상태 전이를 정리함.

4. **검증 결과 및 배운 점**
   - `AlertFeedCacheTests` 단위 테스트 6종(원자적 저장/복원, 최대 건수 제한, 오프라인 콜드 스타트 복원, 새로고침 실패 시 동기화 시각 보존, 네트워크 복구 시 배너 해제 등)을 작성해 전 항목 통과를 검증함.

### [사례 #5] 안전디딤돌 FCM 단일 수신기 영속화·중복 방지 및 서버-클라이언트 필터 정책·Docker 권한 일치화 (2026-12-04, 관련 이슈/PR: #25 / PR #26, `0b6f3d9`)

1. **상황 및 마주친 문제**
   - MVP 조기 완료 후 ADR-004에 따라 안전디딤돌 FCM 실시간 수신 → 기기별 APNs 재배포 파이프라인을 Node.js 서버에 구현하고 Docker 환경에 배포하는 과정에서 3가지 난관이 발생함.
   - 첫째, `push-receiver-v2`의 기본 파일 저장 방식(`credentials.json`, `persistentIds.json`)을 그대로 쓰면 컨테이너 재시작·재배포 시 FCM 자격 증명이 초기화되어 매번 새 토큰을 등록하거나 이미 발송한 `persistentId` 알림을 중복 재배포할 위험이 있었음.
   - 둘째, 초기 `/v1/devices` 서버는 단순 `allow`/`block` 단일 키워드 모드만 지원해 DisasterAlert의 핵심 정책인 **포함 키워드 우선(`IncludeKeyword > ExcludeKeyword`)**, **위급재난 예외 사용자 선택권**, **일반구 상위 시 매칭(예: `41110` 수원시 ↔ `41117` 수원시 영통구)**이 서버 푸시 필터와 불일치함.
   - 셋째, 비루트(`node`) 사용자로 실행되는 Docker 런타임 컨테이너에서 재난문자 디스크 캐시 경로(`/app/data`) 쓰기 권한 오류가 발생함(`0b6f3d9`).

2. **AI의 초기 제안과 틀렸던 지점**
   - 초기 제안은 `push-receiver-v2` 예제를 따라 로컬 JSON 파일로 자격 증명과 `persistentIds`를 관리하고, 수신 콜백에서 비동기 APNs 발송을 병렬 호출해 순서·중복 제어가 느슨했음.
   - 또한 기존 `keywords` 단일 배열 스키마만으로는 포함 키워드와 제외 키워드가 동시에 존재할 때 "포함 우선"을 판별할 수 없었고, `Dockerfile`에서 `/app/data`의 소유권을 `node:node`로 미리 생성하지 않아 런타임에 `EACCES`가 발생함.

3. **원인 분석 및 해결 과정**
   - PostgreSQL(Prisma 7)에 `FcmReceiverRepository` 스키마·마이그레이션을 추가해 단일 안전디딤돌 FCM 자격 증명과 최근 `persistentIds`를 영속화(초기 파일 시드 및 100건 주기 prune 포함)하고, `DidimdolPushReceiverService`에 직렬 큐(`#deliveryQueue`), 지수 백오프 재연결, `/health`의 `starting`/`listening` 준비 상태 연동을 구현함.
   - `PushNotificationService`와 `device-validation.service.js`를 확장해 `include_and_exclude` 모드(포함 우선), `isEmergencyOverrideEnabled`, `RegionCatalogService` 기반 일반구 상위 시 매칭, APNs 4KB 페이로드 크기 검증 및 일시 오류 재시도를 반영함.
   - Docker 권한 문제는 `server/Dockerfile`에서 `/app/data` 디렉터리를 생성·소유권(`node:node`) 지정하고 `docker-compose.yml`에 명명 볼륨(`server_data:/app/data`)을 마운트해 해결함.

4. **검증 결과 및 배운 점**
   - `didimdol-push-receiver.service.test.js`, `push-notification.service.test.js`, `device-validation.service.test.js`, `apns.client.test.js` 단위·통합 테스트 스위트를 추가해 시드·중복 방지·포함 우선·위급재난 예외·일반구 매칭을 자동 검증함.

### [사례 #6] iOS APNs 환경 자동 판별·10자리→5자리 법정동코드 매핑 및 설정 동기화 경합 방지 (2026-12-05, 관련 이슈/PR: #27 / PR #28)

1. **상황 및 마주친 문제**
   - iOS 클라이언트에서 APNs 디바이스 토큰을 발급받아 서버 `PUT /v1/devices`로 필터 설정을 자동 동기화할 때 3가지 연동 과제가 발생함.
   - 첫째, iOS `SubscribedRegion`은 읍·면·동까지 표현하는 10자리 법정동코드를 쓰지만, 안전디딤돌 FCM(`bAddrCd`)과 서버 `/v1/devices`는 5자리 시·군·구 코드(전국 `00000`, 최대 32개)와 키워드 길이·개수 제한을 검증함.
   - 둘째, 개발(Debug), Ad-Hoc, TestFlight, App Store 빌드마다 APNs 환경(`sandbox` vs `production`)이 달라 잘못된 환경을 서버에 등록하면 APNs 발송 시 `BadDeviceToken` 오류가 발생함.
   - 셋째, 사용자가 설정 화면에서 키워드나 지역을 연속으로 편집할 때마다 즉시 `PUT /v1/devices`를 전송하면 IP당 분당 60회 레이트 리밋을 소모하고, 느린 이전 응답이 최신 동기화 상태를 덮어쓰는 경합이 발생할 수 있음.

2. **AI의 초기 제안과 틀렸던 지점**
   - 초기 제안은 `#if DEBUG` 매크로만으로 `sandbox`/`production`을 결정했으나, 실제 서명 프로비저닝(`aps-environment`)과 어긋나는 배포 조합을 놓칠 수 있었고, 10자리 코드를 그대로 보내거나 중복 시·군·구 코드를 제거하지 않으면 서버 400 검증 오류를 유발함.
   - 또한 `SettingsStore` 변경 콜백마다 즉시 네트워크 요청을 보내면 연속 입력 시 중복 요청·경합이 발생함.

3. **원인 분석 및 해결 과정**
   - `APNsEnvironmentDetector`가 `DISASTER_ALERT_APNS_ENVIRONMENT` 환경변수 → 번들 내 `embedded.mobileprovision`의 `aps-environment` XML 파싱 → `#if DEBUG` 폴백 순서로 환경을 정확히 판별하도록 구현함.
   - `DeviceRegistrationPayloadBuilder`에서 10자리 법정동코드를 5자리 시·군·구 코드로 정규화·중복 제거(빈 관심 지역은 전국 `00000` 매핑, 최대 32개·키워드 최대 50자 제한 반영)하고 `include_and_exclude` 모드로 직렬화함.
   - `PushNotificationManager`에 350ms 디바운스(`scheduleRuleSync`), 요청 시퀀스 번호(`activeSyncSequence`), 직전 성공 스냅샷 비교(`SyncedDeviceRecord`)를 도입해 중복 전송과 역전 경합을 차단했으며, 토큰 갱신 시 이전 토큰 자동 해제(`DELETE /v1/devices`)와 설정 화면 상태 UI(`PushRegistrationStatusSectionView`)를 연결함.

4. **검증 결과 및 배운 점**
   - `DeviceRegistrationTests`와 `PushNotificationManagerTests` 2개 테스트 스위트를 추가해 환경 판별·법정동코드/키워드 경계값·권한 거부·토큰 갱신·디바운스 동기화 흐름을 검증함.
   - 클라이언트와 서버가 동일한 도메인 규칙을 공유하더라도 코드 자리수·레이트 리밋·실행 환경 같은 경계 계약은 전용 매퍼와 단위 테스트로 명시적으로 고정해야 운영 오류를 예방할 수 있음을 체득함.

### [사례 #7] 개발자 모드를 꺼도 남아 있던 커스텀 서버 주소 차단 및 주소 정규화·APNs 재등록 연동 (2026-12-06, 관련 이슈/PR: #29 / PR #30)

1. **상황 및 마주친 문제**
   - iOS 기본 서버를 로컬 `http://127.0.0.1:3000`에서 운영 서버 `https://disasteralert.appie.dev`로 바꾸고, 서버 주소 편집·APNs 상태 같은 디버그 기능을 일반 설정에서 숨겨 `개발자 모드` 화면(`DeveloperSettingsView`)으로 옮기는 작업이었음.
   - 기존 `APIConfiguration.currentBaseURL()`은 UserDefaults에 저장된 커스텀 주소를 조건 없이 최우선으로 사용했음. 화면만 숨기면 개발자 모드를 끈 뒤에도 예전에 테스트용으로 저장한 `127.0.0.1:3000`으로 요청이 계속 나가고, 일반 설정에는 서버 주소가 보이지 않아 원인을 찾기도 어려운 상태가 됨.
   - 이슈 #29 예외 케이스로 주소 끝 `/` 유무에 관계없이 엔드포인트 결합과 주소 비교가 일관되어야 한다는 요구도 있었음.

2. **AI의 초기 제안과 틀렸던 지점**
   - 기록상 AI 오답으로 확인된 사례는 아님. PR #30 작성 과정에서 "UI만 숨기는 방식"의 위험을 발견해 설계에 반영함.

3. **원인 분석 및 해결 과정**
   - 원인은 커스텀 주소의 **적용 여부**가 **화면 노출 여부**와 분리되어 있지 않았던 것임.
   - `currentBaseURL(userDefaults:environment:)`가 `isDeveloperModeEnabled(...)`일 때만 커스텀 주소를 읽도록 바꾸고, 우선순위를 `개발자 모드의 커스텀 주소 → DISASTER_ALERT_API_BASE_URL 환경변수 → Info.plist(DisasterAlertAPIBaseURL) → 운영 기본값`으로 정리함. 커스텀 주소 키도 `...customAPIBaseURL.v1`로 새로 둠.
   - `validatedHTTPURL(from:)`로 모든 주소 입력을 같은 규칙(`http`/`https` 스킴, 비어 있지 않은 host, 끝 `/` 제거)으로 검증·정규화하고, 저장할 때도 정규화된 값을 저장해 `https://…/`와 `https://…`를 같은 서버로 취급함.
   - 개발자 모드 토글·주소 저장·기본값 복원 시 `pushNotificationManager.syncNow(rule:force: true)`를 호출함. `SyncedDeviceRecord`가 직전 동기화 서버 주소(`baseURL`)를 기억하므로, 실제 서버가 바뀌면 바뀐 서버에 APNs 기기 등록이 다시 이루어짐.

4. **검증 결과 및 배운 점**
   - `APIConfigurationTests`에 3개 테스트를 추가함: 개발자 모드가 꺼져 있으면 저장된 로컬 주소가 있어도 운영 서버를 반환하고 켜면 정규화된 로컬 주소를 반환하는지, 끝 `/` 정규화와 `ftp://`·잘못된 주소 거부, `SettingsStore` 토글 영속화. 테스트는 `environment: [:]`와 UUID suite UserDefaults를 주입해 실행 환경과 분리함.
   - 디버그 기능은 화면에서 숨기는 것만으로 끝나지 않으며, 그 설정이 실제 요청 경로에 미치는 영향까지 같은 플래그로 함께 차단해야 함을 확인함.

### [사례 #8] ★ 실시간 푸시(FCM)와 공공 API(`DSSP-IF-00247`)의 반영 시차 해소 — 폴백 상세(`#33`) → 서버 임시 알림 캐시(`isProvisional`, `#37`) (2026-12-07 ~ 12-08, 관련 이슈/PR: #33 / PR #34, #37 / PR #38)

1. **상황 및 마주친 문제**
   - 서버는 같은 재난문자를 두 경로로 받음. **(a) 조회·검색용**: 공공 API `DSSP-IF-00247`을 동기화하는 `AlertsService`(캐시 TTL 120초). **(b) 실시간 푸시용**: 안전디딤돌 FCM 스트림을 받아 기기별 필터 후 APNs로 재배포하는 `DidimdolPushReceiverService`(`#25`).
   - `#33`에서 푸시 알림을 탭하면 payload의 `smsTrsmSn`으로 `GET /api/alerts/:id` 상세를 조회하도록 구현함. 그런데 FCM은 발령 즉시 도착하는 반면 공공 API에는 같은 문자가 늦게 반영되어, **푸시를 받은 직후 탭하면 서버 캐시에 해당 문자가 없어 404**가 남.
   - 게다가 FCM의 `smsTrsmSn`과 공공 API의 `SN`이 같은 번호인지 저장소 안에서 확인할 근거가 없었음. 서버 조회만 믿으면 상세 화면이 빈 화면이나 오류 화면이 될 위험이 있었음.
   - 코드 구조상 `#33` 폴백만으로는 푸시 직후 탭하면 상세가 "서버에서 아직 이 재난문자를 찾을 수 없어 푸시로 받은 내용을 표시합니다." 안내로 열리고, 맞춤 피드 상단에도 해당 문자가 바로 보이지 않을 것으로 분석됨(`#33`은 Linux 환경에서 작업해 실제 푸시 탭으로는 확인하지 못함). 원인은 수신기(`DidimdolPushReceiverService`)와 조회 캐시(`AlertsService`)가 서버 안에서 서로 연결되어 있지 않은 구조였음.

   ```mermaid
   sequenceDiagram
       participant FCM as 안전디딤돌 FCM
       participant RX as DidimdolPushReceiverService
       participant AS as AlertsService 캐시
       participant API as 공공 API DSSP-IF-00247
       participant APP as iOS 앱
       FCM->>RX: 재난문자 푸시 (smsTrsmSn, bAddrCd)
       RX->>AS: registerRealtimeAlert - 임시 알림(isProvisional) 등록
       RX-->>AS: requestBackgroundSync (기다리지 않는 강제 동기화)
       RX->>APP: 기기별 필터 적용 후 APNs 재배포
       APP->>AS: 알림 탭 - GET /api/alerts/:id
       AS-->>APP: 200 임시 알림 (임시 캐시 도입 전에는 404 - iOS 폴백 상세)
       API-->>AS: 공공 API 반영 후 동기화 - 같은 SN이면 정식 데이터로 교체
       Note over AS: SN이 달라도 1시간 안에 본문이 같은 정식 알림이 있으면 임시 알림 삭제, 24시간이 지나면 만료
   ```

2. **AI의 초기 제안과 틀렸던 지점**
   - **초기 개선안의 빈틈** *(AI 오답이 아니라 작업 시작 시 사람이 전달한 개선안을 AI가 보완한 사례)*: `#37` 개선안은 "수신 직후 강제 동기화(`syncRecentAlerts({ force: true })`)"와 "`smsTrsmSn` 기반 임시 알림을 캐시에 올렸다가 다음 동기화 때 정식 데이터로 덮어쓰기"였음. 덮어쓰기는 `smsTrsmSn` = `SN`이라는 검증되지 않은 전제에 기대고 있어, 두 값이 다르면 임시 알림이 정식 알림과 함께 피드에 **중복으로 남거나 영원히 남는** 빈틈이 있었음. 코딩 에이전트가 기존 코드를 읽고 이 전제를 짚어 요청에 없던 정리 규칙 두 가지(본문 일치·보존 기간)를 추가함.
   - **AI 구현 오류 (지역 해석)**: 에이전트의 첫 `#resolvePushTargetRegions` 구현은 푸시의 5자리 `bAddrCd`를 그대로 `lookupRegionByCode`에 넘겼음. 이 함수는 5자리 입력이면 정확히 일치하는 시·군·구만 찾고 시·도 단위로 대체하지 않아, 카탈로그에 없는 시·군·구 코드의 지역 정보가 버려짐. 테스트를 실행하기 전 자체 검토에서 10자리(`${code}00000`) 조회로 바꿔 시·도 대체가 동작하도록 교정함.
   - **도메인 함정**: 이 프로젝트에서 `targetRegions: []`는 "전국 발령"을 뜻함. 지역을 하나도 해석하지 못한 푸시를 빈 배열로 등록하면 그 임시 알림이 모든 지역의 조회와 맞춤 피드에 노출됨. 설계 단계에서 이를 짚어 "해석 실패 = 등록하지 않음"으로 정함.

3. **원인 분석 및 해결 과정**
   - **원인**: 두 채널의 데이터 원천·반영 시점·식별자 체계가 다른데, 서버 안에 둘을 잇는 지점이 없었음.
   - **1단계 — iOS 폴백 상세 (`#33`, 최종 방어선)**
     - `PushAlertDetailViewModel`이 화면을 열자마자 `PushAlertFallbackBuilder`로 payload 기반 상세를 먼저 표시함. 등급은 제목의 `[위급재난]`/`[긴급재난]` 표기로, 분류·발송 기관은 서버 파서와 같은 규칙으로, 지역은 `bAddrCd`를 시·군·구 코드와 매칭해 정함.
     - 이어서 `fetchAlertDetail(id:)`가 성공하면 서버 상세로 교체하고, 404는 `RemoteAlertRepository`에서 `nil`로 바꿔 `.pushPayloadFallback(reason:)` 상태와 상단 `AlertDetailSourceNotice` 안내로 표시함. 일련번호가 없거나 `serverLookupId` 검증(1~64자, 영숫자·`-_.`)에 실패하면 조회 자체를 생략함.
     - 앱이 종료된 상태(콜드 스타트)에서 탭해도 동작하도록 `AlertDeepLinkRouter`를 앱 델리게이트가 소유하게 해, SwiftUI 화면이 그려지기 전에 온 탭 이벤트도 `pendingRequest`에 보관했다가 한 번만 소비함.
   - **2단계 — 서버 임시 알림 캐시 (`#37`)**
     - ① 수신기가 **APNs 재배포보다 먼저** `#publishToAlertsCache`를 await해, 사용자가 푸시를 받기 전에 캐시가 준비되게 함. `registerRealtimeAlert`는 `parseRealtimePushAlert`로 `isProvisional: true` 임시 알림을 만들고(발령 시각은 서버 수신 시각), 같은 id가 이미 있으면 등록하지 않음(정식 데이터 우선).
     - ② `requestBackgroundSync()`로 기다리지 않는 강제 동기화를 요청함(기존 10초 쿨다운 유지, API 키가 없으면 생략). 같은 id의 정식 행이 들어오면 동기화 병합 과정에서 임시 알림을 그대로 덮어씀.
     - ③ 식별자가 다를 때를 대비해 `#pruneProvisionalAlerts`가 동기화 성공 시마다 정리함: 발령 시각 ±1시간(`PROVISIONAL_MESSAGE_MATCH_WINDOW_MS`) 안에 공백을 없앤 본문이 같은 정식 알림이 있으면 삭제하고, 24시간(`PROVISIONAL_ALERT_MAX_AGE_MS`)이 지난 임시 알림도 삭제함.
     - ④ 지역은 `00000`이 있으면 `[]`(명시적 전국), 나머지는 10자리로 조회해 시·도 대체를 활용하고, 하나도 해석하지 못하면 `null`을 돌려 임시 알림을 만들지 않음. 이 경우에도 APNs 재배포는 그대로 진행되고 iOS는 1단계 폴백으로 내용을 보여 줌.
     - ⑤ 응답과 디스크 스냅샷이 같은 `serializeAlert`를 쓰므로 임시 알림에만 `isProvisional: true`가 붙고 정식 알림의 응답 형식은 바뀌지 않음. iOS는 모르는 필드를 무시하므로 **앱 수정 없이** 서버 배포만으로 적용됨.
     - ⑥ 캐시 반영이 실패해도 경고 로그만 남기고 APNs 재배포는 막지 않음(푸시 전달이 최우선).

4. **검증 결과 및 배운 점**
   - iOS `PushAlertDeepLinkTests`(16개)가 상태 전이를 고정함: `testReplacesFallbackWithServerDetail`, `testKeepsPayloadFallbackWhenServerHasNoMatchingAlert`, `testKeepsPayloadFallbackWhenNetworkFails`, `testSkipsServerLookupWhenSerialNumberIsMissing`, `testFetchAlertDetailReturnsNilForNotFound`, `testServerLookupIdRejectsUnsafeOrTooLongIdentifiers`, `testPendingRequestIsConsumedOnceWhileLatestRequestIDRemains` 등.
   - 서버 `alerts.routes.test.js`의 `serves a realtime push alert immediately and replaces it once DSSP-IF-00247 catches up`가 시계(`nowProvider`)와 모의 공공 API를 주입해 전체 수명 주기를 검증함: 푸시 수신 직후 상세 200·`isProvisional: true`·지역 목록 노출 → 같은 `SN` 정식 행 반영 시 정식 데이터로 교체 → 일련번호가 다르고 공백만 다른 같은 본문은 중복 제거 → 25시간 경과 후 목록 제외·상세 404.
   - `safety-data-parser.service.test.js`의 `builds a provisional alert from a realtime push and refuses payloads it cannot place`가 시·도 대체, `00000` 전국 처리, 일련번호 누락·해석 불가 지역의 `null` 반환을 고정함. 서버 테스트 35개 중 34개 통과(PostgreSQL 통합 1개는 로컬 `TEST_DATABASE_URL` 부재로 건너뜀), CI 통과.
   - **실데이터 종단 확인 (2026-12-12)**: 운영 서버(`https://disasteralert.appie.dev`)와 실기기 환경에서 실제 안전디딤돌 FCM → APNs 푸시를 수신해 탭했을 때, 폴백 안내(*"서버에서 아직 이 재난문자를 찾을 수 없어 푸시로 받은 내용을 표시합니다."*) 없이 서버 정식 상세로 정상 조회됨을 확인해 `smsTrsmSn` = `SN` 전제를 확정함 (`#33`·`#37` 추가 보정 불필요).
   - **남은 한계**: 임시 알림은 동기화가 성공할 때만 디스크에 저장되므로 공공 API 장애 중 서버가 재시작되면 그 사이 받은 임시 알림은 사라짐.
   - **배운 점**: 실시간 스트림과 배치형 공공 API는 같은 재난문자라도 반영 시점이 다르므로, 클라이언트는 받은 payload만으로도 의미 있는 화면을 그릴 수 있어야 하고 서버는 임시 데이터를 명시적 플래그로 구분해 정식 데이터와 수렴시키는 경로를 두어야 함. "같은 키로 덮어쓰기"만 믿지 말고 내용 대조와 보존 기간이라는 이중 안전장치를 두며, 빈 값에 도메인 의미(전국)가 실린 모델에서는 해석 실패를 `null` 같은 별도 신호로 구분해야 함. 확인하지 못한 전제는 PR 본문에 리뷰 확인 요청으로 남김.

### [사례 #9] PR #32(`#31`)와 rebase 중 AI가 충돌 표시를 남긴 채 스테이징한 오류 및 병합 후 `type_body_length` 위반 교정 (2026-12-07, 관련 이슈/PR: #33 / PR #34)

1. **상황 및 마주친 문제**
   - `#33` PR을 올리기 직전 PR #32(`#31` 관심 지역 별칭·빠른 필터)가 먼저 `main`에 병합되어, 최신 `origin/main`으로 rebase하자 `AlertDetailView`·`AlertFeedView`에서 충돌이 남.
   - 작업 환경이 Linux여서 Xcode 컴파일로 남은 오류를 잡을 수 없었음.

2. **AI의 초기 제안과 틀렸던 지점**
   - 코딩 에이전트가 `AlertDetailView` 충돌만 해결하고, `AlertFeedView.init` 파라미터의 충돌 표시(`<<<<<<< HEAD` … `>>>>>>>`)가 남은 상태로 파일을 스테이징함.
   - 별개로, `#31`(PR #32)이 추가한 DEBUG 피드 경로(`DebugLaunchRouter`)의 `AlertFeedView(...)` 호출에 `#33`의 새 필수 인자 `deepLinkRouter`가 빠져 있었음. git이 충돌 없이 병합한 의미 충돌로, AI 오류는 아니며 에이전트가 충돌 해결 직후 호출부를 검사해 직접 찾아냄.

3. **원인 분석 및 해결 과정**
   - 에이전트가 충돌 표시 grep과 `git add`를 한 명령으로 묶어 실행해, grep이 남은 표시를 찾았는데도 스테이징이 진행됨. 그 출력을 보고 `git rebase --continue` 전에 누락을 발견함. `AlertFeedView.init`은 `deepLinkRouter`(`#33`)와 `initialSelectedRegionCode`(`#31`)를 함께 받도록, `AlertDetailView`는 `#31`의 `matchedRegions`/`matchedKeywords`와 `#33`의 `sourceNotice`를 함께 두도록 병합함.
   - DEBUG 경로에는 `@State private var debugDeepLinkRouter = AlertDeepLinkRouter()`를 두어 빠진 인자를 채움.
   - 충돌 해결 단계에서 `#31`의 생활권·키워드 배지가 푸시 상세에도 나오도록 매칭 계산을 클로저로 `PushAlertDetailView`에 넘겼고, 이 변경까지 합쳐져 `AlertFeedView` 본문이 265줄(기준 250줄)로 SwiftLint `type_body_length`를 넘음. 딥링크 코드를 같은 파일의 `private extension AlertFeedView`로 옮겨 `private` 상태 접근을 유지하면서 위반을 해소함.

4. **검증 결과 및 배운 점**
   - rebase 후 SwiftLint 공식 이미지(`0.59.1`) `--strict` 위반 0건, Linux 임시 패키지 단위 테스트 21개 통과, CI 두 체크 통과를 확인함. 다만 SwiftUI/UIKit 파일의 실제 Xcode 빌드는 PR 시점에 확인하지 못해 PR 본문에 미검증 항목으로 남김.
   - 컴파일러로 검증할 수 없는 환경에서 rebase할 때는 `rebase --continue` 전에 **충돌 표시와 새 필수 인자의 호출부를 기계적으로 검사하되, 검사 결과를 확인한 뒤에 스테이징**하고, 병합된 결과에 SwiftLint 길이 규칙을 다시 돌려야 함을 확인함.

### [사례 #10] 재난문자 본문 자동 링크에서 `NSDataDetector` 로케일 의존·한국어 조사 포함·숫자 오탐 보정 (2026-12-08, 관련 이슈/PR: #35 / PR #36)

1. **상황 및 마주친 문제**
   - 상세 본문의 URL·전화번호를 링크로 바꾸는 `AlertMessageLinkFormatter`를 만들면서, 영문(`en_US`) 로케일 시뮬레이터·기기에서 `NSDataDetector(.phoneNumber)`만 쓰면 국내 민원·지역번호(`02-120`, `044-300-4949`)와 긴급 단축번호(`119`, `112`, `1339`)가 감지되지 않는 문제가 있었음.
   - `https://www.sejong.go.kr에서`처럼 URL 바로 뒤에 붙은 한글 조사가 링크 범위에 포함될 수 있었음.
   - 반대로 단축번호를 단순 정규식으로 잡으면 재난문자에 자주 나오는 `119번길`(도로명), `119명`(인원), `110mm`(강수량), `13:45`(시각), `2026-11-26`(날짜), 문서번호까지 전화번호로 잡힐 수 있었음.

2. **AI의 초기 제안과 틀렸던 지점**
   - 기록상 AI 오답 여부는 확인되지 않음(PR #36 본문에 분석·교정 내용으로 기록). 플랫폼 기본 감지기만 쓸 때의 한계와 오탐 반례는 이슈 #35 예외 케이스와 PR #36 본문에 정리되어 있음.

3. **원인 분석 및 해결 과정**
   - URL 감지 결과는 `trimTrailingKoreanAndPunctuation`으로 끝의 한글·구두점·짝이 맞지 않는 닫는 괄호를 잘라 내고 `http`/`https`/`mailto` 스킴만 허용함. URL 내부의 짝이 맞는 괄호(`map_(1)`)는 유지함.
   - 로케일과 무관한 보조 감지기 `KoreanPhoneLinkDetector`를 추가해 지역·휴대·`+82` 번호와 `1588-xxxx` 같은 대표번호를 감지함.
   - 단축번호(`1339`·`119`·`112`·`110`·`120`·`182`)는 같은 문장 안 앞 18자 이내에 `신고`·`문의`·`콜센터`·`국번없이` 등의 단서가 있거나 뒤 16자 이내에 `신고`·`문의`·`접수` 등의 단서가 있을 때만 링크로 만들고, 바로 뒤에 `명`·`번길`·`번 국도`·`세대`·`mm`·`%` 등이 오면 제외함. 앞뒤 문자 경계 검사와 날짜형 패턴 검사로 시각·날짜·문서번호도 막고, 감지 결과는 범위 겹침 검사로 중복을 제거함.

4. **검증 결과 및 배운 점**
   - `AlertDetailFeaturesTests.swift`의 `AlertMessageLinkFormatterTests`(`testDetectsShelterURLsAndTrimsKoreanParticlesAndClosingParentheses`, `testDetectsKoreanPhoneNumbersAndEmergencyShortCodesInReportingContext`, `testIgnoresDatesTimesMeasurementsAddressesAndDocumentIdentifiers`)로 링크 대상과 오탐 반례를 함께 고정함. 긴급 단축번호 긍정 케이스는 `1339`만 들어 있어 `119`·`112` 감지는 테스트 보강 여지가 있음.
   - 플랫폼 감지기의 결과는 기기 로케일에 따라 달라지므로, 국내 재난문자 도메인에 맞는 보조 규칙과 **오탐 반례 테스트**를 함께 두어야 함을 확인함.

### [사례 #11] 맞춤 피드 `보관함` 세그먼트에서 Large Title이 스크롤 엣지 블러 뒤로 가려지는 레이아웃 교정 (2026-12-08, 관련 이슈/PR: #35 / PR #36)

1. **상황 및 마주친 문제**
   - 맞춤 피드에 `최근 알림`/`보관함` 세그먼트를 추가한 뒤 iOS 시뮬레이터 캡처로 검증하던 중, `보관함` 세그먼트에서 첫 프레임부터 `List`와 `.safeAreaInset(edge: .top)` 상단 바가 함께 마운트되면서 내비게이션 바의 Large Title(`안전 알림 기록`)이 스크롤 엣지 블러 뒤로 가려지는 현상을 발견함.

2. **AI의 초기 제안과 틀렸던 지점**
   - 기록상 AI 오답 여부는 확인되지 않음(PR #36 본문에 교정 내용으로만 기록). 상단 바를 붙인 `.safeAreaInset(edge: .top)` 구조는 `#31`에서 도입됐고, `#35`에서 추가한 `보관함` 세그먼트와 결합되며 드러난 결함을 정적 테스트가 아닌 캡처 검토로 발견함.

3. **원인 분석 및 해결 과정**
   - 상단 바를 `.safeAreaInset(edge: .top)`으로 붙이지 않고, `AlertFeedView` 본문을 `VStack(spacing: 0)` 안에 고정 헤더 `FeedTopHeaderBar`(세그먼트 + 생활권 칩 바)와 섹션 본문을 차례로 배치하는 구조로 바꿈.
   - 통합 헤더 안에서 배경이 겹치지 않도록 `FeedRegionFilterBar`에 `showsContainerBackground` 플래그를 추가함.

4. **검증 결과 및 배운 점**
   - `DebugLaunchRoute`에 `bookmarks`·`bookmarksEmpty` 경로를 추가함. PR #36 본문에 따르면 `feed`·`bookmarks`·`bookmarksEmpty` 화면을 iPhone 18 Pro 시뮬레이터에서 캡처해 Large Title 유지, `오프라인 보관함 (저장 2건)` 요약 카드, 빈 상태 화면을 확인함(캡처 이미지는 PR에 첨부되지 않음).
   - 세그먼트 전환으로 리스트 구조가 바뀌는 화면은 상태별 디버그 진입 경로를 만들어 실제 렌더링으로 확인해야 함을 확인함.
