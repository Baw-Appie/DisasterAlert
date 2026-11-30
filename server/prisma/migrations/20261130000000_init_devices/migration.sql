-- CreateSchema
CREATE SCHEMA IF NOT EXISTS "public";

-- CreateEnum
CREATE TYPE "apns_environment" AS ENUM ('sandbox', 'production');

-- CreateEnum
CREATE TYPE "alert_mode" AS ENUM ('normal', 'critical');

-- CreateEnum
CREATE TYPE "keyword_filter_mode" AS ENUM ('none', 'block', 'allow');

-- CreateTable
CREATE TABLE "devices" (
    "token" TEXT NOT NULL,
    "environment" "apns_environment" NOT NULL,
    "alert_mode" "alert_mode" NOT NULL,
    "sound_name" TEXT NOT NULL,
    "critical_volume" DOUBLE PRECISION,
    "keyword_filter_mode" "keyword_filter_mode" NOT NULL DEFAULT 'none',
    "created_at" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updated_at" TIMESTAMPTZ(3) NOT NULL,

    CONSTRAINT "devices_pkey" PRIMARY KEY ("token"),
    CONSTRAINT "devices_critical_volume_check" CHECK (
        ("alert_mode" = 'normal' AND "critical_volume" IS NULL) OR
        ("alert_mode" = 'critical' AND "critical_volume" >= 0 AND "critical_volume" <= 1)
    )
);

-- CreateTable
CREATE TABLE "device_regions" (
    "token" TEXT NOT NULL,
    "region_code" TEXT NOT NULL,

    CONSTRAINT "device_regions_pkey" PRIMARY KEY ("token","region_code")
);

-- CreateTable
CREATE TABLE "device_keywords" (
    "token" TEXT NOT NULL,
    "keyword" TEXT NOT NULL,
    "normalized_keyword" TEXT NOT NULL,
    "position" INTEGER NOT NULL DEFAULT 0,

    CONSTRAINT "device_keywords_pkey" PRIMARY KEY ("token","normalized_keyword")
);

-- CreateIndex
CREATE INDEX "idx_device_regions_region_code" ON "device_regions"("region_code");

-- CreateIndex
CREATE INDEX "idx_device_keywords_token_position" ON "device_keywords"("token", "position");

-- AddForeignKey
ALTER TABLE "device_regions" ADD CONSTRAINT "device_regions_token_fkey" FOREIGN KEY ("token") REFERENCES "devices"("token") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "device_keywords" ADD CONSTRAINT "device_keywords_token_fkey" FOREIGN KEY ("token") REFERENCES "devices"("token") ON DELETE CASCADE ON UPDATE CASCADE;
