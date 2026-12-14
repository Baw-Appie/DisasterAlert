# 전체 시스템 구조도 (SYSTEM_ARCHITECTURE)

본 문서는 **DisasterAlert**의 전체 데이터 흐름을 정리합니다. 대상은 `iOS(SwiftUI) ↔ Node.js(Fastify/PostgreSQL) ↔ 재난안전데이터 공유 플랫폼(DSSP-IF-00247) & 안전디딤돌 FCM → APNs`입니다. 서버는 재난문자를 두 경로로 받고 **임시 알림 캐시**로 두 경로를 잇습니다. *(2026-12-14, `main` `a96e247` 기준 코드에서 확인)*

- **경로 A. 공공 API 동기화**: 조회·검색용. 주기적으로 `DSSP-IF-00247`을 가져와 메모리 캐시와 디스크 스냅샷에 저장합니다.
- **경로 B. FCM → APNs 재배포**: 실시간 푸시용. 안전디딤돌 FCM 스트림을 받아 기기별 지역·키워드 조건에 맞춰 APNs로 다시 보냅니다.
- **두 경로의 연결**: 경로 B가 받은 문자를 경로 A의 캐시에 임시 알림(`isProvisional`)으로 먼저 올리고, 공공 API가 따라잡으면 정식 데이터로 바꿉니다.

