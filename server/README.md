# DisasterAlert Server (`server/`)

Fastify + PostgreSQL + Prisma 7 (`@prisma/adapter-pg`) 기반의 재난문자 조회·검색 API 및 실시간 푸시 재배포 서버입니다.

- **재난문자 조회·검색 API**: 행정안전부 재난안전데이터 공유 플랫폼(`DSSP-IF-00247`) 데이터를 주기적으로 동기화·정제하고 디스크 캐시(`/app/data/alerts-cache.json`)와 함께 목록·다조건 검색·상세 조회 API를 제공합니다. 안전디딤돌 실시간 푸시로 먼저 받은 재난문자는 임시 알림(`isProvisional: true`)으로 즉시 노출하고, 공공 API에 반영되면 정식 데이터로 교체합니다.
- **실시간 푸시 수신 및 APNs 재배포**: 안전디딤돌 단일 FCM 수신기(`push-receiver-v2`, 자격 증명 및 중복 방지 `persistentIds` PostgreSQL 영속화)로 수신한 재난 알림을 기기별 필터(관심 지역·일반구 상위 시 매칭·포함 우선 키워드·위급재난 예외)에 따라 HTTP/2 APNs(`sandbox` / `production`, Critical Alert 지원)로 재배포합니다.

## 요구 사항

- **Node.js**: `>= 22.18.0` (권장: Node.js 24 LTS)
- **패키지 매니저**: `pnpm` (`>= 10.0.0`, `packageManager: pnpm@12.18.0`)
- **PostgreSQL**: `17` (Docker Compose 또는 Dev Container로 즉시 실행 가능)
- 외부 공개 시 반드시 **HTTPS 리버스 프록시** 뒤에 배치하세요 (`TRUST_PROXY=true`).

## 개발 환경 구축 (Docker & Dev Container)

### 방법 1: VS Code / Cursor Dev Container (권장)

저장소 루트의 `.devcontainer/` 설정을 사용하면 **Node.js 24 + pnpm + PostgreSQL 17 + Prisma 7** 환경이 자동으로 구성됩니다.

1. Docker Desktop(또는 Docker Engine)을 실행합니다.
2. VS Code / Cursor에서 저장소를 열고 **Reopen in Container**를 선택합니다.
3. `post-create.sh`가 자동으로 `server/.env` 생성, `pnpm install --frozen-lockfile`, `prisma generate`, `prisma migrate deploy`를 수행합니다.
4. 컨테이너 터미널에서 바로 개발 서버를 실행합니다:
   ```bash
   cd server
   pnpm run dev
   ```

### 방법 2: 로컬 Node.js + Docker Compose PostgreSQL

```bash
# 저장소 루트에서 PostgreSQL 컨테이너 실행
docker compose up -d postgres

cd server
cp .env.example .env
pnpm install
pnpm run prisma:migrate:deploy
pnpm run dev
```

전체 스택(PostgreSQL + 서버 컨테이너)을 한 번에 실행하려면 저장소 루트에서 아래 명령을 사용합니다:

```bash
docker compose up -d --build
```

`docker compose`는 `postgres` → `migrate`(`prisma migrate deploy` 1회 실행 후 종료) → `server` 순서로 기동합니다. 서버 이미지는 멀티 스테이지로 빌드되어 런타임에는 운영 의존성만 포함하고, 비루트(`node`) 사용자로 실행되며 `/health` 기반 `HEALTHCHECK`가 설정되어 있습니다.

- **APNs·공공 API·FCM·테스트 API 키**: `server/.env`가 있으면 서버 컨테이너가 읽습니다(`APNS_*`가 없으면 APNs 비활성, `SAFETYDATA_API_KEY`가 없으면 캐시가 없을 때 `/v1/alerts*`가 `503` 반환). `DATABASE_URL`, `HOST`, `PORT`는 Compose가 덮어씁니다. `.env.example`을 복사했다면 `SAFETYDATA_API_KEY`, `TEST_PUSH_API_KEY`, `APNS_*` 자리표시자 값을 반드시 실제 값으로 바꾸거나 지우세요.
- **APNs 인증 키(`.p8`) 및 FCM 시드 파일**: `server/secrets/`에 넣고 `APNS_PRIVATE_KEY_PATH=/run/secrets/AuthKey_<KEY_ID>.p8` (필요 시 `DIDIMDOL_CREDENTIALS_FILE`, `DIDIMDOL_PERSISTENT_IDS_FILE`)로 지정합니다. 이 디렉터리는 읽기 전용으로 마운트되며 Git·Docker 빌드 컨텍스트에서 제외됩니다.
- **디스크 캐시 볼륨**: 재난문자 스냅샷(`/app/data/alerts-cache.json`)은 Docker 명명 볼륨(`server_data`)에 저장되어 컨테이너 재시작 후에도 유지됩니다.
- **포트·DB 계정**: 저장소 루트 `.env`(또는 셸 환경 변수)에서 `SERVER_PORT`, `POSTGRES_PORT`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`를 바꿀 수 있습니다. 운영 배포 시 `POSTGRES_PASSWORD`는 반드시 변경하세요. PostgreSQL 포트는 `127.0.0.1`에만 바인딩됩니다.
- **프록시 신뢰**: 리버스 프록시 뒤에서 운영할 때만 `server/.env`에 `TRUST_PROXY=true`를 설정하세요.

## 환경 변수

```bash
# 서버 및 데이터베이스
export HOST=0.0.0.0
export PORT=3000
export DATABASE_URL=postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public
export TRUST_PROXY=true

