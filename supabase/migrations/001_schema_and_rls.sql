-- ============================================================================
-- Migration 001: Core Schema, Indexes & Row Level Security (RLS)
-- Fintracko — Personal Finance Tracker
-- ============================================================================

-- 1. Enum Types (idempotent)
DO $$
BEGIN
  CREATE TYPE public.account_type AS ENUM ('bank', 'ewallet', 'cash', 'pos');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  CREATE TYPE public.category_type AS ENUM ('income', 'expense');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  CREATE TYPE public.debt_type AS ENUM ('payable', 'receivable');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  CREATE TYPE public.debt_status AS ENUM ('open', 'paid');
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
  CREATE TYPE public.transaction_type AS ENUM (
    'income',
    'expense',
    'transfer',
    'debt_open',
    'debt_settlement'
  );
EXCEPTION
  WHEN duplicate_object THEN NULL;
END $$;

-- 2. Core Tables

CREATE TABLE IF NOT EXISTS public.accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  type public.account_type NOT NULL,
  initial_balance NUMERIC(15, 2) NOT NULL DEFAULT 0,
  current_balance NUMERIC(15, 2) NOT NULL DEFAULT 0,
  is_archived BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.categories (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL CHECK (char_length(trim(name)) > 0),
  type public.category_type NOT NULL,
  icon TEXT,
  color TEXT,
  is_system BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.debts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  person_name TEXT NOT NULL CHECK (char_length(trim(person_name)) > 0),
  type public.debt_type NOT NULL,
  total_amount NUMERIC(15, 2) NOT NULL CHECK (total_amount > 0),
  remaining_amount NUMERIC(15, 2) NOT NULL CHECK (remaining_amount >= 0 AND remaining_amount <= total_amount),
  due_date DATE,
  status public.debt_status NOT NULL DEFAULT 'open',
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  type public.transaction_type NOT NULL,
  amount NUMERIC(15, 2) NOT NULL CHECK (amount > 0),
  account_id UUID NOT NULL REFERENCES public.accounts(id) ON DELETE RESTRICT,
  target_account_id UUID REFERENCES public.accounts(id) ON DELETE RESTRICT,
  category_id UUID REFERENCES public.categories(id) ON DELETE SET NULL,
  debt_id UUID REFERENCES public.debts(id) ON DELETE SET NULL,
  parent_transaction_id UUID REFERENCES public.transactions(id) ON DELETE CASCADE,
  transaction_date TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT chk_transfer_distinct_accounts CHECK (
    type <> 'transfer'
    OR (target_account_id IS NOT NULL AND target_account_id <> account_id)
  )
);

-- 3. Indexes

CREATE INDEX IF NOT EXISTS idx_accounts_user_id
  ON public.accounts (user_id);

CREATE INDEX IF NOT EXISTS idx_accounts_user_archived
  ON public.accounts (user_id, is_archived);

CREATE INDEX IF NOT EXISTS idx_categories_user_type
  ON public.categories (user_id, type);

CREATE INDEX IF NOT EXISTS idx_debts_user_status_type
  ON public.debts (user_id, status, type);

CREATE INDEX IF NOT EXISTS idx_transactions_user_date
  ON public.transactions (user_id, transaction_date DESC);

CREATE INDEX IF NOT EXISTS idx_transactions_user_type_date
  ON public.transactions (user_id, type, transaction_date DESC);

CREATE INDEX IF NOT EXISTS idx_transactions_account_id
  ON public.transactions (account_id);

CREATE INDEX IF NOT EXISTS idx_transactions_target_account_id
  ON public.transactions (target_account_id)
  WHERE target_account_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_category_id
  ON public.transactions (category_id)
  WHERE category_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_debt_id
  ON public.transactions (debt_id)
  WHERE debt_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_transactions_parent_id
  ON public.transactions (parent_transaction_id)
  WHERE parent_transaction_id IS NOT NULL;

-- 4. Row Level Security (RLS)

ALTER TABLE public.accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.debts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transactions ENABLE ROW LEVEL SECURITY;

-- accounts policies
DROP POLICY IF EXISTS accounts_select_own ON public.accounts;
CREATE POLICY accounts_select_own ON public.accounts
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS accounts_insert_own ON public.accounts;
CREATE POLICY accounts_insert_own ON public.accounts
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS accounts_update_own ON public.accounts;
CREATE POLICY accounts_update_own ON public.accounts
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS accounts_delete_own ON public.accounts;
CREATE POLICY accounts_delete_own ON public.accounts
  FOR DELETE USING (auth.uid() = user_id);

-- categories policies
DROP POLICY IF EXISTS categories_select_own ON public.categories;
CREATE POLICY categories_select_own ON public.categories
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS categories_insert_own ON public.categories;
CREATE POLICY categories_insert_own ON public.categories
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS categories_update_own ON public.categories;
CREATE POLICY categories_update_own ON public.categories
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS categories_delete_own ON public.categories;
CREATE POLICY categories_delete_own ON public.categories
  FOR DELETE USING (auth.uid() = user_id);

-- debts policies
DROP POLICY IF EXISTS debts_select_own ON public.debts;
CREATE POLICY debts_select_own ON public.debts
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS debts_insert_own ON public.debts;
CREATE POLICY debts_insert_own ON public.debts
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS debts_update_own ON public.debts;
CREATE POLICY debts_update_own ON public.debts
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS debts_delete_own ON public.debts;
CREATE POLICY debts_delete_own ON public.debts
  FOR DELETE USING (auth.uid() = user_id);

-- transactions policies
DROP POLICY IF EXISTS transactions_select_own ON public.transactions;
CREATE POLICY transactions_select_own ON public.transactions
  FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS transactions_insert_own ON public.transactions;
CREATE POLICY transactions_insert_own ON public.transactions
  FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS transactions_update_own ON public.transactions;
CREATE POLICY transactions_update_own ON public.transactions
  FOR UPDATE USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS transactions_delete_own ON public.transactions;
CREATE POLICY transactions_delete_own ON public.transactions
  FOR DELETE USING (auth.uid() = user_id);
