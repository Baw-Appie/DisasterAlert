# 발표 Q&A 예상 질문과 30초 답변 (QNA)

발표 후 질의응답에서 나올 만한 질문과 두 사람이 같은 내용으로 답할 수 있도록 맞춘 30초 답변입니다. 답변은 저장소 문서와 코드에서 확인한 사실만 담았고, 근거 위치를 함께 적었습니다. 화면이 필요한 답변은 슬라이드 부록(`index.html#21`~`#27`)을 엽니다.

> **답변 원칙**: 결론 한 문장 → 이유 1~2개 → 근거(ADR·사례·테스트) 순서로 말합니다. 모르는 것은 추측하지 않고 "확인하지 않았습니다"라고 말한 뒤 향후 과제로 연결합니다.

---

## A. 설계 결정

### Q1. 왜 iOS에서 공공 API를 직접 호출하지 않고 Node.js 서버를 뒀나요?

> 세 가지 이유입니다. 첫째, 공공 API 인증키를 앱에 넣으면 누구나 꺼낼 수 있어서 서버에만 둡니다. 둘째, 실제 데이터는 오래된 순서로 내려오고 발송 기관이 본문 끝에 붙는 등 정제가 필요해서, 이것을 서버에서 한 번에 처리합니다. 셋째, 날짜·지역·종류·검색어 조합 검색과 FCM → APNs 푸시 중계는 서버가 있어야 할 수 있습니다.