# 재난안전데이터 공유 플랫폼 (DSSP-IF-00247)
export SAFETYDATA_API_KEY=YOUR_SAFETYDATA_API_KEY
# export SAFETYDATA_BASE_URL=https://www.safetydata.go.kr/V2/api/DSSP-IF-00247
# export SAFETYDATA_SYNC_INTERVAL_MS=180000
# export SAFETYDATA_TIMEOUT_MS=20000

# 안전디딤돌 실시간 FCM 수신기
export DIDIMDOL_RECEIVER_ENABLED=true
# export DIDIMDOL_CREDENTIALS_FILE=/run/secrets/credentials.json
# export DIDIMDOL_PERSISTENT_IDS_FILE=/run/secrets/persistentIds.json

# APNs 및 테스트 푸시
export APNS_TEAM_ID=YOUR_TEAM_ID
export APNS_KEY_ID=YOUR_KEY_ID
export APNS_TOPIC=com.example.app
export APNS_PRIVATE_KEY_PATH=/run/secrets/AuthKey_YOUR_KEY_ID.p8
export APNS_ENVIRONMENT=production
export TEST_PUSH_API_KEY=REPLACE_WITH_AT_LEAST_32_RANDOM_CHARACTERS
```

| 구분             | 변수명                                                               | 기본값                                                                       | 설명                                                                                                                                                    |
| :--------------- | :------------------------------------------------------------------- | :--------------------------------------------------------------------------- | :------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **서버/DB**      | `HOST`                                                               | `0.0.0.0`                                                                    | 바인딩 호스트                                                                                                                                           |
| **서버/DB**      | `PORT`                                                               | `3000`                                                                       | 리슨 포트 (`1~65535`)                                                                                                                                   |
| **서버/DB**      | `DATABASE_URL`                                                       | `postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public` | PostgreSQL 연결 URL (`postgresql://` 또는 `postgres://`)                                                                                                |
| **서버/DB**      | `TRUST_PROXY`                                                        | `false`                                                                      | 리버스 프록시 신뢰 여부 (`true`/`false`/`1`/`0`)                                                                                                        |
| **재난문자 API** | `SAFETYDATA_API_KEY` _(별칭: `SAFETY_DATA_API_KEY`)_                 | 없음 _(선택)_                                                                | 재난안전데이터 공유 플랫폼 인증키. `SAFETYDATA_API_KEY` 우선, 미설정 시 `SAFETY_DATA_API_KEY` 폴백. 미설정·무캐시 상태에서는 `/v1/alerts*`가 `503` 반환 |
| **재난문자 API** | `SAFETYDATA_BASE_URL`                                                | `https://www.safetydata.go.kr/V2/api/DSSP-IF-00247`                          | 재난문자 외부 API 엔드포인트 URL (`http://` 또는 `https://`)                                                                                            |
| **재난문자 API** | `SAFETYDATA_SYNC_INTERVAL_MS`                                        | `180000`                                                                     | 백그라운드 재난문자 동기화 주기(ms, `0~86400000`, `0`이면 주기 동기화 비활성)                                                                           |
| **재난문자 API** | `SAFETYDATA_TIMEOUT_MS`                                              | `20000`                                                                      | 외부 재난문자 API 요청 타임아웃(ms, `500~60000`)                                                                                                        |
| **FCM 수신기**   | `DIDIMDOL_RECEIVER_ENABLED`                                          | `true`                                                                       | 안전디딤돌 실시간 FCM 수신기 활성화 여부 (`true`/`false`/`1`/`0`)                                                                                       |
| **FCM 수신기**   | `DIDIMDOL_CREDENTIALS_FILE`                                          | 없음 _(선택)_                                                                | PostgreSQL에 자격 증명이 없을 때 초기 시드로 적재할 FCM 자격 증명 JSON 파일 경로                                                                        |
| **FCM 수신기**   | `DIDIMDOL_PERSISTENT_IDS_FILE`                                       | 없음 _(선택)_                                                                | 초기 시드 시 중복 발송 방지를 위해 함께 적재할 `persistentIds` JSON 파일 경로                                                                           |
| **APNs**         | `APNS_TEAM_ID`, `APNS_KEY_ID`, `APNS_TOPIC`, `APNS_PRIVATE_KEY_PATH` | 없음 _(선택)_                                                                | Apple APNs JWT 인증 정보. 4개 모두 설정하거나 모두 생략해야 하며, 생략 시 APNs 발송 비활성 상태로 기동                                                  |
| **APNs**         | `APNS_ENVIRONMENT`                                                   | `production`                                                                 | 기본 APNs 환경 (`production` 또는 `sandbox`)                                                                                                            |
| **APNs**         | `TEST_PUSH_API_KEY`                                                  | 없음 _(선택)_                                                                | `POST /v1/devices/test` 호출용 Bearer 토큰 (설정 시 최소 32자 이상)                                                                                     |

