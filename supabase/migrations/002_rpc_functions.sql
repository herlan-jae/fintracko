-- ============================================================================
-- Migration 002: Atomic PostgreSQL RPC Functions (SECURITY INVOKER)
-- Fintracko — Personal Finance Tracker
-- ============================================================================

-- 1. record_transaction
-- Atomically records income, expense, or transfer (with Approach B auto-split fee).
CREATE OR REPLACE FUNCTION public.record_transaction(
  p_type public.transaction_type,
  p_amount NUMERIC,
  p_account_id UUID,
  p_target_account_id UUID DEFAULT NULL,
  p_category_id UUID DEFAULT NULL,
  p_fee_amount NUMERIC DEFAULT 0,
  p_transaction_date TIMESTAMPTZ DEFAULT NOW(),
  p_note TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_fee NUMERIC := COALESCE(p_fee_amount, 0);
  v_source_account RECORD;
  v_target_account RECORD;
  v_category RECORD;
  v_fee_cat_id UUID;
  v_tx_id UUID;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_type NOT IN ('income', 'expense', 'transfer') THEN
    RAISE EXCEPTION 'Invalid transaction type for record_transaction: %', p_type;
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Amount must be greater than zero';
  END IF;

  IF v_fee < 0 THEN
    RAISE EXCEPTION 'Fee amount cannot be negative';
  END IF;

  IF p_type IN ('income', 'expense') THEN
    IF v_fee > 0 THEN
      RAISE EXCEPTION 'Fee amount is only supported for transfer transactions';
    END IF;

    SELECT * INTO v_source_account
    FROM public.accounts
    WHERE id = p_account_id AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Account not found';
    END IF;

    IF p_category_id IS NOT NULL THEN
      SELECT * INTO v_category
      FROM public.categories
      WHERE id = p_category_id AND user_id = v_user_id;

      IF NOT FOUND THEN
        RAISE EXCEPTION 'Category not found';
      END IF;

      IF v_category.type::TEXT <> p_type::TEXT THEN
        RAISE EXCEPTION 'Category type (%) does not match transaction type (%)', v_category.type, p_type;
      END IF;
    END IF;

    INSERT INTO public.transactions (
      user_id,
      type,
      amount,
      account_id,
      category_id,
      transaction_date,
      note
    )
    VALUES (
      v_user_id,
      p_type,
      p_amount,
      p_account_id,
      p_category_id,
      COALESCE(p_transaction_date, NOW()),
      p_note
    )
    RETURNING id INTO v_tx_id;

    IF p_type = 'income' THEN
      UPDATE public.accounts
      SET current_balance = current_balance + p_amount, updated_at = NOW()
      WHERE id = p_account_id AND user_id = v_user_id;
    ELSE
      UPDATE public.accounts
      SET current_balance = current_balance - p_amount, updated_at = NOW()
      WHERE id = p_account_id AND user_id = v_user_id;
    END IF;

    RETURN v_tx_id;
  END IF;

  -- Transfer flow (Approach B: Auto-Split Fee)
  IF p_target_account_id IS NULL THEN
    RAISE EXCEPTION 'Target account is required for transfers';
  END IF;

  IF p_target_account_id = p_account_id THEN
    RAISE EXCEPTION 'Source and target accounts must be different';
  END IF;

  -- Lock both accounts in deterministic UUID order to avoid deadlocks
  PERFORM 1
  FROM public.accounts
  WHERE id IN (p_account_id, p_target_account_id)
    AND user_id = v_user_id
  ORDER BY id
  FOR UPDATE;

  SELECT * INTO v_source_account
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Source account not found';
  END IF;

  SELECT * INTO v_target_account
  FROM public.accounts
  WHERE id = p_target_account_id AND user_id = v_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Target account not found';
  END IF;

  INSERT INTO public.transactions (
    user_id,
    type,
    amount,
    account_id,
    target_account_id,
    transaction_date,
    note
  )
  VALUES (
    v_user_id,
    'transfer',
    p_amount,
    p_account_id,
    p_target_account_id,
    COALESCE(p_transaction_date, NOW()),
    p_note
  )
  RETURNING id INTO v_tx_id;

  UPDATE public.accounts
  SET current_balance = current_balance - (p_amount + v_fee), updated_at = NOW()
  WHERE id = p_account_id AND user_id = v_user_id;

  UPDATE public.accounts
  SET current_balance = current_balance + p_amount, updated_at = NOW()
  WHERE id = p_target_account_id AND user_id = v_user_id;

  IF v_fee > 0 THEN
    SELECT id INTO v_fee_cat_id
    FROM public.categories
    WHERE user_id = v_user_id
      AND name = 'Biaya Admin'
      AND type = 'expense'
    LIMIT 1;

    IF v_fee_cat_id IS NULL THEN
      INSERT INTO public.categories (user_id, name, type, is_system)
      VALUES (v_user_id, 'Biaya Admin', 'expense', TRUE)
      RETURNING id INTO v_fee_cat_id;
    END IF;

    INSERT INTO public.transactions (
      user_id,
      type,
      amount,
      account_id,
      category_id,
      parent_transaction_id,
      transaction_date,
      note
    )
    VALUES (
      v_user_id,
      'expense',
      v_fee,
      p_account_id,
      v_fee_cat_id,
      v_tx_id,
      COALESCE(p_transaction_date, NOW()),
      COALESCE(p_note, 'Biaya admin transfer')
    );
  END IF;

  RETURN v_tx_id;
END;
$$;

-- 2. create_debt
-- Atomically creates a payable or receivable, optionally logging a debt_open transaction
-- and updating the linked account balance when cash is involved.
CREATE OR REPLACE FUNCTION public.create_debt(
  p_person_name TEXT,
  p_type public.debt_type,
  p_total_amount NUMERIC,
  p_account_id UUID DEFAULT NULL,
  p_due_date DATE DEFAULT NULL,
  p_transaction_date TIMESTAMPTZ DEFAULT NOW(),
  p_note TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_account RECORD;
  v_debt_id UUID;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_person_name IS NULL OR char_length(trim(p_person_name)) = 0 THEN
    RAISE EXCEPTION 'Person name is required';
  END IF;

  IF p_total_amount IS NULL OR p_total_amount <= 0 THEN
    RAISE EXCEPTION 'Total amount must be greater than zero';
  END IF;

  IF p_account_id IS NOT NULL THEN
    SELECT * INTO v_account
    FROM public.accounts
    WHERE id = p_account_id AND user_id = v_user_id
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Account not found';
    END IF;
  END IF;

  INSERT INTO public.debts (
    user_id,
    person_name,
    type,
    total_amount,
    remaining_amount,
    due_date,
    status,
    note
  )
  VALUES (
    v_user_id,
    trim(p_person_name),
    p_type,
    p_total_amount,
    p_total_amount,
    p_due_date,
    'open',
    p_note
  )
  RETURNING id INTO v_debt_id;

  IF p_account_id IS NOT NULL THEN
    INSERT INTO public.transactions (
      user_id,
      type,
      amount,
      account_id,
      debt_id,
      transaction_date,
      note
    )
    VALUES (
      v_user_id,
      'debt_open',
      p_total_amount,
      p_account_id,
      v_debt_id,
      COALESCE(p_transaction_date, NOW()),
      p_note
    );

    IF p_type = 'payable' THEN
      UPDATE public.accounts
      SET current_balance = current_balance + p_total_amount, updated_at = NOW()
      WHERE id = p_account_id AND user_id = v_user_id;
    ELSE
      UPDATE public.accounts
      SET current_balance = current_balance - p_total_amount, updated_at = NOW()
      WHERE id = p_account_id AND user_id = v_user_id;
    END IF;
  END IF;

  RETURN v_debt_id;
END;
$$;

-- 3. settle_debt
-- Atomically records a partial or full debt settlement, updates remaining_amount & status,
-- and adjusts the selected account balance.
CREATE OR REPLACE FUNCTION public.settle_debt(
  p_debt_id UUID,
  p_amount NUMERIC,
  p_account_id UUID,
  p_transaction_date TIMESTAMPTZ DEFAULT NOW(),
  p_note TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_user_id UUID := auth.uid();
  v_debt RECORD;
  v_account RECORD;
  v_new_remaining NUMERIC;
  v_new_status public.debt_status;
  v_tx_id UUID;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;

  IF p_amount IS NULL OR p_amount <= 0 THEN
    RAISE EXCEPTION 'Settlement amount must be greater than zero';
  END IF;

  SELECT * INTO v_debt
  FROM public.debts
  WHERE id = p_debt_id AND user_id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Debt record not found';
  END IF;

  IF v_debt.status = 'paid' OR v_debt.remaining_amount <= 0 THEN
    RAISE EXCEPTION 'Debt is already fully paid';
  END IF;

  IF p_amount > v_debt.remaining_amount THEN
    RAISE EXCEPTION 'Settlement amount (%) exceeds remaining debt (%)', p_amount, v_debt.remaining_amount;
  END IF;

  SELECT * INTO v_account
  FROM public.accounts
  WHERE id = p_account_id AND user_id = v_user_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found';
  END IF;

  v_new_remaining := v_debt.remaining_amount - p_amount;
  v_new_status := CASE
    WHEN v_new_remaining = 0 THEN 'paid'::public.debt_status
    ELSE 'open'::public.debt_status
  END;

  UPDATE public.debts
  SET
    remaining_amount = v_new_remaining,
    status = v_new_status,
    updated_at = NOW()
  WHERE id = v_debt.id AND user_id = v_user_id;

  INSERT INTO public.transactions (
    user_id,
    type,
    amount,
    account_id,
    debt_id,
    transaction_date,
    note
  )
  VALUES (
    v_user_id,
    'debt_settlement',
    p_amount,
    p_account_id,
    v_debt.id,
    COALESCE(p_transaction_date, NOW()),
    p_note
  )
  RETURNING id INTO v_tx_id;

  IF v_debt.type = 'payable' THEN
    UPDATE public.accounts
    SET current_balance = current_balance - p_amount, updated_at = NOW()
    WHERE id = p_account_id AND user_id = v_user_id;
  ELSE
    UPDATE public.accounts
    SET current_balance = current_balance + p_amount, updated_at = NOW()
    WHERE id = p_account_id AND user_id = v_user_id;
  END IF;

  RETURN v_tx_id;
END;
$$;

-- 4. delete_transaction
-- Atomically reverses all balance and debt impacts before deleting the transaction.
CREATE OR REPLACE FUNCTION public.delete_transaction(
  p_transaction_id UUID
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_tx RECORD;
  v_debt RECORD;
  v_child_fee NUMERIC := 0;
  v_settlement_count INTEGER := 0;
BEGIN
  SELECT * INTO v_tx
  FROM public.transactions
  WHERE id = p_transaction_id AND user_id = auth.uid()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Transaction not found';
  END IF;

  IF v_tx.type = 'income' THEN
    UPDATE public.accounts
    SET current_balance = current_balance - v_tx.amount, updated_at = NOW()
    WHERE id = v_tx.account_id AND user_id = auth.uid();

  ELSIF v_tx.type = 'expense' THEN
    UPDATE public.accounts
    SET current_balance = current_balance + v_tx.amount, updated_at = NOW()
    WHERE id = v_tx.account_id AND user_id = auth.uid();

  ELSIF v_tx.type = 'transfer' THEN
    SELECT COALESCE(SUM(amount), 0) INTO v_child_fee
    FROM public.transactions
    WHERE parent_transaction_id = v_tx.id AND user_id = auth.uid();

    UPDATE public.accounts
    SET current_balance = current_balance + v_tx.amount + v_child_fee, updated_at = NOW()
    WHERE id = v_tx.account_id AND user_id = auth.uid();

    UPDATE public.accounts
    SET current_balance = current_balance - v_tx.amount, updated_at = NOW()
    WHERE id = v_tx.target_account_id AND user_id = auth.uid();

  ELSIF v_tx.type = 'debt_settlement' THEN
    SELECT * INTO v_debt
    FROM public.debts
    WHERE id = v_tx.debt_id AND user_id = auth.uid()
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Associated debt record not found';
    END IF;

    UPDATE public.debts
    SET
      remaining_amount = LEAST(total_amount, remaining_amount + v_tx.amount),
      status = 'open'::public.debt_status,
      updated_at = NOW()
    WHERE id = v_debt.id;

    IF v_debt.type = 'payable' THEN
      UPDATE public.accounts
      SET current_balance = current_balance + v_tx.amount, updated_at = NOW()
      WHERE id = v_tx.account_id AND user_id = auth.uid();
    ELSE
      UPDATE public.accounts
      SET current_balance = current_balance - v_tx.amount, updated_at = NOW()
      WHERE id = v_tx.account_id AND user_id = auth.uid();
    END IF;

  ELSIF v_tx.type = 'debt_open' THEN
    SELECT * INTO v_debt
    FROM public.debts
    WHERE id = v_tx.debt_id AND user_id = auth.uid()
    FOR UPDATE;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Associated debt record not found';
    END IF;

    SELECT COUNT(*) INTO v_settlement_count
    FROM public.transactions
    WHERE debt_id = v_debt.id
      AND type = 'debt_settlement'
      AND user_id = auth.uid();

    IF v_settlement_count > 0 THEN
      RAISE EXCEPTION 'Delete all settlement transactions before deleting this debt opening record';
    END IF;

    IF v_debt.type = 'payable' THEN
      UPDATE public.accounts
      SET current_balance = current_balance - v_tx.amount, updated_at = NOW()
      WHERE id = v_tx.account_id AND user_id = auth.uid();
    ELSE
      UPDATE public.accounts
      SET current_balance = current_balance + v_tx.amount, updated_at = NOW()
      WHERE id = v_tx.account_id AND user_id = auth.uid();
    END IF;

    DELETE FROM public.transactions
    WHERE id = v_tx.id AND user_id = auth.uid();

    DELETE FROM public.debts
    WHERE id = v_debt.id AND user_id = auth.uid();

    RETURN;
  END IF;

  DELETE FROM public.transactions
  WHERE id = v_tx.id AND user_id = auth.uid();
END;
$$;

-- 5. reconcile_account
-- Locks target account, computes delta against real-world balance, logs adjustment
-- transaction under system category 'Penyesuaian Saldo', and updates current_balance.
CREATE OR REPLACE FUNCTION public.reconcile_account(
  p_account_id UUID,
  p_actual_balance NUMERIC,
  p_transaction_date TIMESTAMPTZ DEFAULT NOW(),
  p_note TEXT DEFAULT 'Penyesuaian saldo (Rekonsiliasi)'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_account RECORD;
  v_delta NUMERIC;
  v_tx_type public.transaction_type;
  v_cat_type public.category_type;
  v_cat_id UUID;
  v_tx_id UUID;
BEGIN
  SELECT * INTO v_account
  FROM public.accounts
  WHERE id = p_account_id AND user_id = auth.uid()
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Account not found';
  END IF;

  v_delta := p_actual_balance - v_account.current_balance;

  IF v_delta = 0 THEN
    RETURN NULL;
  END IF;

  IF v_delta > 0 THEN
    v_tx_type := 'income';
    v_cat_type := 'income';
  ELSE
    v_tx_type := 'expense';
    v_cat_type := 'expense';
  END IF;

  SELECT id INTO v_cat_id
  FROM public.categories
  WHERE user_id = auth.uid()
    AND name = 'Penyesuaian Saldo'
    AND type = v_cat_type
  LIMIT 1;

  IF v_cat_id IS NULL THEN
    INSERT INTO public.categories (user_id, name, type, is_system)
    VALUES (auth.uid(), 'Penyesuaian Saldo', v_cat_type, TRUE)
    RETURNING id INTO v_cat_id;
  END IF;

  INSERT INTO public.transactions (
    user_id, type, amount, account_id, category_id, transaction_date, note
  )
  VALUES (
    auth.uid(),
    v_tx_type,
    ABS(v_delta),
    p_account_id,
    v_cat_id,
    p_transaction_date,
    p_note
  )
  RETURNING id INTO v_tx_id;

  UPDATE public.accounts
  SET current_balance = p_actual_balance, updated_at = NOW()
  WHERE id = p_account_id AND user_id = auth.uid();

  RETURN v_tx_id;
END;
$$;