- 근거: [ADR-001](../TEAM_GROUND_RULES.md), [ADR-004](../TEAM_GROUND_RULES.md), [사례 #2](../AI_AND_TROUBLESHOOTING_GUIDE.md)

### Q2. 왜 포함 키워드가 제외 키워드보다 우선인가요?

> 필터의 목적을 "덜 보여주기"가 아니라 "놓치지 않기"로 잡았기 때문입니다. 사용자가 '화재'를 관심 주제로 등록했는데, 같은 문자에 '교통통제'가 들어 있다는 이유로 숨겨지면 정작 중요한 안전 정보를 놓치게 됩니다. 명시적으로 관심을 표시한 쪽을 우선합니다.

- 근거: [ADR-002](../TEAM_GROUND_RULES.md), `AlertFilterServiceTests.testIncludeKeywordOverridesExcludeKeywordWhenBothMatch`, 서버 `push-notification.service.test.js`

### Q3. 위급재난 예외는 왜 항상 켜두지 않고 On/Off 옵션으로 두었나요? 끄면 위험하지 않나요?

> 저희 서비스의 핵심이 "수신 범위를 사용자가 설계한다"는 것이라, 위급재난 예외도 서비스가 강제하지 않고 사용자가 고르게 했습니다. 그리고 DisasterAlert는 휴대폰 기본 재난문자를 대체하는 앱이 아니라 그 위에서 정리해 주는 앱입니다. 앱에서 옵션을 꺼도 휴대폰 기본 재난문자 수신에는 영향을 주지 않습니다.

- 근거: [ADR-002](../TEAM_GROUND_RULES.md), `testEmergencyOverrideRespectsUserToggleChoice`

### Q4. 서버 필터와 앱 필터가 따로 있으면 결과가 달라지지 않나요?

> 그래서 두 곳에 같은 정책을 구현하고 같은 경계 조건으로 각각 테스트했습니다. 포함 우선, 위급재난 예외, 일반구와 상위 시 매칭(예: 수원시 ↔ 수원시 영통구)을 앱의 `AlertFilterService`와 서버의 `PushNotificationService`에서 모두 검증했고, 위급재난 예외 값은 앱 필터·서버 등록·푸시 필터 세 곳에서 같은 값으로 적용되는 것을 확인했습니다.

- 근거: [TEST_RESULTS_SUMMARY.md ①·②](../TEST_RESULTS_SUMMARY.md), [SYSTEM_ARCHITECTURE.md §3.1](../SYSTEM_ARCHITECTURE.md)

---

## B. 실시간 푸시와 핵심 난관

### Q5. 실시간 푸시가 공공 API보다 먼저 오면 상세 화면은 어떻게 되나요?

> 두 겹으로 처리합니다. 서버는 푸시를 받으면 APNs로 보내기 전에 그 문자를 임시 알림(`isProvisional`)으로 캐시에 먼저 올려서, 사용자가 누를 때는 상세가 이미 준비되어 있습니다. 공공 API에 같은 번호가 들어오면 정식 데이터로 바뀌고, 번호가 달라도 1시간 안에 본문이 같은 정식 알림이 생기면 지우며, 24시간이 지나면 만료됩니다. 만약 서버에서도 못 찾으면 앱이 푸시 내용으로 폴백 상세를 보여줍니다.

- 근거: [SYSTEM_ARCHITECTURE.md §4](../SYSTEM_ARCHITECTURE.md#4-임시-알림-캐시--두-경로의-연결), [사례 #8](../AI_AND_TROUBLESHOOTING_GUIDE.md), `alerts.routes.test.js` 수명 주기 테스트
- 화면: 부록 S6 (`index.html#26`)

### Q6. 푸시의 `smsTrsmSn`과 공공 API의 `SN`이 같은 번호라는 건 어떻게 확인했나요?

> 처음에는 확인할 근거가 없어서, 같다고 가정하지 않고 본문 비교와 24시간 만료라는 안전장치를 따로 넣었습니다. 그 뒤 12월 12일에 운영 서버와 실기기에서 실제 안전디딤돌 푸시를 눌렀을 때 폴백 안내 없이 서버의 정식 상세가 바로 열리는 것을 보고 같은 번호임을 확정했습니다.

- 근거: [사례 #8 실데이터 종단 확인](../AI_AND_TROUBLESHOOTING_GUIDE.md), [TEAM_GROUND_RULES.md 4주차](../TEAM_GROUND_RULES.md)

### Q7. 서버를 여러 대로 늘리면 FCM 수신기는 어떻게 되나요?

> 현재는 단일 인스턴스 구조라는 한계를 인정합니다. 안전디딤돌 FCM 토큰 하나를 서버 한 대가 받기 때문에, 그대로 여러 대를 띄우면 같은 푸시를 여러 번 재배포할 수 있습니다. 확장하려면 수신기를 한 대만 맡도록 리더 선출이나 분산 잠금이 필요하고, 재난문자 원본도 DB에 장기 저장하는 구조로 바꿔야 합니다. 둘 다 향후 과제로 정리해 두었습니다.

- 근거: [SYSTEM_ARCHITECTURE.md §6](../SYSTEM_ARCHITECTURE.md#6-장애-대응과-현재-한계), [PROJECT_CHARTER.md Post-MVP](../PROJECT_CHARTER.md)

### Q8. 같은 푸시가 두 번 오거나, 서버가 재시작되면 중복 발송되지 않나요?

> FCM 메시지마다 붙는 `persistentId`를 PostgreSQL에 기록해서, 이미 처리한 메시지는 다시 재배포하지 않습니다. FCM 자격 증명도 DB에 저장하기 때문에 컨테이너를 재시작해도 새 토큰을 등록하지 않고 이어서 받습니다.

- 근거: [사례 #5](../AI_AND_TROUBLESHOOTING_GUIDE.md), `device.repository.test.js`, `didimdol-push-receiver.service.test.js`

### Q9. 시연에서 보여준 푸시는 실제 재난 푸시인가요?

> 시연에서는 실제 재난이 발생하는 시각을 맞출 수 없어서, 서버가 재배포하는 것과 같은 형식의 페이로드를 시뮬레이터에 주입했습니다. 대신 누른 뒤 열리는 상세는 운영 서버의 실제 데이터입니다. 실제 안전디딤돌 FCM에서 APNs로 받은 장면은 실기기 녹화 자료로 따로 보여드릴 수 있습니다.

- 근거: [LIVE_DEMO_SCENARIO.md S6 설명 포인트](../LIVE_DEMO_SCENARIO.md#3-라이브-시연-동선-약-5분), 백업 자산 `20`·`22`

### Q10. Critical Alert(무음 모드에서도 울리는 알림)도 되나요?

> 네. Critical Alert는 Apple의 별도 승인이 필요한 권한인데, 저희는 Apple로부터 Critical Alerts entitlement를 승인받았습니다. 서버는 사용자가 위급재난 예외를 켜고 Critical 알림을 허용한 기기에만, 긴급·위급재난 문자를 `interruption-level: critical`로 보냅니다. 권한이 없는 기기는 자동으로 일반 알림으로 받습니다.

- 근거: [SYSTEM_ARCHITECTURE.md §3.1](../SYSTEM_ARCHITECTURE.md#31-기기별-전달-판정)(Critical 판정), `DeviceRegistrationDTO.swift`(`isEmergencyOverrideEnabled && isCriticalAlertAuthorized`일 때만 `.critical`로 등록)
- ⚠️ **발표 전 확인 (팀 내부 메모, 2026-12-15 기준)**: Apple 승인은 받았지만, 저장소 `main` 빌드에는 아직 반영되지 않았습니다.
  - `ios/Config/DisasterAlert.entitlements`에 `com.apple.developer.usernotifications.critical-alerts` 키가 없습니다 (`aps-environment`만 있음).
  - `NotificationSystemAdapters.requestAuthorization()`가 `[.alert, .sound, .badge]`만 요청하고 `.criticalAlert`는 요청하지 않습니다.
  - 그래서 현재 빌드에서는 iOS가 Critical 권한을 묻지 않고, 기기는 항상 일반 알림 모드로 등록됩니다.
  - **12/20 코드 프리즈 전에** 두 곳을 반영하고 실기기에서 확인하면 위 답변 그대로 말하면 됩니다. 반영하지 않으면 "서버 경로와 Apple 승인은 준비됐고, 앱에서 권한을 요청하는 부분은 다음 단계"라고 답합니다.

---

## C. 데이터와 개인정보

### Q11. 현재 위치 정보를 서버로 보내나요?

> 좌표는 저희 서버로 보내지 않습니다. 앱이 iOS 기본 역지오코딩(`CLGeocoder`)으로 현재 행정구역 이름을 구한 뒤, 그 지역 이름으로 재난문자를 조회합니다. 푸시용으로 서버에 저장하는 것도 관심 지역의 5자리 시·군·구 코드와 키워드, 알림 설정뿐입니다.

- 근거: `ios/DisasterAlert/Core/Location/LocationManager.swift`(`CLGeocoder`), [SYSTEM_ARCHITECTURE.md §5](../SYSTEM_ARCHITECTURE.md#5-데이터-저장-위치)

### Q12. 지나간 재난문자는 얼마나 오래 검색할 수 있나요?

> 서버는 최근 2개월을 메모리에 두고, 과거 달은 검색할 때 필요한 달만 공공 API에서 가져와 최대 24개월치까지 보관합니다. 한 번 검색할 때 기간은 최대 6개월입니다. 원본을 DB에 쌓지는 않아서 장기 아카이빙은 향후 과제입니다.

- 근거: [SYSTEM_ARCHITECTURE.md §2·§5](../SYSTEM_ARCHITECTURE.md)

### Q13. 오프라인에서는 무엇을 볼 수 있나요?

> 마지막으로 성공한 맞춤 피드(최대 500건)와 동기화 시각을 기기에 저장해 두어서, 서버에 연결되지 않아도 그 목록과 상세를 볼 수 있습니다. 보관함에 저장한 문자도 오프라인에서 열립니다. 캐시가 아예 없을 때는 오류 상태와 다시 시도 버튼을 보여줍니다.

- 근거: [사례 #4](../AI_AND_TROUBLESHOOTING_GUIDE.md), `AlertFeedCacheTests`, 부록 S7 (`index.html#25`)

---

## D. AI 활용과 품질

### Q14. AI가 만든 코드를 팀원이 이해하고 있다고 어떻게 보장하나요?

> 세 가지 장치를 두었습니다. 첫째, AI에게 규칙 문서(`AGENTS.md`, 코드 컨벤션)를 기준으로 작업하게 해서 정책과 용어가 일관됩니다. 둘째, 핵심 로직은 경계값 단위 테스트와 함께 작성하고, 모든 PR은 상대 팀원이 리뷰한 뒤 CI를 통과해야 머지됩니다. 셋째, AI가 틀린 사례를 트러블슈팅 문서에 원인과 재발 방지책까지 기록했습니다.

- 근거: [AI_AND_TROUBLESHOOTING_GUIDE.md §1·§4](../AI_AND_TROUBLESHOOTING_GUIDE.md)

### Q15. `ios-simulator-skill`을 쓰기 전과 후에 무엇이 달라졌나요?

> 전에는 시뮬레이터 캡처를 눈으로 보는 검증이 중심이었습니다. 스킬을 쓰고 나서는 접근성 트리를 기준으로 버튼을 찾아 누르고, 위치 권한을 회수하거나 좌표를 주입하고, 서버에 닿지 않는 환경을 만드는 것까지 스크립트로 재현할 수 있게 됐습니다. 그래서 위치 권한 거부나 오프라인 같은 예외 상태를 매번 같은 방법으로 확인할 수 있었습니다.

- 근거: [AI_AND_TROUBLESHOOTING_GUIDE.md §2.1](../AI_AND_TROUBLESHOOTING_GUIDE.md#21-ios-simulator-skill-4주차-통합-검증-실행-기록-2026-12-14)

### Q16. 테스트 커버리지는 몇 퍼센트인가요?

> 커버리지 수치는 측정하지 않았습니다. 대신 핵심 정책과 기능별로 어떤 테스트가 무엇을 검증하는지를 표로 정리했고, iOS 72개와 서버 35개 테스트가 모두 통과했습니다. 커버리지 측정은 다음에 CI에 붙일 수 있는 개선점입니다.

- 근거: [TEST_RESULTS_SUMMARY.md](../TEST_RESULTS_SUMMARY.md)

### Q17. 푸시가 실제로 얼마나 빨리 도착하는지 측정했나요?

> 발령부터 기기 도착까지의 지연 시간은 수치로 측정하지 않았습니다. 확인한 것은 실제 안전디딤돌 푸시가 기기에 도착하고, 눌렀을 때 정식 상세가 바로 열린다는 종단 흐름입니다. 지연 측정은 서버 수신 시각과 APNs 전송 시각을 로그로 남기는 방식으로 다음에 추가할 수 있습니다.

---

## E. 협업

### Q18. 2인 팀에서 상호 리뷰가 실제로 의미가 있었나요?

> 처음에는 코멘트 없는 Approve가 많았고, Approve 없이 머지된 PR도 2주차에 3건 있었습니다. 이것을 회고에서 문제로 잡고, CI 두 체크 통과와 상대 Approve를 머지 조건으로 운영한 뒤로는 머지된 PR이 모두 Approve를 거쳤습니다. 리뷰와 함께 AI 멀티 에이전트 리뷰, 시뮬레이터 캡처 검토를 더해 실제 결함을 찾은 사례도 있습니다.

- 근거: [TEAM_GROUND_RULES.md §5 KPT](../TEAM_GROUND_RULES.md#5-주간-kpt-회고-기록), 사례 #3·#11

### Q19. 기여도가 한쪽에 치우치지 않았나요?

> 1주차에는 커밋이 한 사람에게 몰렸고, 회고에서 이를 문제로 기록했습니다. 2주차부터 인프라·CI·품질 영역을 홍윤석이 직접 이슈와 PR로 맡으면서 나뉘었습니다. 영역을 나눈 기준과 각자 담당한 이슈 번호는 역할 배정표에 그대로 남아 있습니다.

- 근거: [TEAM_GROUND_RULES.md §2.1](../TEAM_GROUND_RULES.md#21-담당-영역-배정표), 슬라이드 16

---

## F. 서비스 범위

### Q20. 이미 안전디딤돌 같은 앱이 있는데 무엇이 다른가요?

> 저희는 재난문자를 새로 만드는 것이 아니라, 이미 오는 재난문자의 수신 범위를 사용자가 설계하게 만든 것이 차이입니다. 가족 지역을 별칭으로 묶어 한 번에 보고, 포함 우선 키워드와 위급재난 예외를 직접 고르며, 같은 조건이 앱 피드와 실시간 푸시에 똑같이 적용됩니다. 지나간 문자를 조건으로 다시 찾고 보관하는 기능도 함께 제공합니다.

- 근거: [PROJECT_CHARTER.md §1.2](../PROJECT_CHARTER.md#12-정의와-기능의-연결성-검증)
- 주의: 다른 앱의 기능을 단정해서 비교하지 않고, 저희가 구현한 것을 중심으로 답합니다.
