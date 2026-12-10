<script setup lang="ts">
import {
  Calendar,
  CheckCircle2,
  HandCoins,
  History,
  Loader2,
  Plus,
  Trash2,
  Wallet,
} from 'lucide-vue-next'
import type { Account, Database, Debt, DebtStatus, DebtType, Transaction } from '~/types/database.types'

interface DebtHistoryTx extends Transaction {
  account: Pick<Account, 'id' | 'name' | 'type'> | null
}

const supabase = useSupabaseClient<Database>()
const toast = useToast()
const {
  formatCurrency,
  formatDate,
  formatDateTime,
  formatNumberInput,
  parseNumberInput,
  toLocalDateTimeInput,
  isDateOverdue,
  getAccountTypeLabel,
} = useFormatters()
const { dataVersion, notifyDataChanged } = useFinanceState()

const debts = ref<Debt[]>([])
const activeAccounts = ref<Account[]>([])
const isLoading = ref(true)
const activeTypeTab = ref<DebtType>('payable')
const activeStatusFilter = ref<DebtStatus>('open')

// Debt Detail & Payment History Modal
const detailDebt = ref<Debt | null>(null)
const detailHistory = ref<DebtHistoryTx[]>([])
const isLoadingHistory = ref(false)

// Create Debt Modal
const isCreateModalOpen = ref(false)
const createType = ref<DebtType>('payable')
const createPersonName = ref('')
const createAmountDisplay = ref('')
const createDueDate = ref('')
const createNote = ref('')
const createInvolveAccount = ref(true)
const createAccountId = ref('')
const isCreating = ref(false)
const createError = ref<string | null>(null)

// Settle Debt Modal
const settleTarget = ref<Debt | null>(null)
const settleAmountDisplay = ref('')
const settleAccountId = ref('')
const settleDate = ref('')
const settleNote = ref('')
const isSettling = ref(false)
const settleError = ref<string | null>(null)

// Delete history transaction confirmation
const deleteTxTarget = ref<DebtHistoryTx | null>(null)
const isDeletingTx = ref(false)

const totalOpenPayables = computed(() =>
  debts.value
    .filter(d => d.type === 'payable' && d.status === 'open')
    .reduce((sum, d) => sum + Number(d.remaining_amount || 0), 0),
)

const totalOpenReceivables = computed(() =>
  debts.value
    .filter(d => d.type === 'receivable' && d.status === 'open')
    .reduce((sum, d) => sum + Number(d.remaining_amount || 0), 0),
)

const filteredDebts = computed(() =>
  debts.value.filter(
    d => d.type === activeTypeTab.value && d.status === activeStatusFilter.value,
  ),
)

function getPaidPercentage(debt: Debt): number {
  const total = Number(debt.total_amount || 0)
  const remaining = Number(debt.remaining_amount || 0)
  if (total <= 0) {
    return 0
  }
  const paid = Math.max(0, total - remaining)
  return Math.min(100, Math.round((paid / total) * 100))
}

async function fetchDebtsAndAccounts() {
  isLoading.value = true
  try {
    const [debtsRes, accountsRes] = await Promise.all([
      supabase
        .from('debts')
        .select('*')
        .order('status', { ascending: true })
        .order('due_date', { ascending: true, nullsFirst: false })
        .order('created_at', { ascending: false }),
      supabase
        .from('accounts')
        .select('*')
        .eq('is_archived', false)
        .order('created_at', { ascending: true }),
    ])

    if (debtsRes.error) {
      throw debtsRes.error
    }
    if (accountsRes.error) {
      throw accountsRes.error
    }

    debts.value = debtsRes.data ?? []
    activeAccounts.value = accountsRes.data ?? []

    if (detailDebt.value) {
      const updated = debts.value.find(d => d.id === detailDebt.value?.id) ?? null
      detailDebt.value = updated
    }
  }
  catch {
    toast.error('Gagal memuat catatan hutang & piutang.')
  }
  finally {
    isLoading.value = false
  }
}

async function fetchDebtHistory(debtId: string) {
  isLoadingHistory.value = true
  try {
    const { data, error } = await supabase
      .from('transactions')
      .select(`
        *,
        account:accounts!transactions_account_id_fkey(id, name, type)
      `)
      .eq('debt_id', debtId)
      .order('transaction_date', { ascending: false })
      .order('created_at', { ascending: false })

    if (error) {
      throw error
    }

    detailHistory.value = (data ?? []) as DebtHistoryTx[]
  }
  catch {
    toast.error('Gagal memuat riwayat pembayaran.')
  }
  finally {
    isLoadingHistory.value = false
  }
}

