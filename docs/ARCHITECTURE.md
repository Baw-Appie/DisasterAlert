# 시스템 구조도 (ARCHITECTURE)

**DisasterAlert** 전체 시스템 구조와 데이터 흐름을 정리합니다. iOS 앱, Node.js 서버, 외부 데이터 소스 두 곳(재난안전데이터 공유 플랫폼, 안전디딤돌 FCM), Apple APNs 사이에서 재난문자가 어떤 경로로 이동하는지 보여 줍니다. 최종 발표 체크리스트 ③번(기술 구조와 핵심 난관)의 구조도 근거 자료입니다.

> 이 문서의 구조도는 Mermaid로 작성해 GitHub에서 바로 렌더링됩니다. 발표 슬라이드용 이미지는 코드 블록을 [Mermaid Live Editor](https://mermaid.live)에 붙여 넣어 SVG/PNG로 내보냅니다.

---

## 1. 전체 구성도

서버는 같은 재난문자를 **두 경로**로 받습니다. 공공 API를 주기적으로 동기화하는 **조회 경로(①)**와 안전디딤돌 FCM을 실시간으로 받아 APNs로 재배포하는 **푸시 경로(②)**입니다. 두 경로는 서버 안의 **임시 알림 캐시(③)**로 연결되고, iOS 앱은 **기기 등록·설정 동기화(④)**로 서버에 자기 필터 조건을 알려 줍니다.

```mermaid
flowchart TB
    subgraph EXT["외부 데이터 소스"]
        DSSP["재난안전데이터 공유 플랫폼<br/>DSSP-IF-00247 (REST)"]
        FCM["안전디딤돌<br/>실시간 FCM 스트림"]
    end

    subgraph SRV["Node.js 서버 (Fastify)"]
        AS["AlertsService<br/>조회 캐시 · 임시 알림"]
        RX["DidimdolPushReceiver<br/>단일 FCM 수신기"]
        ROUTES["REST API<br/>/v1/alerts · /v1/devices"]
        PNS["PushNotificationService<br/>기기별 필터"]
        DB[("PostgreSQL 17<br/>기기 · 필터 · FCM 상태")]
    end

    APNS["Apple APNs<br/>(HTTP/2)"]

    subgraph IOS["iOS 앱 (SwiftUI)"]
        REPO["RemoteAlertRepository"]
        ROUTER["AlertDeepLinkRouter<br/>푸시 탭 → 상세"]
        PUSHM["PushNotificationManager<br/>토큰 · 설정 동기화"]
        FILTER["AlertFilterService<br/>맞춤 필터"]
        LOCAL[("로컬 캐시 · 북마크<br/>설정")]
        VIEWS["맞춤 피드 · 주변 · 검색 · 상세"]
    end

    DSSP -->|"① 3분 주기 동기화"| AS
    ROUTES -->|"① 조회"| AS
    REPO -->|"① GET /api/alerts*"| ROUTES
    REPO --> FILTER
    FILTER --> VIEWS
    REPO <-->|"오프라인"| LOCAL
    FCM -->|"② 실시간 수신"| RX
    RX -.->|"③ 임시 알림 등록"| AS
    RX -->|"②"| PNS
    PNS -->|"② 필터 통과 기기 발송"| APNS
    APNS -->|"② 배너 탭"| ROUTER
    ROUTER -->|"② 상세 조회"| REPO
    PNS -->|"대상 기기 조회"| DB
    RX <-->|"중복 방지"| DB
    PUSHM -->|"④ PUT/DELETE /v1/devices"| ROUTES
    ROUTES -->|"④ 저장"| DB

    linkStyle 0,1,2,3,4,5 stroke:#2563eb,stroke-width:2px
    linkStyle 6,8,9,10,11 stroke:#dc2626,stroke-width:2px
    linkStyle 7 stroke:#d97706,stroke-width:2px
    linkStyle 14,15 stroke:#16a34a,stroke-width:2px
```

| 번호 | 경로 | 선 색 | 요약 |
| :---: | :--- | :--- | :--- |
| ① | 공공 API 동기화·조회 | 파랑 | 서버가 `DSSP-IF-00247`을 3분마다 동기화해 캐시하고, iOS가 목록·검색·상세를 조회한 뒤 기기에서 맞춤 필터를 적용 |
| ② | FCM → APNs 재배포 | 빨강 | 안전디딤돌 FCM으로 받은 재난문자를 기기별 필터를 거쳐 HTTP/2 APNs로 재배포하고, 알림 탭 시 상세 화면으로 딥링크 |
| ③ | 임시 알림 캐시 연동 | 주황 점선 | 푸시 수신 직후 APNs 발송 **전에** 조회 캐시에 임시 알림을 올려 공공 API 반영 전에도 상세 조회 가능 (`#37`) |
| ④ | 기기 등록·설정 동기화 | 초록 | iOS가 APNs 토큰과 관심 지역·키워드·위급재난 예외 설정을 서버에 등록해 ②의 필터 기준으로 사용 |

---

## 2. 경로별 상세 흐름

### 2.1 ① 공공 API 동기화·조회 경로

```mermaid
sequenceDiagram
    autonumber
    participant DSSP as 공공 API<br/>DSSP-IF-00247
    participant AS as AlertsService
    participant API as Fastify REST API
    participant APP as iOS 앱
    participant LC as 로컬 피드 캐시

    loop 3분마다 (SAFETYDATA_SYNC_INTERVAL_MS)
        AS->>DSSP: 이번 달 · 지난달 재난문자 조회
        DSSP-->>AS: 원본 행
        AS->>AS: SafetyDataParserService 정제<br/>(지역 코드 매핑 · 분류 · 긴급 등급 · 본문)
        AS->>AS: 디스크 스냅샷 저장 (최근 1,500건)
    end
    APP->>API: GET /api/alerts?limit&offset
    API->>AS: listRecentAlerts
    AS-->>APP: 200 재난문자 목록 + syncedAt
    APP->>APP: AlertFilterService<br/>관심 지역 · 포함 우선 키워드 · 위급재난 예외
    APP->>LC: 최근 피드 스냅샷 저장
    alt 서버 연결 실패
        APP->>LC: 스냅샷 복원
        LC-->>APP: 캐시 목록 + 마지막 동기화 시각 (오프라인 보기 배너)
    end
```

- **주기 동기화**: 서버는 시작 시 디스크 스냅샷을 먼저 불러오고, 이번 달과 지난달 데이터를 3분 주기로 다시 받아 메모리 캐시에 합칩니다. 공공 API가 실패하면 기존 캐시를 그대로 응답합니다.
- **조회 API**: 맞춤 피드는 `GET /api/alerts`, 주변 알림은 현재 위치를 역지오코딩한 지역명으로 `GET /api/alerts?region=`, 통합 검색은 `GET /api/alerts/search`를 씁니다(`/api/*`는 `/v1/*`의 별칭).
- **과거 검색**: 검색 기간에 아직 캐시되지 않은 달이 있으면 공공 API에서 월 단위로 가져옵니다(검색 1회당 최근 6개월분까지, 메모리에 최대 24개월 보관).
- **맞춤 필터 위치**: 목록 조회 결과에는 iOS `AlertFilterService`가 필터를 적용합니다. 같은 정책을 서버 `PushNotificationService`도 구현합니다([4장](#4-서버ios-필터-정책-일치-지점)).

### 2.2 ② FCM → APNs 재배포 경로와 ③ 임시 알림 캐시 연동

```mermaid
sequenceDiagram
    autonumber
    participant FCM as 안전디딤돌 FCM
    participant RX as FCM 수신기<br/>DidimdolPushReceiver
    participant DB as PostgreSQL
    participant AS as AlertsService
    participant PNS as 푸시 필터·발송<br/>PushNotificationService
    participant APNS as Apple APNs
    participant APP as iOS 앱

    FCM->>RX: 재난문자 수신<br/>(smsTrsmSn · bAddrCd)
    RX->>DB: persistentId 기록
    Note over RX,DB: 이미 처리한 메시지면 중단
    RX->>AS: ③ 임시 알림 등록<br/>(isProvisional)
    RX-->>AS: ③ 강제 동기화 요청
    RX->>PNS: broadcastAlert
    PNS->>DB: 대상 기기 조회
    Note over PNS: 위급재난 예외 On → 바로 전달<br/>나머지 → 지역 · 포함 우선 키워드
    PNS->>APNS: HTTP/2 발송<br/>(위급재난 Critical Alert)
    APNS-->>PNS: 무효 토큰 → 기기 삭제
    APNS->>APP: 알림 배너
    APP->>APP: 탭 → 폴백 상세 표시
    APP->>AS: GET /api/alerts/{smsTrsmSn}
    AS-->>APP: 200 → 상세 교체
    Note over APP: 404 · 오류 → 폴백 유지
```

- **단일 수신기**: FCM 자격 증명과 처리한 `persistentId`를 PostgreSQL에 저장해 서버를 재시작해도 같은 수신기로 다시 연결하고, 같은 메시지를 두 번 재배포하지 않습니다(`#25`, 트러블슈팅 사례 #5).
- **기기별 필터**: 대상 지역(`bAddrCd`)과 기기 관심 지역이 겹치는지(일반구가 있는 시는 상위 시 코드로도 매칭) 확인하고, 포함 우선 키워드 규칙을 적용합니다. 위급재난 예외를 켠 기기에는 필터와 관계없이 전달합니다.
- **임시 알림 캐시(③)**: APNs 발송보다 먼저 조회 캐시에 임시 알림을 넣어, 사용자가 푸시를 탭했을 때 공공 API에 아직 반영되지 않았어도 상세가 열립니다. 이후 같은 일련번호의 정식 데이터가 동기화되면 교체되고, 일련번호가 달라도 ±1시간 안에 본문이 같은 정식 알림이 있으면 지워지며, 24시간이 지나면 만료됩니다. 캐시 반영에 실패해도 APNs 재배포는 계속합니다.
- **콜드 스타트 딥링크**: 앱이 꺼진 상태에서 알림을 탭해도 앱 델리게이트가 가진 `AlertDeepLinkRouter`가 요청을 보관했다가 화면이 준비되면 한 번만 상세로 이동합니다(`#33`, `#43`).

> 이 경로에서 가장 어려웠던 문제(실시간 푸시와 공공 API 반영 시차, 식별자 일치 전제 확인)는 [트러블슈팅 사례 #8](./AI_AND_TROUBLESHOOTING_GUIDE.md)에 정리했습니다.

### 2.3 ④ 기기 등록·설정 동기화

- iOS `PushNotificationManager`가 알림 권한과 APNs 디바이스 토큰을 받으면 `PUT /v1/devices`로 토큰, APNs 환경(Sandbox/Production), 관심 지역, 키워드 필터 방식·포함/제외 키워드, 위급재난 예외, 긴급 알림(Critical Alert) 설정을 등록합니다.
- 설정을 바꿀 때마다 0.35초 디바운스로 최신 설정만 다시 보내고, 재난알림받기를 끄거나 알림 권한이 거부되면 `DELETE /v1/devices`로 등록을 해제합니다(`#27`, 트러블슈팅 사례 #6).
- 서버는 이 정보를 `Device`·`DeviceRegion`·`DeviceKeyword` 테이블에 저장해 ②의 기기별 필터 기준으로 씁니다.

---

## 3. 데이터 저장 위치

| 위치 | 저장소 | 저장하는 데이터 | 비고 |
| :--- | :--- | :--- | :--- |
| 서버 | 메모리 (`AlertsService`) | 최근·과거 재난문자 캐시, 임시 알림 | 목록 TTL 120초, 과거 월 단위 캐시 최대 24개월 |
| 서버 | 디스크 `server/data/alerts-cache.json` | 최근 재난문자 스냅샷 (최대 1,500건) | 서버 재시작 직후 공공 API 응답 전에도 조회 가능 |
| 서버 | PostgreSQL 17 (Prisma 7) | `Device`, `DeviceRegion`, `DeviceKeyword`, `FcmReceiverCredential`, `FcmProcessedMessage` | 재난문자 자체는 DB에 저장하지 않음 |
| iOS | Caches `recent-feed-v1.json` | 최근 맞춤 피드 스냅샷 + 동기화 시각 | 오프라인 보기 (`#17`) |
| iOS | Application Support `bookmarked-alerts-v1.json` | 북마크한 재난문자 (최대 500건) | 오프라인 보관함 (`#35`) |
| iOS | `UserDefaults` | 관심 지역·별칭, 키워드 필터, 위급재난 예외, 개발자 모드 설정 | 설정 변경 시 ④로 서버와 동기화 |
| iOS | 앱 번들 `Regions.json` | 16개 시·도 법정동 계층 | `code.go.kr` 법정동코드 기반 (트러블슈팅 사례 #1) |

---

## 4. 서버·iOS 필터 정책 일치 지점

같은 사용자 설정이 인앱 목록(①)과 푸시(②)에서 다르게 동작하지 않도록 두 곳에 같은 정책을 구현하고 각각 테스트로 고정합니다.

| 정책 | iOS (`AlertFilterService`) | 서버 (`PushNotificationService`) |
| :--- | :--- | :--- |
| 관심 지역 매칭 (일반구 상위 시 포함) | `matchesSubscribedRegions` | `regionsOverlap` |
| 포함 키워드 우선 (`IncludeKeyword` > `ExcludeKeyword`) | `matchesKeywordRule` | `shouldDeliverByKeywordFilter` |
| 위급재난 예외 사용자 선택 | `shouldDisplayAlert` | `broadcastAlert`의 `isEmergencyOverrideEnabled` 분기 |
| 위급재난 판별 | 재난문자 긴급 등급 / 푸시 제목 `[위급재난]` (`PushAlertPayload.inferredSeverity`) | 푸시 제목 `[위급재난]` (`isEmergencyAlertTitle`) |

---

## 5. 현재 구조의 한계

- **단일 인스턴스 FCM 수신기**: 수신기가 서버 프로세스 하나에서만 동작합니다. 서버를 여러 대로 늘리면 같은 메시지를 중복 재배포하지 않도록 리더 선출이 필요합니다(Post-MVP).
- **단기 이력 캐시**: 재난문자는 DB에 영구 저장하지 않고 메모리 캐시와 디스크 스냅샷(최근 1,500건)으로만 유지합니다. 그보다 오래된 기간은 검색할 때마다 공공 API에서 월 단위로 다시 가져옵니다(장기 DB 아카이빙은 Post-MVP).
- **임시 알림 유실 가능성**: 임시 알림은 동기화가 성공할 때만 디스크에 저장되므로, 공공 API 장애 중 서버가 재시작되면 그 사이 받은 임시 알림은 사라집니다. 이 경우에도 iOS는 푸시 내용으로 폴백 상세를 보여 줍니다.
