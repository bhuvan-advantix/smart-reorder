-- Enable UUID generation extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- =========================
-- Products Master Table
-- =========================
CREATE TABLE IF NOT EXISTS products (
  sku TEXT PRIMARY KEY,                              -- unique product identifier
  name TEXT NOT NULL,                                -- product name
  lead_time_days INT NOT NULL DEFAULT 7,             -- supplier lead time in days
  reorder_point_days INT NOT NULL DEFAULT 5,         -- threshold (days left) to trigger reorder
  target_stock_days INT NOT NULL DEFAULT 30,         -- target stock coverage in days
  safety_stock INT NOT NULL DEFAULT 0,               -- safety buffer
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =========================
-- Inventory Table
-- =========================
CREATE TABLE IF NOT EXISTS inventory (
  sku TEXT PRIMARY KEY REFERENCES products(sku) ON DELETE CASCADE,
  on_hand NUMERIC NOT NULL DEFAULT 0 CHECK (on_hand >= 0),
  last_counted_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =========================
-- Sales History Table
-- =========================
CREATE TABLE IF NOT EXISTS sales (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  sku TEXT NOT NULL REFERENCES products(sku) ON DELETE CASCADE,
  sold_at DATE NOT NULL,
  qty NUMERIC NOT NULL CHECK (qty >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Index for faster date & SKU queries
CREATE INDEX IF NOT EXISTS idx_sales_sku_sold_at ON sales(sku, sold_at);

-- =========================
-- Reorder Suggestions (per run)
-- =========================
CREATE TABLE IF NOT EXISTS reorder_suggestions (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  sku TEXT NOT NULL REFERENCES products(sku) ON DELETE CASCADE,
  recommended_qty INT NOT NULL DEFAULT 0 CHECK (recommended_qty >= 0),
  reason TEXT NOT NULL,
  avg_daily_sales NUMERIC DEFAULT 0,
  days_left NUMERIC DEFAULT 0,
  run_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  run_date DATE NOT NULL DEFAULT CURRENT_DATE   -- FIX: normal column instead of generated column
);

-- Add unique constraint for SKU + run_date (safe to re-run)
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint WHERE conname = 'unique_sku_date'
  ) THEN
    ALTER TABLE reorder_suggestions
    ADD CONSTRAINT unique_sku_date UNIQUE (sku, run_date);
  END IF;
END $$;

-- Create index for fast lookups
CREATE INDEX IF NOT EXISTS idx_reorder_suggestions_sku_date
ON reorder_suggestions (sku, run_date);

-- =========================
-- Workflow Runs / Logs
-- =========================
CREATE TABLE IF NOT EXISTS runs (
  id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
  run_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  status TEXT NOT NULL CHECK (status IN ('success','error')),
  stats JSONB,
  error TEXT
);