async function openDetailModal(debt: Debt) {
  detailDebt.value = debt
  detailHistory.value = []
  await fetchDebtHistory(debt.id)
}

function openCreateModal() {
  createType.value = activeTypeTab.value
  createPersonName.value = ''
  createAmountDisplay.value = ''
  createDueDate.value = ''
  createNote.value = ''
  createInvolveAccount.value = activeAccounts.value.length > 0
  createAccountId.value = activeAccounts.value[0]?.id ?? ''
  createError.value = null
  isCreateModalOpen.value = true
}

function closeCreateModal() {
  if (isCreating.value) {
    return
  }
  isCreateModalOpen.value = false
}

function handleCreateAmountInput(event: Event) {
  const target = event.target as HTMLInputElement
  createAmountDisplay.value = formatNumberInput(target.value)
}

async function handleCreateDebt() {
  createError.value = null
  const trimmedPerson = createPersonName.value.trim()
  const numericAmount = parseNumberInput(createAmountDisplay.value)

  if (!trimmedPerson) {
    createError.value = 'Nama orang wajib diisi.'
    return
  }

  if (numericAmount <= 0) {
    createError.value = 'Nominal harus lebih dari Rp 0.'
    return
  }

  if (createInvolveAccount.value && !createAccountId.value) {
    createError.value = 'Pilih akun kas atau matikan opsi "Libatkan Saldo Akun?".'
    return
  }

  isCreating.value = true
  try {
    const { error } = await supabase.rpc('create_debt', {
      p_person_name: trimmedPerson,
      p_type: createType.value,
      p_total_amount: numericAmount,
      p_account_id: createInvolveAccount.value ? createAccountId.value : null,
      p_due_date: createDueDate.value || null,
      p_note: createNote.value.trim() || null,
    })

    if (error) {
      createError.value = error.message || 'Gagal mencatat hutang/piutang.'
      return
    }

    activeTypeTab.value = createType.value
    activeStatusFilter.value = 'open'
    isCreateModalOpen.value = false
    toast.success(
      createType.value === 'payable'
        ? `Hutang ke ${trimmedPerson} (${formatCurrency(numericAmount)}) dicatat!`
        : `Piutang dari ${trimmedPerson} (${formatCurrency(numericAmount)}) dicatat!`,
    )
    notifyDataChanged()
    await fetchDebtsAndAccounts()
  }
  catch {
    createError.value = 'Terjadi kesalahan saat menyimpan data.'
  }
  finally {
    isCreating.value = false
  }
}

function openSettleModal(debt: Debt) {
  settleTarget.value = debt
  settleAmountDisplay.value = ''
  settleAccountId.value = activeAccounts.value[0]?.id ?? ''
  settleDate.value = toLocalDateTimeInput(new Date())
  settleNote.value = ''
  settleError.value = null
}

function closeSettleModal() {
  if (isSettling.value) {
    return
  }
  settleTarget.value = null
}

function handleSettleAmountInput(event: Event) {
  const target = event.target as HTMLInputElement
  settleAmountDisplay.value = formatNumberInput(target.value)
}

function fillFullSettlement() {
  if (!settleTarget.value) {
    return
  }
  settleAmountDisplay.value = formatNumberInput(String(Math.round(Number(settleTarget.value.remaining_amount))))
}

async function handleSettleDebt() {
  if (!settleTarget.value) {
    return
  }
  settleError.value = null

  const numericAmount = parseNumberInput(settleAmountDisplay.value)
  const remaining = Number(settleTarget.value.remaining_amount)

  if (numericAmount <= 0) {
    settleError.value = 'Masukkan nominal pembayaran lebih dari Rp 0.'
    return
  }

  if (numericAmount > remaining) {
    settleError.value = `Nominal melebihi sisa (${formatCurrency(remaining)}).`
    return
  }

  if (!settleAccountId.value) {
    settleError.value = 'Pilih akun kas terlebih dahulu.'
    return
  }

  isSettling.value = true
  const targetDebt = settleTarget.value
  try {
    const isoDate = settleDate.value
      ? new Date(settleDate.value).toISOString()
      : new Date().toISOString()

    const { error } = await supabase.rpc('settle_debt', {
      p_debt_id: targetDebt.id,
      p_amount: numericAmount,
      p_account_id: settleAccountId.value,
      p_transaction_date: isoDate,
      p_note: settleNote.value.trim() || null,
    })

    if (error) {
      settleError.value = error.message || 'Gagal mencatat pembayaran.'
      return
    }

    const isPaidOff = numericAmount === remaining
    toast.success(
      isPaidOff
        ? `${targetDebt.type === 'payable' ? 'Hutang' : 'Piutang'} dengan ${targetDebt.person_name} lunas!`
        : `Pembayaran ${formatCurrency(numericAmount)} berhasil dicatat.`,
    )
    settleTarget.value = null
    notifyDataChanged()
    await fetchDebtsAndAccounts()
    if (detailDebt.value?.id === targetDebt.id) {
      await fetchDebtHistory(targetDebt.id)
    }
  }
  catch {
    settleError.value = 'Terjadi kesalahan saat menyimpan pembayaran.'
  }
  finally {
    isSettling.value = false
  }
}

