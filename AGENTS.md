# AGENTS.md — DisasterAlert AI 작업 지침 (Team undefined)

이 저장소에서 작업하는 모든 AI 코딩 에이전트는 코드를 생성하거나 수정하기 전에 아래 규칙을 반드시 확인하고 준수해야 합니다.

## 1. 서비스 본질 및 아키텍처
- **팀명**: `undefined` (2인 팀)
- **서비스 목적**: **DisasterAlert**는 재난문자를 무분별하게 더 많이 전달하는 앱이 아니라, **사용자가 선택한 관심 지역(내 거주지·가족 거주지 등)과 포함/제외 키워드를 기준으로 꼭 필요한 재난 정보만 선별해 확인하고 검색하는 앱**입니다.
- **기술 스택**:
  - **클라이언트 (`ios/`)**: iOS **SwiftUI** (`CoreLocation`, `UserNotifications` APNs 기기 등록·동기화, 오프라인 캐시), 린터는 **`SwiftLint`** 사용
  - **백엔드 (`server/`)**: **Node.js (Fastify) + PostgreSQL 17 + Prisma 7** 서버 (**재난안전데이터 공유 플랫폼(`DSSP-IF-00247`)** 데이터 수집·정제 REST API 및 **안전디딤돌 FCM 실시간 수신 → HTTP/2 APNs 재배포** 파이프라인 제공)
  - **AI 표준 기술 활용**: iOS 화면 및 동작 검증 시 **`ios-simulator-skill`** 활용
  - **범위 현황 (ADR-004 반영)**: 초기 Post-MVP로 분류했던 **실시간 맞춤 푸시 알림(안전디딤돌 FCM 수신 → 기기별 APNs 재배포 → iOS APNs 등록·설정 동기화 및 푸시 알림 탭 상세 화면 딥링크)**이 MVP 조기 완료 후 확장 구현되었습니다. 따라서 서버의 푸시 필터링(`PushNotificationService`)과 iOS 인앱 필터링(`AlertFilterService`)은 동일한 핵심 도메인 정책을 일관되게 유지해야 합니다.

## 2. 확정된 핵심 도메인 정책 (필수 준수)
1. **포함 키워드 우선 원칙 (`IncludeKeyword` > `ExcludeKeyword`)**:
   - 하나의 재난문자에 사용자가 등록한 **포함 키워드**와 **제외 키워드**가 동시에 포함되어 있다면, 반드시 **포함 키워드를 우선시하여 결과를 표시**합니다.
2. **위급재난 예외 여부의 사용자 선택권 보장**:
   - 위급재난 문자를 필터(제외 키워드·지역 조건 등)와 무관하게 항상 표시할지 여부는 하드코딩하지 않고 **사용자가 설정에서 직접 선택(On/Off)**할 수 있도록 구현합니다.
3. **핵심 기능 6가지**:
   - 관심 지역 다중 선택·별칭(생활권 배지/빠른 필터) 및 필터링
   - 포함 키워드 / 제외 키워드 및 위급재난 예외 옵션 설정
   - 현재 위치(`CoreLocation`) 기반 주변 지역 재난문자 조회
   - 지나간 재난문자 다조건 검색 (날짜, 지역, 재난 종류[태풍·호우·화재 등], 자유 검색어)
   - 재난문자 상세 내용 확인 및 로컬 캐시 기반 오프라인 보기
   - 실시간 맞춤 푸시 알림 (안전디딤돌 FCM 수신 → 기기별 APNs 재배포, iOS 토큰·설정 자동 동기화 및 푸시 탭 상세 딥링크)

## 3. 참조 문서 우선순위
작업 전 관련 문서를 먼저 읽고 규칙을 따릅니다.
1. 목표 및 MVP 범위: `docs/PROJECT_CHARTER.md`
2. 도메인 용어·네이밍·폴더 구조·SwiftLint 규칙: `docs/CODE_CONVENTION.md`
3. 브랜치·PR·마감 규정: `docs/GIT_AND_PR_RULES.md`
4. AI 활용(`ios-simulator-skill`) 및 오답 교정 기록: `docs/AI_AND_TROUBLESHOOTING_GUIDE.md`

## 4. 코드 작성 및 검증 수칙
- **표준 도메인 용어 사용**: `docs/CODE_CONVENTION.md`의 용어 사전(`DisasterAlert`, `DisasterCategory`, `SubscribedRegion`, `IncludeKeyword`, `ExcludeKeyword`, `AlertFilterRule` 등)을 일관되게 사용합니다.
- **비즈니스 로직 분리**: 지역 매칭, 포함 우선 키워드 판별, 위급재난 예외 옵션 적용, 복합 검색 조건 로직은 SwiftUI `View` 내부에 작성하지 않고 테스트 가능한 순수 도메인 모델/서비스로 분리합니다.
- **4대 상태 처리 필수**: 모든 화면/데이터 연동 시 로딩(Loading), 빈 결과(Empty), 위치 권한 거부(Permission Denied), 네트워크 오류(Error) 상태를 빠짐없이 처리합니다.
- **린트 및 시뮬레이터 검증**: iOS 코드 변경 후에는 반드시 **`SwiftLint`** 검사와 단위 테스트 통과를 확인하며, UI/동작 검증 시 `ios-simulator-skill`을 적극 활용합니다.

## 5. 마감 시각 절대 준수 (Code Freeze)
- **2026년 12월 20일(일) 23:59** 이후(12월 21일 00:00부터)에는 어떠한 기능 코드, 테스트 코드, 설정 파일 커밋도 생성하거나 권장하지 않습니다. 마감 이후에는 오직 `README.md`와 발표 자료 수정만 허용됩니다.
