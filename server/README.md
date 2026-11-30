# DisasterAlert Server (`server/`)

Fastify + PostgreSQL + Prisma 7 (`@prisma/adapter-pg`) + HTTP/2 APNs(`sandbox` / `production`, Critical Alert 지원) 기반 디바이스 등록 및 재난 푸시 발송 서버입니다.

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
docker compose up --build
```

## 환경 변수

```bash
export APNS_TEAM_ID=YOUR_TEAM_ID
export APNS_KEY_ID=YOUR_KEY_ID
export APNS_TOPIC=com.example.app
export APNS_PRIVATE_KEY_PATH=/run/secrets/AuthKey_YOUR_KEY_ID.p8
export APNS_ENVIRONMENT=production
export HOST=0.0.0.0
export PORT=3000
export DATABASE_URL=postgresql://postgres:postgres@localhost:5432/disaster_alert?schema=public
export TRUST_PROXY=true
export TEST_PUSH_API_KEY=REPLACE_WITH_AT_LEAST_32_RANDOM_CHARACTERS
```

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

| 메서드 & 경로           | 설명                                                 | 제한 및 인증                                                |
| :---------------------- | :--------------------------------------------------- | :---------------------------------------------------------- |
| `PUT /v1/devices`       | APNs 디바이스 등록 또는 설정 갱신 (`204 No Content`) | 본문 최대 8KB, IP당 분당 60회 (`DELETE`와 합산)             |
| `DELETE /v1/devices`    | APNs 디바이스 등록 해제 (`204 No Content`, 멱등)     | 본문 최대 8KB, IP당 분당 60회 (`PUT`과 합산)                |
| `POST /v1/devices/test` | 등록된 특정 디바이스로 APNs 연결 확인 테스트 발송    | `Bearer <TEST_PUSH_API_KEY>`, 본문 최대 8KB, IP당 분당 10회 |
| `GET /health`           | 서버 및 PostgreSQL(Prisma) 상태 확인 (`200 OK`)      | 인증 없음                                                   |
