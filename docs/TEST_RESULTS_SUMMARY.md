# 테스트 방법 및 결과 요약 (TEST_RESULTS_SUMMARY)

발표 체크리스트 **"테스트 방법과 결과"** 항목의 근거 문서입니다. 핵심 정책과 기능별로 **어떤 테스트 파일에서, 어떤 방법으로, 어떤 결과를 확인했는지**를 한 표로 정리합니다.

- **기준 커밋**: `a96e247` (`main`, PR #52 머지 시점)
- **검증 일자**: `2026-12-14`

---

## 1. 검증 수단과 전체 결과

| 검증 수단 | 범위 | 실행 방법 | 결과 |
| :--- | :--- | :--- | :--- |
| **iOS XCTest** | `ios/DisasterAlertTests/` 10개 파일, 테스트 72개 | `ios-simulator-skill` `build_and_test.py --test --no-parallel` (`iPhone 18 Pro`) | ✅ **72/72 통과** (11.5s, `xcresult-20261214-130224`) |
| **서버 `node:test`** | `server/tests/` 9개 파일(9 suites), 테스트 35개 | `pnpm test` (GitHub Actions CI, PostgreSQL 17 서비스 컨테이너) | ✅ **35/35 통과, 건너뜀 0** ([CI run #49213786874](https://github.com/Baw-Appie/DisasterAlert/actions/runs/49213786874)) |
| **PostgreSQL 통합 테스트** | `device.repository.test.js`에서 실제 DB에 Prisma 7 쿼리 실행 | CI에서 `TEST_DATABASE_URL` 설정 후 `prisma migrate deploy` → `pnpm test` | ✅ 실행·통과 (위 35개에 포함, 로컬처럼 DB가 없으면 자동 건너뜀) |
| **정적 검사** | iOS `SwiftLint --strict`, 서버 ESLint + Prettier | GitHub Actions CI (`ios-swiftlint`, `server` job) | ✅ SwiftLint **76개 파일 위반 0건**, 서버 lint 통과 |
| **시뮬레이터 통합 검증** | 필터 설정, 검색, 4대 예외 상태, 접근성 | `ios-simulator-skill` v1.8.0 스크립트 (`navigator.py`, `privacy_manager.py`, `location.py`, `app_launcher.py` 등) | ✅ 5개 시나리오 확인 ([AI 활용 가이드 2.1](./AI_AND_TROUBLESHOOTING_GUIDE.md#21-ios-simulator-skill-4주차-통합-검증-실행-기록-2026-12-14)) |
| **접근성(WCAG) 감사** | 피드 정상 상태 및 오프라인 상태 | `accessibility_audit.py` | ✅ Critical 0, Warning 0 (두 상태 모두) |

---

## 2. 핵심 정책·기능별 요약표

| 정책 / 기능 | 테스트 파일 (대표 테스트) | 테스트 방법 | 결과 |
| :--- | :--- | :--- | :--- |
| **① 포함 키워드 우선** (`IncludeKeyword` > `ExcludeKeyword`) | **iOS** `AlertFilterServiceTests.swift` (`testIncludeKeywordOverridesExcludeKeywordWhenBothMatch`, `testKeywordFilterModesBehaveAsExpected`)<br>**서버** `push-notification.service.test.js` (`enforces IncludeKeyword > ExcludeKeyword priority…`), `device-validation.service.test.js` (`validates include_and_exclude mode…`) | **단위**: `화재`(포함)와 `교통통제`(제외)가 동시에 들어간 문자는 표시하고, 제외 키워드만 있는 문자는 숨기는지 확인. 4가지 키워드 모드(제외·포함 전용·함께 사용·끔)도 각각 검증<br>**서버**: 같은 규칙을 푸시 필터(`include_and_exclude`)에서 재검증<br>**시뮬레이터**: 포함 `고성군` + 제외 `기상청`을 등록하고 피드 확인 | ✅ iOS·서버 모두 통과. 시뮬레이터에서 두 키워드가 모두 들어간 대설 문자 2건이 **제외되지 않고 유지**됨. 인앱 필터와 푸시 필터가 같은 정책으로 동작 |
| **② 위급재난 예외 사용자 선택** (`isEmergencyOverrideEnabled`) | **iOS** `AlertFilterServiceTests.swift` (`testEmergencyOverrideRespectsUserToggleChoice`), `SubscribedRegionAliasTests.swift` (`…ExcludesUnrelatedEmergencyOverride`), `DeviceRegistrationTests.swift` (`testKeywordFilterAndCriticalModeMappingMatchesServerContract`)<br>**서버** `push-notification.service.test.js`, `devices.routes.test.js`, `device.repository.test.js` | **단위**: 관심 지역 밖 지진 문자가 제외 키워드에 걸려도 **On이면 표시, Off면 지역 필터를 따르는지** 확인<br>**서버**: 기기 등록 API로 옵션을 저장·수정하고, 푸시 필터와 DB 조회에 반영되는지 확인<br>**시뮬레이터**: 설정 스위치를 On→Off로 토글하고 `container.py --userdefaults`로 저장값 확인 | ✅ 통과. 하드코딩 없이 사용자 설정이 인앱 필터, 서버 등록, 푸시 필터 3곳에 같은 값으로 적용됨. 토글 값이 UserDefaults(`filterRule.v1`)에 영속화되는 것도 확인 |
| **③ 지나간 재난문자 다조건 검색** (날짜·지역·재난 종류·자유 검색어) | **서버** `alerts.routes.test.js` (`serves GET /api/alerts, …/search, and …/:id with multi-condition filtering`, `fetches the trailing pages…`)<br>**iOS** `AlertAPIDecodingTests.swift` (`testRemoteAlertRepositorySendsPagingParametersForSearch`), `AlertPaginationTests.swift` (15개, `testSearchLoadMoreUsesQuerySnapshotFromLastSearch` 등) | **통합**(`buildApp` + `app.inject`): `2026-08` 기간 + `부산광역시 해운대구` + `typhoon` + `폭우`를 조합한 검색이 1건만 반환하는지 확인. 잘못된 날짜 범위와 카테고리는 400인지 확인<br>**iOS**: 검색 조건과 `limit`·`offset` 전달, 추가 페이지 로드 시 마지막 검색 조건 유지, 이전 요청 응답 폐기 같은 경합 상황 검증<br>**시뮬레이터**: `대설` 검색, 미일치 키워드 검색 | ✅ 통과. 4개 조건 조합 정확도와 입력 검증(400) 확인. 시뮬레이터에서 `대설` 2건 노출, 미일치 검색은 빈 결과 상태로 전환 |
| **④ 로컬 캐시 기반 오프라인 보기** | **iOS** `AlertFeedCacheTests.swift` (6개), `AlertDetailFeaturesTests.swift` (`testFileBookmarkRepositoryPersists…`, `testBookmarkStoreTogglesPersistsOffline…`) | **단위**: 파일 캐시 저장·재로딩, 손상된 JSON 복구, 서버 `syncedAt` 보존, 오프라인 콜드 스타트 시 캐시를 복원하고 필터 정책을 적용하는지, 새로고침 실패 후 복구 시 배너가 사라지는지 확인<br>**시뮬레이터**: `app_launcher.py --env DISASTER_ALERT_API_BASE_URL=http://127.0.0.1:1`로 서버에 닿지 않는 환경을 주입 | ✅ 통과. 오프라인에서도 캐시된 목록이 유지되고 `다시 시도` 배너가 노출됨. 캐시가 없을 때는 오류 상태로 전환됨. 오프라인 상태 접근성 감사 Critical/Warning 0 |
| **⑤ 실시간 푸시** (안전디딤돌 FCM → 기기별 APNs → 탭 시 상세 딥링크) | **서버** `didimdol-push-receiver.service.test.js` (4개), `push-notification.service.test.js` (2개), `apns.client.test.js` (2개), `alerts.routes.test.js` (`serves a realtime push alert immediately and replaces it…`), `device.repository.test.js` (FCM 자격 증명·`persistentId` 중복 제거)<br>**iOS** `PushNotificationManagerTests.swift` (3개), `DeviceRegistrationTests.swift` (6개), `PushAlertDeepLinkTests.swift` (16개) | **서버**: FCM 수신 → `persistentId` 중복 제거 → 지역·키워드 규칙별 분배 → ES256 JWT 서명 → HTTP/2 APNs 전송(sandbox/production 분리, 4KB 제한, 일시 오류 재시도, 410 토큰 정리) 흐름을 목 객체로 검증. 시계를 주입한 통합 테스트로 임시 알림의 수명 주기(즉시 200 → 정식 데이터로 교체 → 중복 제거 → 만료) 확인<br>**iOS**: 토큰 등록·교체, 권한 거부 시 등록 해제, 설정 변경 시 동기화, payload 파싱, 서버 상세를 조회하고 실패하면 payload로 대체하는 상태 전이 확인 | ✅ 관련 테스트 서버 10개, iOS 25개 모두 통과. 공공 API에 아직 반영되지 않은 문자도 푸시 탭 시 상세 화면이 열림. 콜드 스타트 탭 크래시(`#43`) 수정 후 푸시 수신 → 탭 → 상세 흐름은 [GIF](./assets/screenshots/22-push-coldstart-deeplink.gif)·[동영상](./assets/screenshots/22-push-coldstart-deeplink.mp4)으로 기록 (자동화 테스트 아님) |
| **⑥ 4대 예외 상태** (Loading · Empty · Permission Denied · Error) | **iOS** `AlertPaginationTests.swift` (`testFeedKeepsListVisibleWhenLoadedPageHasNoMatchesButMorePagesRemain`, `testCancelledFirstPageIsNotReportedAsError`, `testLoadMoreFailureKeepsLoadedAlertsAndAllowsRetry`), `AlertFeedCacheTests.swift` (`testColdLaunchOfflineWithoutSavedCacheShowsErrorState`), `PushNotificationManagerTests.swift` (`testPermissionDeniedUnregistersExistingDeviceToken`), `AlertAPIDecodingTests.swift` (`testRemoteAlertRepositoryMaps503And502ToFriendlyErrors`)<br>**서버** `alerts.routes.test.js` (503/502), `devices.routes.test.js` (`/health` 503) | 상태별로 아래 표 참고 | ✅ 4개 상태 모두 단위 테스트 또는 시뮬레이터로 검증됨 (상태별 수단은 아래 표) |

### ⑥ 4대 예외 상태 상세

| 상태 | 단위 테스트 | `ios-simulator-skill` 시뮬레이터 검증 | 결과 |
| :--- | :--- | :--- | :--- |
| **로딩 (Loading)** | 첫 페이지 전 `viewState == .loading`. 취소된 요청은 오류로 보고하지 않음 | 별도 캡처 없음 (응답이 빨라 로딩 상태가 거의 보이지 않음) | ✅ 단위 테스트로 상태 전이 확인 |
| **빈 결과 (Empty)** | 모든 페이지를 불러온 뒤에도 일치하는 문자가 없을 때만 `.empty(.noMatchingAlerts)`로 전환. 남은 페이지가 있으면 목록 유지 | 미일치 키워드 `존재하지않는재난키워드99999` 검색 → 결과 0건 빈 상태 | ✅ 통과 |
| **위치 권한 거부 (Permission Denied)** | 알림 권한 거부 시 `syncState == .permissionDenied`로 바뀌고 기존 토큰 등록 해제 | `privacy_manager.py --revoke location` → `주변 알림`에 `위치 갱신`·`기기 설정 열기`·`관심 지역 설정하기` 복구 UI 노출. `--grant` + `location.py`(서울시청 좌표) 후 서울 지역 문자 즉시 복구 | ✅ 통과 (위치 권한은 시뮬레이터, 알림 권한은 단위 테스트로 검증) |
| **네트워크 오류 (Error)** | 캐시 없는 오프라인 콜드 스타트는 `.error`. 503/502를 사용자 친화 메시지로 변환. 추가 페이지 로드 실패 시 기존 목록 유지 후 재시도 | 응답 불가 API 주입 → `통합 검색`에 `다시 시도` 복구 UI, `맞춤 알림`은 캐시 목록 + 오프라인 배너 | ✅ 통과 |

---

## 3. 보조 영역 테스트

핵심 6개 항목 외에 함께 검증한 영역입니다. 모두 위 전체 결과(iOS 72/72, 서버 35/35)에 포함됩니다.

| 영역 | 테스트 파일 | 검증 내용 |
| :--- | :--- | :--- |
| 관심 지역 매칭·별칭 | `AlertFilterServiceTests.swift`, `SubscribedRegionAliasTests.swift` (6개), `AlertAPIDecodingTests.swift`, 서버 `safety-data-parser.service.test.js` (4개) | 시·도 → 시·군·구 → 읍·면·동 계층 매칭, 세종·일반구 상위 시 매핑, 별칭 정규화·중복 구분, 빠른 필터 칩 전환 |
| 상세 화면 부가 기능 | `AlertDetailFeaturesTests.swift` (7개) | 가족 공유 문구, 전화번호·URL 자동 링크(`119번길`·`110mm`·날짜 오탐 방지), 보관함 영속화·손상 복구 |
| 서버 입력 검증·운영 설정 | `device-validation.service.test.js` (7개), `devices.routes.test.js` (5개), `env.config.test.js` (3개) | 지역 코드·키워드·사운드명 검증, 8KB 본문 제한(413), IP별 요청 제한, 환경 변수 검증 |
| 앱 서버 주소 설정 | `APIConfigurationTests.swift` (3개) | 운영 주소 기본값, 개발자 모드를 끄면 커스텀 주소 무시, 주소 정규화 |

---

## 4. 재현 방법

```bash
# 서버 (lint + 테스트, DB 통합 테스트는 TEST_DATABASE_URL 설정 시 실행)
cd server
pnpm run lint
docker compose up -d postgres && pnpm run prisma:migrate:deploy
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public pnpm test

# iOS 린트
cd ios && swiftlint lint --strict

# iOS 단위 테스트 (ios-simulator-skill)
python3 .agents/skills/ios-simulator-skill/scripts/build_and_test.py \
  --project ios/DisasterAlert.xcodeproj --scheme DisasterAlert \
  --simulator "iPhone 18 Pro" --test --no-parallel
```

시뮬레이터 시나리오별 실행 명령은 [AI 활용 및 트러블슈팅 가이드 2.1](./AI_AND_TROUBLESHOOTING_GUIDE.md#21-ios-simulator-skill-4주차-통합-검증-실행-기록-2026-12-14)에 있습니다.
