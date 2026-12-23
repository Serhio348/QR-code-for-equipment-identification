-- ============================================================
-- Equipment DB — базовая схема (замена Google Sheets)
-- ============================================================

BEGIN;

-- Типы и статусы оборудования — как в текущем API
CREATE TYPE equipment_type AS ENUM (
  'filter', 'pump', 'tank', 'valve', 'electrical',
  'ventilation', 'plumbing', 'energy_source', 'industrial', 'other'
);

CREATE TYPE equipment_status AS ENUM ('active', 'inactive', 'archived');

CREATE TYPE maintenance_status AS ENUM ('completed', 'planned');

-- ── Оборудование ────────────────────────────────────────────
CREATE TABLE equipment (
  id                     TEXT PRIMARY KEY,                -- UUID, как в Sheets (TEXT для совместимости)
  name                   TEXT NOT NULL,
  type                   equipment_type NOT NULL,
  specs                  JSONB NOT NULL DEFAULT '{}'::jsonb,
  google_drive_url       TEXT,                            -- старая ссылка (историческая)
  files_folder           TEXT,                            -- префикс в MinIO вместо Drive
  qr_code_url            TEXT,
  commissioning_date     DATE,
  last_maintenance_date  DATE,
  status                 equipment_status NOT NULL DEFAULT 'active',
  created_at             TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at             TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_equipment_type    ON equipment(type);
CREATE INDEX idx_equipment_status  ON equipment(status);
CREATE INDEX idx_equipment_specs   ON equipment USING GIN (specs);

-- ── Журнал обслуживания ─────────────────────────────────────
CREATE TABLE maintenance_entries (
  id               TEXT PRIMARY KEY,
  equipment_id     TEXT NOT NULL REFERENCES equipment(id) ON DELETE CASCADE,
  maintenance_date DATE NOT NULL,
  work_type        TEXT NOT NULL,
  description      TEXT,
  performed_by     TEXT,
  status           maintenance_status NOT NULL DEFAULT 'completed',
  files            JSONB NOT NULL DEFAULT '[]'::jsonb,  -- [{id,name,key(в MinIO)}]
  created_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at       TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_maintenance_equipment ON maintenance_entries(equipment_id);
CREATE INDEX idx_maintenance_date      ON maintenance_entries(maintenance_date DESC);

-- ── Файлы оборудования (метаданные, сами файлы в MinIO) ─────
CREATE TABLE equipment_files (
  id            TEXT PRIMARY KEY,
  equipment_id  TEXT NOT NULL REFERENCES equipment(id) ON DELETE CASCADE,
  name          TEXT NOT NULL,
  storage_key   TEXT NOT NULL,             -- ключ объекта в бакете equipment-files
  content_type  TEXT,
  size_bytes    BIGINT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX idx_files_equipment ON equipment_files(equipment_id);

-- Триггер updated_at
CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger AS $$
BEGIN
  NEW.updated_at := now();
  RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER trg_equipment_updated    BEFORE UPDATE ON equipment
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();
CREATE TRIGGER trg_maintenance_updated  BEFORE UPDATE ON maintenance_entries
  FOR EACH ROW EXECUTE FUNCTION set_updated_at();

COMMIT;