function promptDeleteHistoryTx(tx: DebtHistoryTx) {
  deleteTxTarget.value = tx
}

async function confirmDeleteHistoryTx() {
  if (!deleteTxTarget.value) {
    return
  }
  isDeletingTx.value = true
  const target = deleteTxTarget.value
  const debtId = target.debt_id

  try {
    const { error } = await supabase.rpc('delete_transaction', {
      p_transaction_id: target.id,
    })

    if (error) {
      const msg = error.message?.includes('settlement transactions')
        ? 'Hapus semua cicilan/pelunasan dulu sebelum menghapus catatan awal hutang ini.'
        : error.message || 'Gagal menghapus transaksi.'
      toast.error(msg)
      return
    }

    toast.success('Transaksi dihapus dan saldo/sisa hutang dikembalikan.')
    deleteTxTarget.value = null
    notifyDataChanged()
    await fetchDebtsAndAccounts()

    if (target.type === 'debt_open') {
      detailDebt.value = null
      detailHistory.value = []
    }
    else if (debtId && detailDebt.value?.id === debtId) {
      await fetchDebtHistory(debtId)
    }
  }
  catch {
    toast.error('Gagal menghapus transaksi. Coba lagi ya.')
  }
  finally {
    isDeletingTx.value = false
  }
}

watch(dataVersion, async () => {
  await fetchDebtsAndAccounts()
  if (detailDebt.value) {
    await fetchDebtHistory(detailDebt.value.id)
  }
})

onMounted(() => {
  fetchDebtsAndAccounts()
})
</script>