> 다이어그램은 GitHub에서 바로 렌더링되는 Mermaid로 작성했습니다. 핵심 난관(반영 시차 해소)의 배경과 해결 과정은 [AI 활용 및 트러블슈팅 가이드 사례 #8](./AI_AND_TROUBLESHOOTING_GUIDE.md)에 있습니다.

---

## 1. 전체 구조도

```mermaid
flowchart LR
    subgraph SRC["데이터 원천"]
        direction TB
        DSSP["재난안전데이터 공유 플랫폼<br/>DSSP-IF-00247 REST"]
        SAFE["안전디딤돌<br/>FCM 실시간 스트림"]
    end

    subgraph SRV["Node.js 서버 · Fastify"]
        direction TB
        AS["AlertsService<br/>재난문자 캐시 · 임시 알림"]
        RX["DidimdolPushReceiverService<br/>FCM 수신 · 중복 제거"]
        PNS["PushNotificationService<br/>지역 · 포함 우선 키워드 · 위급재난 예외"]
        API["REST API<br/>/api/alerts · /v1/devices"]
        DISK[("디스크 스냅샷<br/>alerts-cache.json")]
        PG[("PostgreSQL<br/>기기 설정 · FCM 수신기 상태")]
    end

    APNS["Apple APNs<br/>HTTP/2"]

    subgraph IOS["iOS 앱 · SwiftUI"]
        direction TB
        DL["푸시 탭 → 상세<br/>AlertDeepLinkRouter"]
        UI["피드 · 주변 · 검색 · 상세<br/>AlertFilterService 인앱 필터"]
        PNM["설정 동기화<br/>PushNotificationManager"]
        LOCAL[("기기 로컬 저장<br/>피드 캐시 · 설정 · 보관함")]
    end

    DSSP == "A. 3분 주기 동기화" ==> AS
    AS --- DISK
    SAFE == "B. 실시간 푸시" ==> RX
    RX -. "임시 알림 등록<br/>+ 강제 동기화" .-> AS
    RX ==> PNS
    PNS --- PG
    RX --- PG
    PNS == "기기별 재배포" ==> APNS
    APNS ==> DL
    API --- AS
    API --- PG
    UI -- "조회 · 검색 · 상세" --> API
    DL -- "GET /api/alerts/:id" --> API
    PNM -- "PUT /v1/devices" --> API
    UI --- LOCAL
```

| 구성 요소 | 역할 | 코드 위치 |
| :--- | :--- | :--- |
| `SafetyDataClient` | `DSSP-IF-00247` 월 단위(`crtDt`) 조회, 오름차순 페이지를 끝에서부터 읽어 최신 행 확보 | `server/src/clients/safety-data.client.js` |
| `SafetyDataParserService` | 공공 API 행과 실시간 푸시를 같은 `DisasterAlert` 형태로 정제(분류·등급·지역·발송 기관) | `server/src/services/safety-data-parser.service.js` |
| `AlertsService` | 최근 2개월 메모리 캐시, 과거 월 캐시, 디스크 스냅샷, 임시 알림 등록·정리 | `server/src/services/alerts.service.js` |
| `SafekoreaFcmClient` | 안전디딤돌에 FCM 토큰 1개를 등록하고 MCS 소켓으로 푸시 수신 | `server/src/clients/safekorea-fcm.client.js` |
| `DidimdolPushReceiverService` | 연결·재연결 관리, `persistentId` 중복 제거, 캐시 반영 후 APNs 재배포 | `server/src/services/didimdol-push-receiver.service.js` |
| `PushNotificationService` | 지역 매칭 → 위급재난 예외 → 포함 우선 키워드 판정 후 동시 32건으로 발송 | `server/src/services/push-notification.service.js` |
| `ApnsClient` | HTTP/2 세션 재사용, `.p8` JWT 서명, 재시도(1초·3초), 무효 토큰 판별 | `server/src/clients/apns.client.js` |
| iOS `RemoteAlertRepository` | `/api/alerts`, `/api/alerts/search`, `/api/alerts/:id` 호출 | `ios/DisasterAlert/Data/Repositories/RemoteAlertRepository.swift` |
| iOS `PushNotificationManager` | 알림 권한, APNs 토큰, `PUT`/`DELETE /v1/devices` 설정 동기화 | `ios/DisasterAlert/Core/Notifications/PushNotificationManager.swift` |
| iOS `AlertFilterService` | 피드·주변·검색 결과에 관심 지역·키워드·위급재난 예외 적용 | `ios/DisasterAlert/Domain/Services/AlertFilterService.swift` |

---

## 2. 경로 A — 공공 API 동기화 (조회·검색)

```mermaid
sequenceDiagram
    autonumber
    participant DSSP as DSSP-IF-00247
    participant AS as AlertsService
    participant DISK as 디스크 스냅샷
    participant API as Fastify /api/alerts
    participant APP as iOS 앱

    Note over AS,DISK: 서버 시작 시 스냅샷을 한 번 읽어 캐시 복원
    loop 3분마다 (SAFETYDATA_SYNC_INTERVAL_MS)
        AS->>DSSP: 이번 달 + 지난달 조회 (crtDt=YYYYMM)
        DSSP-->>AS: 원본 행
        AS->>AS: 정제 → id(SN) 기준 병합 → 임시 알림 정리
        AS->>DISK: 최신 1,500건 저장
    end
    APP->>API: GET /api/alerts?limit&offset (refresh=true면 강제 동기화)
    API->>AS: listRecentAlerts — 캐시 120초 지나면 재동기화
    AS-->>APP: alerts · totalCount · syncedAt
    APP->>APP: 받은 페이지를 피드 캐시에 저장 → AlertFilterService로 인앱 필터 후 표시
    APP->>API: GET /api/alerts/search?startDate&endDate&region&category&keyword
    API->>AS: 캐시에 없는 과거 월만 조회 (검색당 최대 6개월, 최대 24개월 보관)
    AS-->>APP: 검색 결과 (offset 페이지네이션)
```

- **캐시 정책**: 일반 조회는 캐시가 120초 이내면 그대로 응답하고, 강제 새로고침도 직전 동기화 후 10초 안에는 다시 요청하지 않습니다. 동시에 들어온 동기화 요청은 하나의 요청(`#inFlightSyncPromise`)으로 합칩니다.
- **장애 시**: 공공 API가 실패해도 캐시가 있으면 이전 데이터를 그대로 응답하고, 캐시가 비어 있을 때만 오류(API 키 미설정 503, 공공 API 실패 502)를 냅니다. iOS는 네트워크 오류 시 기기 피드 캐시로 오프라인 배너와 함께 표시합니다.

---

## 3. 경로 B — 안전디딤돌 FCM → APNs 재배포 (실시간 푸시)

```mermaid
sequenceDiagram
    autonumber
    participant SAFE as 안전디딤돌 FCM
    participant RX as DidimdolPushReceiverService
    participant PG as PostgreSQL
    participant AS as AlertsService
    participant PNS as PushNotificationService
    participant APNS as Apple APNs
    participant APP as iOS 앱

    Note over RX,PG: 시작 시 저장된 FCM 자격 증명과 최근 persistentId를 불러와 연결 (없으면 새로 등록)
    SAFE->>RX: 푸시 (title · body · smsTrsmSn · bAddrCd · dsstrSeNm)
    RX->>PG: persistentId 기록 — 이미 있으면 중복으로 종료
    RX->>RX: 제목·본문과 bAddrCd 검증 — 없으면 건너뜀
    RX->>AS: registerRealtimeAlert → 임시 알림(isProvisional) 등록
    RX-->>AS: requestBackgroundSync (기다리지 않는 강제 동기화)
    RX->>PNS: broadcastAlert (만료 1시간)
    PNS->>PG: 대상 지역 · 상위 시도 · 전국(00000) 구독 기기 조회
    PNS->>PNS: 위급재난 예외 → 포함 우선 키워드 판정
    PNS->>APNS: 기기별 payload (긴급·위급 + Critical 설정이면 critical)
    APNS-->>PNS: 410 · BadDeviceToken · Unregistered면 기기 삭제
    APNS->>APP: 알림 배너 (data.smsTrsmSn 포함)
    APP->>AS: 탭 → GET /api/alerts/:smsTrsmSn
    AS-->>APP: 임시 알림 또는 정식 데이터
```

### 3.1 기기별 전달 판정

서버 `PushNotificationService`와 iOS `AlertFilterService`는 같은 도메인 정책을 따릅니다([AGENTS.md §2](../AGENTS.md)).

```mermaid
flowchart TD
    START["FCM 재난문자 수신"] --> EMG{"제목에 위급재난?"}
    EMG -- 예 --> OVR{"기기의 위급재난<br/>예외 옵션 On?"}
    OVR -- 예 --> SEND["전달<br/>지역 · 키워드 필터 무시"]
    OVR -- 아니오 --> REGION
    EMG -- 아니오 --> REGION{"관심 지역과 겹침?<br/>동일 · 상위 시도 · 일반구 상위 시 · 전국"}
    REGION -- 아니오 --> DROP["전달하지 않음"]
    REGION -- 예 --> INC{"포함 키워드 일치?"}
    INC -- 예 --> SEND2["전달<br/>포함 키워드 우선"]
    INC -- 아니오 --> EXC{"제외 키워드 일치?"}
    EXC -- 예 --> DROP
    EXC -- 아니오 --> SEND3["전달"]
    SEND --> MODE
    SEND2 --> MODE
    SEND3 --> MODE
    MODE{"기기 알림 방식 Critical이고<br/>제목에 긴급 · 위급재난?"}
    MODE -- 예 --> CRIT["Critical Alert<br/>interruption-level: critical"]
    MODE -- 아니오 --> NORM["일반 알림"]
```

- 키워드는 기기의 `keywordFilterMode`(`none` · `block` · `allow` · `include_and_exclude`)에 따라 적용합니다. 위 그림은 포함·제외를 함께 쓰는 `include_and_exclude` 기준입니다.
- 위급재난 예외 옵션이 켜진 기기는 관심 지역 밖이어도 후보에 포함됩니다(`findEmergencyOverrideDevices`).

### 3.2 iOS 기기 등록과 푸시 탭

```mermaid
sequenceDiagram
    autonumber
    participant SET as 설정 화면 · SettingsStore
    participant PNM as PushNotificationManager
    participant OS as iOS · APNs 등록
    participant API as Fastify 서버 API
    participant DL as AlertDeepLinkRouter
    participant DV as PushAlertDetailView

    SET->>PNM: 앱 실행 · 포그라운드 · 규칙 변경 (디바운스)
    PNM->>OS: 알림 권한 요청 → registerForRemoteNotifications
    OS-->>PNM: 디바이스 토큰
    PNM->>API: PUT /v1/devices (토큰 · 환경 · 지역 코드 · 키워드 · 위급재난 예외 · 알림 방식)
    Note over PNM,API: 알림을 끄거나 권한이 거부되면 DELETE /v1/devices
    OS->>DL: 푸시 탭 (콜드 스타트면 화면보다 먼저 도착 → pendingRequest 보관)
    DL->>DV: 상세 화면 열기
    DV->>DV: payload로 폴백 상세 먼저 표시 (PushAlertFallbackBuilder)
    DV->>API: GET /api/alerts/:smsTrsmSn
    API-->>DV: 200이면 서버 상세로 교체, 404 · 오류면 폴백 안내 유지
```

---

## 4. 임시 알림 캐시 — 두 경로의 연결

FCM은 발령 즉시 도착하지만 공공 API에는 같은 문자가 늦게 반영됩니다. 그래서 서버는 FCM으로 받은 문자를 **APNs 재배포보다 먼저** `AlertsService` 캐시에 임시 알림으로 올립니다. 사용자가 푸시를 탭할 때는 상세 조회가 이미 가능한 상태입니다.

```mermaid
stateDiagram-v2
    direction LR
    [*] --> 임시알림: FCM 수신
    [*] --> 등록안함: 일련번호 없음<br/>지역 해석 실패<br/>같은 id 존재
    임시알림 --> 정식알림: 같은 SN 행 동기화
    임시알림 --> 삭제: 본문이 같은<br/>정식 알림 존재
    임시알림 --> 삭제: 24시간 경과
    정식알림 --> [*]
    삭제 --> [*]
    등록안함 --> [*]
    note right of 임시알림
        id = smsTrsmSn
        isProvisional = true
    end note
    note right of 등록안함
        APNs 재배포는 그대로 진행
        iOS는 폴백 상세로 표시
    end note
```

| 단계 | 동작 | 근거 코드 |
| :--- | :--- | :--- |
| 등록 | `parseRealtimePushAlert`가 `bAddrCd`를 10자리로 조회해 시·도 대체까지 적용하고, `00000`은 전국(`[]`)으로 처리. 해석 실패 시 `null`로 등록하지 않음 | `safety-data-parser.service.js` |
| 수렴 | `requestBackgroundSync()`가 강제 동기화를 요청하고, 같은 `SN`의 정식 행이 들어오면 병합 시 덮어씀 (`smsTrsmSn` = `SN`은 2026-12-12 실데이터로 확정) | `alerts.service.js` `#performRecentSync` |
| 정리 | 식별자가 달라도 중복이 남지 않도록 본문 대조(±1시간)와 보존 기간(24시간)으로 삭제 | `alerts.service.js` `#pruneProvisionalAlerts` |
| 응답 | 임시 알림에만 `isProvisional: true`를 붙이며, iOS는 모르는 필드를 무시하므로 앱 수정 없이 적용 | `safety-data-parser.service.js` `serializeAlert` |
| 실패 격리 | 캐시 반영이 실패해도 경고 로그만 남기고 APNs 재배포는 계속 진행 | `didimdol-push-receiver.service.js` `#publishToAlertsCache` |

---

## 5. 데이터 저장 위치

| 위치 | 저장 데이터 | 수명 |
| :--- | :--- | :--- |
| PostgreSQL `devices` · `device_regions` · `device_keywords` | APNs 토큰·환경, 알림 방식, 관심 지역 코드, 포함·제외 키워드, 위급재난 예외 | 기기가 해제하거나 APNs가 무효 토큰을 알리면 삭제 |
| PostgreSQL `fcm_receiver_credentials` | 안전디딤돌에 등록한 단일 FCM 수신기 자격 증명 | 영구 (재시작 시 재사용) |
| PostgreSQL `fcm_processed_messages` | 처리한 FCM `persistentId` (중복 수신 방지) | 최근 항목만 유지 (100건 처리마다 정리) |
| 서버 메모리 `AlertsService` | 최근 2개월 재난문자, 과거 월 조각(최대 24개월), 임시 알림 | 프로세스 수명 |
| 서버 디스크 `data/alerts-cache.json` | 최신 1,500건 스냅샷 (Docker 볼륨으로 재시작 후 유지) | 동기화 성공 시마다 갱신 |
| iOS 캐시 디렉터리 `FeedCache/recent-feed-v1.json` | 마지막으로 성공한 맞춤 피드와 `syncedAt` (최대 500건) | 다음 성공 시 갱신 |
| iOS `UserDefaults` · 파일 | 관심 지역·별칭, 키워드, 위급재난 예외, 서버 주소, APNs 토큰, 보관함 | 사용자가 변경할 때까지 |

---

## 6. 장애 대응과 현재 한계

| 상황 | 동작 |
| :--- | :--- |
| 공공 API 장애 | 이전 캐시로 응답, 디스크 스냅샷으로 재시작 후에도 이력 유지 |
| 서버 연결 불가 (iOS) | 기기 피드 캐시와 오프라인 배너 표시, 오프라인 중 추가 페이지 요청 차단 |
| FCM 소켓 끊김 | 2초 · 5초 · 15초 · 30초 간격으로 재연결, `/health`가 `starting`(503) 보고 |
| FCM 중복 수신 | `persistentId`를 PostgreSQL에 기록해 한 번만 재배포 |
| APNs 일시 오류 | 1초 · 3초 후 재시도, 무효 토큰은 기기 삭제 |
| 상세 조회 404 · 오류 | iOS가 푸시 payload 기반 폴백 상세와 안내 문구 표시 |

**현재 한계** (발표 자료 "한계와 회고"에 연결)
- **단일 인스턴스 FCM 수신기**: 안전디딤돌 토큰 1개를 서버 1대가 수신합니다. 서버를 여러 대로 늘리면 수신기 선출이나 분산 잠금이 필요합니다.
- **디스크 캐시 기반 단기 이력**: 재난문자 원본을 DB에 쌓지 않아, 공공 API 조회 범위를 넘는 장기 아카이빙은 향후 과제입니다.
- **임시 알림 유실 가능성**: 임시 알림은 동기화가 성공할 때만 디스크에 저장되므로, 공공 API 장애 중 서버가 재시작되면 그 사이 받은 임시 알림은 사라집니다.
