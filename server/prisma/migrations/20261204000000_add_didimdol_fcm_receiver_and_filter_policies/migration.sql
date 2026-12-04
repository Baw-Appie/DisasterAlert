-- AlterEnum
ALTER TYPE "keyword_filter_mode" ADD VALUE IF NOT EXISTS 'include_and_exclude';

-- CreateEnum
CREATE TYPE "keyword_kind" AS ENUM ('include', 'exclude');

-- AlterTable
ALTER TABLE "devices"
ADD COLUMN "is_emergency_override_enabled" BOOLEAN NOT NULL DEFAULT false;

-- AlterTable
ALTER TABLE "device_keywords"
ADD COLUMN "kind" "keyword_kind" NOT NULL DEFAULT 'exclude';

UPDATE "device_keywords" AS dk
SET "kind" = 'include'
FROM "devices" AS d
WHERE dk."token" = d."token"
  AND d."keyword_filter_mode" = 'allow';

ALTER TABLE "device_keywords" DROP CONSTRAINT "device_keywords_pkey";

DROP INDEX IF EXISTS "idx_device_keywords_token_position";

ALTER TABLE "device_keywords"
ADD CONSTRAINT "device_keywords_pkey" PRIMARY KEY ("token", "kind", "normalized_keyword");

CREATE INDEX "idx_device_keywords_token_kind_position"
ON "device_keywords"("token", "kind", "position");

-- CreateTable
CREATE TABLE "fcm_receiver_credentials" (
    "id" TEXT NOT NULL DEFAULT 'safekorea_default',
    "fcm_token" TEXT NOT NULL,
    "credentials_json" JSONB NOT NULL,
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "fcm_receiver_credentials_pkey" PRIMARY KEY ("id")
);

-- CreateTable
CREATE TABLE "fcm_processed_messages" (
    "persistent_id" TEXT NOT NULL,
    "fcm_message_id" TEXT,
    "received_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "fcm_processed_messages_pkey" PRIMARY KEY ("persistent_id")
);

-- CreateIndex
CREATE INDEX "idx_fcm_processed_messages_received_at"
ON "fcm_processed_messages"("received_at");