<template>
  <section class="space-y-3.5">
    <!-- Compact Header -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-display text-xl font-extrabold tracking-tight text-[#18181B]">
          Hutang &amp; Piutang
        </h1>
        <p class="text-xs text-zinc-600">
          Pantau pinjaman, jatuh tempo, dan cicilanmu.
        </p>
      </div>

      <button
        type="button"
        aria-label="Catat hutang atau piutang baru"
        class="nb-icon-btn h-9 w-9 shrink-0 bg-[#A6F48C] text-[#18181B]"
        @click="openCreateModal"
      >
        <Plus class="h-4 w-4" :stroke-width="2.75" />
      </button>
    </div>

    <!-- Top Summary Cards -->
    <div class="grid grid-cols-2 gap-2.5">
      <div class="nb-card bg-[#FF7A59] p-3">
        <p class="text-[10px] font-bold uppercase tracking-wide text-[#18181B]/75">
          Total Hutang Aktif
        </p>
        <div v-if="isLoading" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
          {{ formatCurrency(totalOpenPayables) }}
        </p>
      </div>

      <div class="nb-card bg-[#A6F48C] p-3">
        <p class="text-[10px] font-bold uppercase tracking-wide text-[#18181B]/75">
          Total Piutang Aktif
        </p>
        <div v-if="isLoading" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
          {{ formatCurrency(totalOpenReceivables) }}
        </p>
      </div>
    </div>

    <!-- Primary Segmented Tabs -->
    <div class="grid grid-cols-2 gap-2">
      <button
        type="button"
        class="nb-pill px-2.5 py-2 text-[11px]"
        :class="
          activeTypeTab === 'payable'
            ? 'bg-[#FF7A59] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
            : 'bg-white text-[#18181B] hover:bg-zinc-50'
        "
        @click="activeTypeTab = 'payable'"
      >
        Hutang (Aku Pinjam)
      </button>
      <button
        type="button"
        class="nb-pill px-2.5 py-2 text-[11px]"
        :class="
          activeTypeTab === 'receivable'
            ? 'bg-[#A6F48C] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
            : 'bg-white text-[#18181B] hover:bg-zinc-50'
        "
        @click="activeTypeTab = 'receivable'"
      >
        Piutang (Aku Pinjamkan)
      </button>
    </div>

    <!-- Status Filter + Quick Add -->
    <div class="flex items-center justify-between gap-2">
      <div class="flex items-center gap-1.5">
        <button
          type="button"
          class="nb-pill px-3 py-1 text-[11px]"
          :class="
            activeStatusFilter === 'open'
              ? 'bg-[#FFF07C] font-bold text-[#18181B]'
              : 'bg-white text-[#18181B] hover:bg-zinc-50'
          "
          @click="activeStatusFilter = 'open'"
        >
          Belum Lunas
        </button>
        <button
          type="button"
          class="nb-pill px-3 py-1 text-[11px]"
          :class="
            activeStatusFilter === 'paid'
              ? 'bg-[#FFF07C] font-bold text-[#18181B]'
              : 'bg-white text-[#18181B] hover:bg-zinc-50'
          "
          @click="activeStatusFilter = 'paid'"
        >
          Lunas
        </button>
      </div>

      <button
        type="button"
        class="nb-pill bg-[#18181B] px-3 py-1 text-[11px] font-bold text-white hover:bg-[#27272A]"
        @click="openCreateModal"
      >
        <Plus class="h-3 w-3" />
        <span>Catat Baru</span>
      </button>
    </div>

    <!-- Loading Skeletons -->
    <div v-if="isLoading" class="space-y-2.5">
      <div
        v-for="n in 3"
        :key="n"
        class="nb-card space-y-2.5 p-3.5"
      >
        <div class="flex items-center justify-between">
          <div class="h-4 w-28 animate-pulse rounded bg-zinc-200" />
          <div class="h-4 w-20 animate-pulse rounded bg-zinc-200" />
        </div>
        <div class="h-3 w-full animate-pulse rounded-full bg-zinc-100" />
      </div>
    </div>

    <!-- Empty State -->
    <div
      v-else-if="filteredDebts.length === 0"
      class="nb-card bg-white p-5 text-center"
    >
      <div
        class="mx-auto flex h-11 w-11 items-center justify-center rounded-full border-2 border-[#18181B]"
        :class="activeTypeTab === 'payable' ? 'bg-[#FF7A59]' : 'bg-[#A6F48C]'"
      >
        <HandCoins class="h-5 w-5 text-[#18181B]" :stroke-width="2.25" />
      </div>
      <h2 class="mt-2.5 font-display text-sm font-bold text-[#18181B]">
        {{
          activeStatusFilter === 'open'
            ? activeTypeTab === 'payable'
              ? 'Tidak ada hutang aktif'
              : 'Tidak ada piutang aktif'
            : activeTypeTab === 'payable'
              ? 'Belum ada hutang yang lunas'
              : 'Belum ada piutang yang lunas'
        }}
      </h2>
      <p class="mt-1 text-xs text-zinc-600">
        {{
          activeStatusFilter === 'open'
            ? 'Semua bersih! Tekan "+ Catat Baru" untuk mencatat pinjaman baru.'
            : 'Riwayat yang sudah dibayar penuh akan muncul di sini.'
        }}
      </p>
    </div>

    <!-- Compact Debt Cards -->
    <div v-else class="space-y-2.5">
      <div
        v-for="debt in filteredDebts"
        :key="debt.id"
        class="nb-card p-3.5"
        :class="debt.type === 'payable' ? 'bg-[#FFB0F2]/30' : 'bg-[#A6F48C]/30'"
      >
        <div class="flex items-start justify-between gap-2.5">
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-1.5">
              <h3 class="truncate font-display text-sm font-extrabold text-[#18181B]">
                {{ debt.person_name }}
              </h3>
              <span
                v-if="debt.status === 'paid'"
                class="nb-pill bg-[#A6F48C] px-2 py-0.5 text-[9px] font-bold text-[#18181B]"
              >
                <CheckCircle2 class="h-2.5 w-2.5" />
                Lunas
              </span>
            </div>

            <div v-if="debt.due_date" class="mt-1">
              <span
                class="nb-pill px-2 py-0.5 text-[10px] font-bold text-[#18181B]"
                :class="
                  debt.status === 'open' && isDateOverdue(debt.due_date)
                    ? 'bg-[#FF7A59]'
                    : 'bg-[#FFF07C]'
                "
              >
                <Calendar class="h-2.5 w-2.5" />
                <span>
                  {{
                    debt.status === 'open' && isDateOverdue(debt.due_date)
                      ? `Lewat · ${formatDate(debt.due_date)}`
                      : `Tempo · ${formatDate(debt.due_date)}`
                  }}
                </span>
              </span>
            </div>
          </div>

          <div class="shrink-0 text-right">
            <p class="font-display text-sm font-extrabold text-[#18181B] tabular-nums">
              {{ formatCurrency(debt.remaining_amount) }}
            </p>
            <p class="text-[10px] font-medium text-zinc-600 tabular-nums">
              dari {{ formatCurrency(debt.total_amount) }}
            </p>
          </div>
        </div>

        <!-- Compact Progress Bar -->
        <div class="mt-2.5">
          <div class="h-3 w-full overflow-hidden rounded-full border-2 border-[#18181B] bg-white">
            <div
              class="h-full rounded-full transition-all duration-300"
              :class="debt.type === 'payable' ? 'bg-[#A88BF5]' : 'bg-[#A6F48C]'"
              :style="{ width: `${getPaidPercentage(debt)}%` }"
            />
          </div>
        </div>

        <p v-if="debt.note" class="mt-2 truncate text-[11px] font-medium text-zinc-600">
          {{ debt.note }}
        </p>

        <!-- Compact Action Row -->
        <div class="mt-2.5 flex items-center justify-between gap-2">
          <button
            type="button"
            class="nb-pill bg-white px-2.5 py-1 text-[11px] font-bold text-[#18181B] hover:bg-[#FFF07C]"
            @click="openDetailModal(debt)"
          >
            <History class="h-3 w-3" />
            <span>Detail &amp; Riwayat</span>
          </button>

          <button
            v-if="debt.status === 'open'"
            type="button"
            class="nb-btn px-3 py-1 text-[11px] font-bold text-[#18181B]"
            :class="debt.type === 'payable' ? 'bg-[#FFCB77]' : 'bg-[#A6F48C]'"
            @click="openSettleModal(debt)"
          >
            {{ debt.type === 'payable' ? 'Bayar / Cicil' : 'Terima Bayar' }}
          </button>
        </div>
      </div>
    </div>

    <!-- Debt Detail & Payment History Modal -->
    <BaseModal
      :open="Boolean(detailDebt)"
      :title="detailDebt?.person_name || 'Detail Hutang'"
      :subtitle="detailDebt?.type === 'payable' ? 'Hutang (Aku Pinjam)' : 'Piutang (Aku Pinjamkan)'"
      :accent="detailDebt?.type === 'payable' ? 'coral' : 'mint'"
      @close="detailDebt = null"
    >
      <div v-if="detailDebt" class="space-y-3">
        <!-- Summary Card -->
        <div class="nb-card bg-white p-3.5">
          <div class="flex items-center justify-between">
            <div>
              <p class="text-[10px] font-bold uppercase text-zinc-500">Sisa</p>
              <p class="font-display text-xl font-extrabold text-[#18181B] tabular-nums">
                {{ formatCurrency(detailDebt.remaining_amount) }}
              </p>
            </div>
            <div class="text-right">
              <p class="text-[10px] font-bold uppercase text-zinc-500">Total Awal</p>
              <p class="font-display text-sm font-bold text-zinc-700 tabular-nums">
                {{ formatCurrency(detailDebt.total_amount) }}
              </p>
            </div>
          </div>

          <div class="mt-2.5">
            <div class="mb-1 flex justify-between text-[10px] font-bold text-zinc-600 tabular-nums">
              <span>Terbayar {{ getPaidPercentage(detailDebt) }}%</span>
              <span v-if="detailDebt.due_date">Tempo: {{ formatDate(detailDebt.due_date) }}</span>
            </div>
            <div class="h-3 w-full overflow-hidden rounded-full border-2 border-[#18181B] bg-[#FAF8F5]">
              <div
                class="h-full rounded-full"
                :class="detailDebt.type === 'payable' ? 'bg-[#A88BF5]' : 'bg-[#A6F48C]'"
                :style="{ width: `${getPaidPercentage(detailDebt)}%` }"
              />
            </div>
          </div>

          <p v-if="detailDebt.note" class="mt-2.5 text-xs text-zinc-600">
            Catatan: <strong class="text-[#18181B]">{{ detailDebt.note }}</strong>
          </p>

          <button
            v-if="detailDebt.status === 'open'"
            type="button"
            class="nb-btn-primary mt-3 w-full py-2.5 text-xs"
            @click="openSettleModal(detailDebt)"
          >
            {{ detailDebt.type === 'payable' ? 'Bayar / Cicil Sekarang' : 'Catat Penerimaan Pembayaran' }}
          </button>
        </div>

        <!-- Payment History List -->
        <div>
          <p class="mb-2 text-[11px] font-bold uppercase tracking-wide text-zinc-600">
            Riwayat Transaksi Terkait
          </p>

          <div v-if="isLoadingHistory" class="space-y-2">
            <div class="h-12 animate-pulse rounded-2xl bg-zinc-200" />
            <div class="h-12 animate-pulse rounded-2xl bg-zinc-200" />
          </div>

          <div
            v-else-if="detailHistory.length === 0"
            class="rounded-2xl border-2 border-[#18181B] bg-white p-3.5 text-center text-xs text-zinc-500"
          >
            Tidak ada transaksi kas terkait (dicatat non-tunai).
          </div>

          <div v-else class="space-y-1.5">
            <div
              v-for="tx in detailHistory"
              :key="tx.id"
              class="flex items-center justify-between gap-2 rounded-2xl border-2 border-[#18181B] bg-white px-3 py-2.5"
            >
              <div class="min-w-0">
                <p class="text-xs font-bold text-[#18181B]">
                  {{
                    tx.type === 'debt_open'
                      ? detailDebt.type === 'payable'
                        ? 'Pinjaman Masuk'
                        : 'Pinjaman Keluar'
                      : detailDebt.type === 'payable'
                        ? 'Pembayaran / Cicilan'
                        : 'Penerimaan Cicilan'
                  }}
                </p>
                <p class="truncate text-[10px] text-zinc-500">
                  {{ tx.account?.name || 'Akun' }} · {{ formatDateTime(tx.transaction_date) }}
                </p>
                <p v-if="tx.note" class="mt-0.5 truncate text-[10px] text-zinc-600">
                  {{ tx.note }}
                </p>
              </div>

              <div class="flex shrink-0 items-center gap-2">
                <span class="font-display text-xs font-extrabold text-[#18181B] tabular-nums">
                  {{ formatCurrency(tx.amount) }}
                </span>
                <button
                  type="button"
                  aria-label="Hapus riwayat transaksi"
                  class="rounded-full border-2 border-[#18181B] bg-white p-1.5 text-[#18181B] transition hover:bg-[#FF7A59]"
                  @click="promptDeleteHistoryTx(tx)"
                >
                  <Trash2 class="h-3 w-3" />
                </button>
              </div>
            </div>
          </div>
        </div>
      </div>
    </BaseModal>

    <!-- Create Debt / Loan Modal -->
    <BaseModal
      :open="isCreateModalOpen"
      title="Catat Hutang / Piutang"
      :accent="createType === 'payable' ? 'coral' : 'mint'"
      :loading="isCreating"
      @close="closeCreateModal"
    >
      <div
        v-if="createError"
        role="alert"
        class="mb-3 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B]"
      >
        {{ createError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleCreateDebt">
        <div class="grid grid-cols-2 gap-1.5">
          <button
            type="button"
            class="nb-pill py-2 text-xs"
            :class="
              createType === 'payable'
                ? 'bg-[#FF7A59] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                : 'bg-white text-[#18181B] hover:bg-zinc-50'
            "
            @click="createType = 'payable'"
          >
            Hutang (Aku Pinjam)
          </button>
          <button
            type="button"
            class="nb-pill py-2 text-xs"
            :class="
              createType === 'receivable'
                ? 'bg-[#A6F48C] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                : 'bg-white text-[#18181B] hover:bg-zinc-50'
            "
            @click="createType = 'receivable'"
          >
            Piutang (Aku Pinjamkan)
          </button>
        </div>

        <div>
          <label for="debt-person" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Nama Orang
          </label>
          <input
            id="debt-person"
            v-model="createPersonName"
            type="text"
            maxlength="60"
            required
            placeholder="Contoh: Budi, Kakak, PayLater"
            :disabled="isCreating"
            class="nb-input"
          >
        </div>

        <div>
          <label for="debt-amount" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Nominal
          </label>
          <div class="flex items-center rounded-2xl border-2 border-[#18181B] bg-white px-3.5 py-2 focus-within:ring-2 focus-within:ring-[#A88BF5]">
            <span class="mr-2 font-display text-base font-bold text-zinc-400">Rp</span>
            <input
              id="debt-amount"
              :value="createAmountDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isCreating"
              class="w-full bg-transparent font-display text-xl font-extrabold text-[#18181B] tabular-nums placeholder:text-zinc-300 focus:outline-none"
              @input="handleCreateAmountInput"
            >
          </div>
        </div>

        <!-- Involve Account Toggle -->
        <div class="rounded-2xl border-2 border-[#18181B] bg-white p-3">
          <div class="flex items-center justify-between gap-2">
            <div>
              <p class="text-xs font-bold text-[#18181B]">
                Libatkan Saldo Akun?
              </p>
              <p class="text-[10px] text-zinc-500">
                {{
                  createInvolveAccount
                    ? createType === 'payable'
                      ? 'Saldo akun terpilih bertambah otomatis.'
                      : 'Saldo akun terpilih berkurang otomatis.'
                    : 'Non-tunai (paylater / talangan).'
                }}
              </p>
            </div>
            <button
              type="button"
              role="switch"
              :aria-checked="createInvolveAccount"
              class="relative inline-flex h-7 w-12 shrink-0 items-center rounded-full border-2 border-[#18181B] transition"
              :class="createInvolveAccount ? 'bg-[#A6F48C]' : 'bg-zinc-200'"
              @click="createInvolveAccount = !createInvolveAccount"
            >
              <span
                class="inline-block h-5 w-5 transform rounded-full border-2 border-[#18181B] bg-white transition"
                :class="createInvolveAccount ? 'translate-x-5' : 'translate-x-0.5'"
              />
            </button>
          </div>

          <div v-if="createInvolveAccount" class="mt-2.5 border-t-2 border-zinc-100 pt-2.5">
            <div v-if="activeAccounts.length === 0" class="flex items-center gap-2 text-xs text-zinc-600">
              <Wallet class="h-4 w-4 shrink-0" />
              <span>Belum ada akun aktif.</span>
            </div>
            <div v-else class="grid grid-cols-2 gap-1.5">
              <button
                v-for="acc in activeAccounts"
                :key="acc.id"
                type="button"
                class="flex flex-col items-start rounded-2xl border-2 border-[#18181B] px-2.5 py-1.5 text-left transition"
                :class="
                  createAccountId === acc.id
                    ? 'bg-[#FFCB77] text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                    : 'bg-[#FAF8F5] text-[#18181B] hover:bg-zinc-100'
                "
                @click="createAccountId = acc.id"
              >
                <span class="w-full truncate text-xs font-bold">{{ acc.name }}</span>
                <span class="text-[10px] text-[#18181B]/75 tabular-nums">
                  {{ getAccountTypeLabel(acc.type) }} · {{ formatCurrency(acc.current_balance) }}
                </span>
              </button>
            </div>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-2">
          <div>
            <label for="debt-due-date" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
              Jatuh Tempo
            </label>
            <input
              id="debt-due-date"
              v-model="createDueDate"
              type="date"
              :disabled="isCreating"
              class="nb-input px-2.5 py-1.5 text-xs"
            >
          </div>

          <div>
            <label for="debt-note" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
              Catatan
            </label>
            <input
              id="debt-note"
              v-model="createNote"
              type="text"
              maxlength="120"
              placeholder="Talangan makan"
              :disabled="isCreating"
              class="nb-input px-2.5 py-1.5 text-xs"
            >
          </div>
        </div>

        <button
          type="submit"
          :disabled="isCreating"
          class="nb-btn-primary w-full py-3 text-sm"
        >
          <Loader2 v-if="isCreating" class="h-4 w-4 animate-spin" />
          <span>{{ isCreating ? 'Menyimpan...' : 'Simpan Catatan' }}</span>
        </button>
      </form>
    </BaseModal>

    <!-- Record Payment / Settlement Modal -->
    <BaseModal
      :open="Boolean(settleTarget)"
      :title="settleTarget?.type === 'payable' ? 'Bayar / Cicil Hutang' : 'Terima Pembayaran'"
      :subtitle="settleTarget ? `${settleTarget.person_name} · Sisa ${formatCurrency(settleTarget.remaining_amount)}` : ''"
      :accent="settleTarget?.type === 'payable' ? 'peach' : 'mint'"
      :loading="isSettling"
      @close="closeSettleModal"
    >
      <div
        v-if="settleError"
        role="alert"
        class="mb-3 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B]"
      >
        {{ settleError }}
      </div>

      <form v-if="settleTarget" class="space-y-3.5" @submit.prevent="handleSettleDebt">
        <div>
          <div class="mb-1 flex items-center justify-between">
            <label for="settle-amount" class="text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
              Nominal Pembayaran
            </label>
            <button
              type="button"
              class="nb-pill bg-[#FFF07C] px-2.5 py-0.5 text-[10px] font-bold text-[#18181B]"
              @click="fillFullSettlement"
            >
              Lunasi Semua
            </button>
          </div>
          <div class="flex items-center rounded-2xl border-2 border-[#18181B] bg-white px-3.5 py-2 focus-within:ring-2 focus-within:ring-[#A88BF5]">
            <span class="mr-2 font-display text-base font-bold text-zinc-400">Rp</span>
            <input
              id="settle-amount"
              :value="settleAmountDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isSettling"
              class="w-full bg-transparent font-display text-xl font-extrabold text-[#18181B] tabular-nums placeholder:text-zinc-300 focus:outline-none"
              @input="handleSettleAmountInput"
            >
          </div>
        </div>

        <div>
          <span class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            {{ settleTarget.type === 'payable' ? 'Bayar Dari Akun' : 'Masuk Ke Akun' }}
          </span>

          <div
            v-if="activeAccounts.length === 0"
            class="rounded-2xl border-2 border-[#18181B] bg-[#FFCB77] p-2.5 text-xs font-bold text-[#18181B]"
          >
            Belum ada akun aktif. Tambahkan akun dulu di halaman Akun.
          </div>

          <div v-else class="grid grid-cols-2 gap-1.5">
            <button
              v-for="acc in activeAccounts"
              :key="acc.id"
              type="button"
              class="flex flex-col items-start rounded-2xl border-2 border-[#18181B] px-2.5 py-1.5 text-left transition"
              :class="
                settleAccountId === acc.id
                  ? 'bg-[#FFCB77] text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                  : 'bg-white text-[#18181B] hover:bg-zinc-50'
              "
              @click="settleAccountId = acc.id"
            >
              <span class="w-full truncate text-xs font-bold">{{ acc.name }}</span>
              <span class="text-[10px] text-[#18181B]/75 tabular-nums">
                {{ getAccountTypeLabel(acc.type) }} · {{ formatCurrency(acc.current_balance) }}
              </span>
            </button>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-2">
          <div>
            <label for="settle-date" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
              Tanggal
            </label>
            <input
              id="settle-date"
              v-model="settleDate"
              type="datetime-local"
              :disabled="isSettling"
              class="nb-input px-2.5 py-1.5 text-[11px]"
            >
          </div>

          <div>
            <label for="settle-note" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
              Catatan
            </label>
            <input
              id="settle-note"
              v-model="settleNote"
              type="text"
              maxlength="120"
              placeholder="Cicilan ke-1"
              :disabled="isSettling"
              class="nb-input px-2.5 py-1.5 text-xs"
            >
          </div>
        </div>

        <button
          type="submit"
          :disabled="isSettling || activeAccounts.length === 0"
          class="nb-btn-primary w-full py-3 text-sm"
        >
          <Loader2 v-if="isSettling" class="h-4 w-4 animate-spin" />
          <span>{{ isSettling ? 'Menyimpan...' : 'Simpan Pembayaran' }}</span>
        </button>
      </form>
    </BaseModal>

    <!-- Delete Debt Transaction Rollback Confirmation -->
    <ConfirmModal
      :open="Boolean(deleteTxTarget)"
      title="Hapus Riwayat Transaksi?"
      :description="
        deleteTxTarget?.type === 'debt_open'
          ? `Catatan awal hutang/piutang sebesar ${formatCurrency(deleteTxTarget.amount)} beserta data hutangnya akan dihapus dan saldo akun dikembalikan.`
          : `Pembayaran sebesar ${formatCurrency(deleteTxTarget?.amount)} akan dibatalkan, sisa hutang dikembalikan, dan saldo akun disesuaikan otomatis.`
      "
      confirm-text="Ya, Hapus"
      variant="danger"
      :loading="isDeletingTx"
      @confirm="confirmDeleteHistoryTx"
      @cancel="deleteTxTarget = null"
    />
  </section>
</template>