## 주요 명령어

```bash
cd server

# Prisma Client 생성 (src/generated/prisma)
pnpm run prisma:generate

# 개발용 마이그레이션 생성 및 적용
pnpm run prisma:migrate:dev

# 기존 마이그레이션 적용 (배포 / CI / Dev Container)
pnpm run prisma:migrate:deploy

# Prisma Studio 실행 (http://localhost:5555)
pnpm run prisma:studio

# 개발 서버 실행 (파일 변경 감지)
pnpm run dev

# 프로덕션 실행
pnpm start

# ESLint + Prettier 검사
pnpm run lint

# 단위 및 API 테스트
pnpm test

# PostgreSQL 연동 통합 테스트 포함 실행
TEST_DATABASE_URL=postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public pnpm test
```

## 제공 API 요약

| 메서드 & 경로                                          | 설명                                                                                                                     | 주요 파라미터 / 제한 및 인증                                                                                                                                                                              |
| :----------------------------------------------------- | :----------------------------------------------------------------------------------------------------------------------- | :-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `GET /v1/alerts` _(별칭: `/api/alerts`)_               | 최근 재난문자 목록 조회 (`200 OK`, `syncedAt` 및 전체 건수 포함)                                                         | 쿼리: `limit`(1~500, 기본 100), `offset`(0~50000), `region`, `regionCode`(5/10자리), `category`(쉼표 구분 가능), `severity`, `refresh`(`true`/`false`) · 인증 없음 · IP당 분당 120회 (`/v1/alerts*` 합산) |
| `GET /v1/alerts/search` _(별칭: `/api/alerts/search`)_ | 지나간 재난문자 다조건 검색 (`200 OK`)                                                                                   | 쿼리: `startDate`, `endDate`(`YYYY-MM-DD`), `region`, `regionCode`, `category`, `severity`, `keyword`(또는 `q`), `limit`, `offset` · 인증 없음 · IP당 분당 120회 (`/v1/alerts*` 합산)                     |
| `GET /v1/alerts/:id` _(별칭: `/api/alerts/:id`)_       | 재난문자 단건 상세 조회 (`200 OK`, 미존재 시 `404 Not Found`, 공공 API 반영 전 실시간 푸시 알림은 `isProvisional: true`) | 경로: `id`(1~64자) · 인증 없음 · IP당 분당 120회 (`/v1/alerts*` 합산)                                                                                                                                     |
| `PUT /v1/devices`                                      | APNs 디바이스 등록 또는 필터 설정(지역·포함/제외 키워드·위급재난 예외 등) 갱신 (`204 No Content`)                        | 본문 최대 8KB · IP당 분당 60회 (`DELETE`와 합산)                                                                                                                                                          |
| `DELETE /v1/devices`                                   | APNs 디바이스 등록 해제 (`204 No Content`, 멱등)                                                                         | 본문 최대 8KB · IP당 분당 60회 (`PUT`과 합산)                                                                                                                                                             |
| `POST /v1/devices/test`                                | 등록된 특정 디바이스로 APNs 연결 확인 테스트 발송                                                                        | `Bearer <TEST_PUSH_API_KEY>` · 본문 최대 8KB · IP당 분당 10회                                                                                                                                             |
| `GET /health`                                          | 서버, PostgreSQL(Prisma), 안전디딤돌 FCM 수신기 준비 상태 확인 (`200 OK` / DB 장애·수신기 연결 중 `503`)                 | 인증 없음                                                                                                                                                                                                 |
