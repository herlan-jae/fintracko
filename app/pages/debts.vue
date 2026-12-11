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
  getFriendlyErrorMessage,
} = useFormatters()
const { dataVersion, notifyDataChanged } = useFinanceState()

const debts = ref<Debt[]>([])
const activeAccounts = ref<Account[]>([])
const isLoading = ref(true)
const activeTypeTab = ref<DebtType>('payable')
const activeStatusFilter = ref<DebtStatus>('open')

const detailDebt = ref<Debt | null>(null)
const detailHistory = ref<DebtHistoryTx[]>([])
const isLoadingHistory = ref(false)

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

const settleTarget = ref<Debt | null>(null)
const settleAmountDisplay = ref('')
const settleAccountId = ref('')
const settleDate = ref('')
const settleNote = ref('')
const isSettling = ref(false)
const settleError = ref<string | null>(null)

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
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat catatan hutang & piutang.'))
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
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat riwayat pembayaran.'))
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
      p_amount: numericAmount,
      p_account_id: createInvolveAccount.value ? createAccountId.value : null,
      p_due_date: createDueDate.value || null,
      p_note: createNote.value.trim() || null,
    })

    if (error) {
      createError.value = getFriendlyErrorMessage(error, 'Gagal mencatat hutang/piutang.')
      return
    }

    activeTypeTab.value = createType.value
    activeStatusFilter.value = 'open'
    isCreateModalOpen.value = false
    toast.success(
      createType.value === 'payable'
        ? `Hutang ke ${trimmedPerson} (${formatCurrency(numericAmount)}) berhasil dicatat.`
        : `Piutang dari ${trimmedPerson} (${formatCurrency(numericAmount)}) berhasil dicatat.`,
    )
    notifyDataChanged()
    await fetchDebtsAndAccounts()
  }
  catch (err) {
    createError.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat menyimpan data.')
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
      settleError.value = getFriendlyErrorMessage(error, 'Gagal mencatat pembayaran.')
      return
    }

    const isPaidOff = numericAmount === remaining
    toast.success(
      isPaidOff
        ? `${targetDebt.type === 'payable' ? 'Hutang' : 'Piutang'} dengan ${targetDebt.person_name} sudah lunas.`
        : `Pembayaran ${formatCurrency(numericAmount)} berhasil dicatat.`,
    )
    settleTarget.value = null
    notifyDataChanged()
    await fetchDebtsAndAccounts()
    if (detailDebt.value?.id === targetDebt.id) {
      await fetchDebtHistory(targetDebt.id)
    }
  }
  catch (err) {
    settleError.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat menyimpan pembayaran.')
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
      toast.error(getFriendlyErrorMessage(error, 'Gagal menghapus transaksi.'))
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
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal menghapus transaksi. Silakan coba lagi.'))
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
  <section class="space-y-4 font-body">
    <!-- Page Heading -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
          HUTANG &amp; PIUTANG
        </h1>
        <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Pantau pinjaman, jatuh tempo, dan cicilanmu.
        </p>
      </div>

      <button
        type="button"
        aria-label="Catat hutang atau piutang baru"
        class="btn-brutal-icon shrink-0 bg-emerald-400 hover:bg-emerald-500 text-black"
        @click="openCreateModal"
      >
        <Plus class="h-5 w-5" :stroke-width="2.75" />
      </button>
    </div>

    <!-- Top Stat Widgets -->
    <div class="grid grid-cols-2 gap-3">
      <div class="stat-brutal bg-rose-300 p-3.5">
        <p class="font-body text-xs font-medium text-black">
          Total Hutang Aktif
        </p>
        <div v-if="isLoading" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(totalOpenPayables) }}
        </p>
      </div>

      <div class="stat-brutal bg-emerald-300 p-3.5">
        <p class="font-body text-xs font-medium text-black">
          Total Piutang Aktif
        </p>
        <div v-if="isLoading" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(totalOpenReceivables) }}
        </p>
      </div>
    </div>

    <!-- Primary Segmented Tabs -->
    <div class="grid grid-cols-2 gap-2.5">
      <button
        type="button"
        class="btn-brutal-sm py-2.5"
        :class="
          activeTypeTab === 'payable'
            ? 'border-black bg-rose-400 text-black'
            : 'bg-white dark:bg-gray-800 text-black dark:text-white'
        "
        @click="activeTypeTab = 'payable'"
      >
        Hutang (Aku Pinjam)
      </button>
      <button
        type="button"
        class="btn-brutal-sm py-2.5"
        :class="
          activeTypeTab === 'receivable'
            ? 'border-black bg-emerald-400 text-black'
            : 'bg-white dark:bg-gray-800 text-black dark:text-white'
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
          class="pill-brutal px-3 py-1"
          :class="
            activeStatusFilter === 'open'
              ? 'bg-yellow-300 font-medium text-black shadow-[2px_2px_0_0_#000]'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white'
          "
          @click="activeStatusFilter = 'open'"
        >
          Belum Lunas
        </button>
        <button
          type="button"
          class="pill-brutal px-3 py-1"
          :class="
            activeStatusFilter === 'paid'
              ? 'bg-yellow-300 font-medium text-black shadow-[2px_2px_0_0_#000]'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white'
          "
          @click="activeStatusFilter = 'paid'"
        >
          Lunas
        </button>
      </div>

      <button
        type="button"
        class="btn-brutal-sm border-black bg-blue-400 hover:bg-blue-500 px-3 py-1.5 text-black"
        @click="openCreateModal"
      >
        <Plus class="h-3.5 w-3.5" />
        <span>Catat Baru</span>
      </button>
    </div>

    <!-- Loading Skeletons -->
    <div v-if="isLoading" class="space-y-3">
      <div
        v-for="n in 3"
        :key="n"
        class="card-brutal space-y-2.5 p-4"
      >
        <div class="flex items-center justify-between">
          <div class="h-4 w-28 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
          <div class="h-4 w-20 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
        </div>
        <div class="h-3 w-full animate-pulse rounded-full bg-gray-100 dark:bg-gray-700" />
      </div>
    </div>

    <!-- Empty State -->
    <div
      v-else-if="filteredDebts.length === 0"
      class="card-brutal p-6 text-center"
    >
      <div
        class="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border-3 border-black text-black shadow-[3px_3px_0_0_#000]"
        :class="activeTypeTab === 'payable' ? 'bg-rose-300' : 'bg-emerald-300'"
      >
        <HandCoins class="h-5 w-5" :stroke-width="2.25" />
      </div>
      <h2 class="mt-3 font-body text-base font-semibold tracking-tight text-black dark:text-white">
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
      <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
        {{
          activeStatusFilter === 'open'
            ? 'Semua bersih! Tekan "Catat Baru" jika ingin mencatat pinjaman baru.'
            : 'Riwayat yang sudah dibayar penuh akan muncul di sini.'
        }}
      </p>
    </div>

    <!-- Debt Cards -->
    <div v-else class="space-y-3">
      <div
        v-for="debt in filteredDebts"
        :key="debt.id"
        class="rounded-2xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-4 shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]"
      >
        <div class="flex items-start justify-between gap-2.5">
          <div class="min-w-0">
            <div class="flex flex-wrap items-center gap-1.5">
              <h3 class="truncate font-body text-base font-semibold tracking-tight text-black dark:text-white">
                {{ debt.person_name }}
              </h3>
              <span
                v-if="debt.status === 'paid'"
                class="pill-brutal bg-emerald-300 px-2 py-0.5 text-[10px] text-black"
              >
                <CheckCircle2 class="h-3 w-3" />
                Lunas
              </span>
            </div>

            <div v-if="debt.due_date" class="mt-1.5">
              <span
                class="pill-brutal px-2.5 py-0.5 text-[11px] text-black"
                :class="
                  debt.status === 'open' && isDateOverdue(debt.due_date)
                    ? 'bg-rose-300'
                    : 'bg-yellow-300'
                "
              >
                <Calendar class="h-3 w-3" />
                <span>
                  {{
                    debt.status === 'open' && isDateOverdue(debt.due_date)
                      ? `Lewat tempo · ${formatDate(debt.due_date)}`
                      : `Jatuh tempo · ${formatDate(debt.due_date)}`
                  }}
                </span>
              </span>
            </div>
          </div>

          <div class="shrink-0 text-right">
            <p class="font-body text-base font-semibold tracking-tight text-black dark:text-white tabular-nums">
              {{ formatCurrency(debt.remaining_amount) }}
            </p>
            <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400 tabular-nums">
              dari {{ formatCurrency(debt.total_amount) }}
            </p>
          </div>
        </div>

        <!-- Progress Bar -->
        <div class="mt-3">
          <div class="h-3 w-full overflow-hidden rounded-full border-2 border-black dark:border-white bg-amber-50 dark:bg-gray-900">
            <div
              class="h-full rounded-full transition-all duration-300"
              :class="debt.type === 'payable' ? 'bg-purple-400' : 'bg-emerald-400'"
              :style="{ width: `${getPaidPercentage(debt)}%` }"
            />
          </div>
        </div>

        <p v-if="debt.note" class="mt-2 truncate font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          {{ debt.note }}
        </p>

        <!-- Action Row -->
        <div class="mt-3 flex items-center justify-between gap-2 border-t-2 border-black/15 dark:border-white/15 pt-3">
          <button
            type="button"
            class="rounded-lg border-2 border-black dark:border-white bg-white dark:bg-gray-700 px-3 py-1.5 font-body text-xs font-semibold text-black dark:text-white shadow-[2px_2px_0_0_#000] dark:shadow-[2px_2px_0_0_#fff] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
            @click="openDetailModal(debt)"
          >
            <History class="mr-1 inline h-3.5 w-3.5" />
            Detail &amp; Riwayat
          </button>

          <button
            v-if="debt.status === 'open'"
            type="button"
            class="rounded-lg border-2 border-black px-3 py-1.5 font-body text-xs font-semibold text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
            :class="debt.type === 'payable' ? 'bg-amber-400 hover:bg-amber-500' : 'bg-emerald-400 hover:bg-emerald-500'"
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
      <div v-if="detailDebt" class="space-y-3.5">
        <div class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-4 shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          <div class="flex items-center justify-between">
            <div>
              <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">Sisa</p>
              <p class="font-body text-xl font-semibold tracking-tight text-black dark:text-white tabular-nums">
                {{ formatCurrency(detailDebt.remaining_amount) }}
              </p>
            </div>
            <div class="text-right">
              <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">Total Awal</p>
              <p class="font-body text-sm font-semibold text-black dark:text-white tabular-nums">
                {{ formatCurrency(detailDebt.total_amount) }}
              </p>
            </div>
          </div>

          <div class="mt-3">
            <div class="mb-1 flex justify-between font-body text-xs font-normal text-gray-600 dark:text-gray-400 tabular-nums">
              <span>Terbayar {{ getPaidPercentage(detailDebt) }}%</span>
              <span v-if="detailDebt.due_date">Tempo: {{ formatDate(detailDebt.due_date) }}</span>
            </div>
            <div class="h-3 w-full overflow-hidden rounded-full border-2 border-black dark:border-white bg-amber-50 dark:bg-gray-900">
              <div
                class="h-full rounded-full"
                :class="detailDebt.type === 'payable' ? 'bg-purple-400' : 'bg-emerald-400'"
                :style="{ width: `${getPaidPercentage(detailDebt)}%` }"
              />
            </div>
          </div>

          <p v-if="detailDebt.note" class="mt-2.5 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Catatan: <span class="font-medium text-black dark:text-white">{{ detailDebt.note }}</span>
          </p>

          <button
            v-if="detailDebt.status === 'open'"
            type="button"
            class="btn-brutal mt-3.5 w-full border-black bg-emerald-400 hover:bg-emerald-500 py-2.5 text-black"
            @click="openSettleModal(detailDebt)"
          >
            {{ detailDebt.type === 'payable' ? 'Bayar / Cicil Sekarang' : 'Catat Penerimaan Pembayaran' }}
          </button>
        </div>

        <!-- Payment History List -->
        <div>
          <p class="mb-2 font-body text-xs font-semibold text-black dark:text-white">
            Riwayat Transaksi Terkait
          </p>

          <div v-if="isLoadingHistory" class="space-y-2">
            <div class="h-12 animate-pulse rounded-xl bg-gray-200 dark:bg-gray-700" />
            <div class="h-12 animate-pulse rounded-xl bg-gray-200 dark:bg-gray-700" />
          </div>

          <div
            v-else-if="detailHistory.length === 0"
            class="rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-800 p-3.5 text-center font-body text-xs font-normal text-gray-600 dark:text-gray-400"
          >
            Tidak ada transaksi kas terkait (dicatat tanpa melibatkan saldo akun).
          </div>

          <div v-else class="space-y-2">
            <div
              v-for="tx in detailHistory"
              :key="tx.id"
              class="flex items-center justify-between gap-2 rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-800 px-3 py-2.5 shadow-[2px_2px_0_0_#000] dark:shadow-[2px_2px_0_0_#fff]"
            >
              <div class="min-w-0">
                <p class="font-body text-xs font-medium text-black dark:text-white">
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
                <p class="truncate font-body text-[11px] font-normal text-gray-600 dark:text-gray-400">
                  {{ tx.account?.name || 'Akun' }} · {{ formatDateTime(tx.transaction_date) }}
                </p>
                <p v-if="tx.note" class="mt-0.5 truncate font-body text-[11px] font-normal text-gray-500 dark:text-gray-400">
                  {{ tx.note }}
                </p>
              </div>

              <div class="flex shrink-0 items-center gap-2">
                <span class="font-body text-xs font-semibold text-black dark:text-white tabular-nums">
                  {{ formatCurrency(tx.amount) }}
                </span>
                <button
                  type="button"
                  aria-label="Hapus riwayat transaksi"
                  class="rounded-lg border-2 border-black bg-rose-400 hover:bg-rose-500 p-1.5 text-black shadow-[2px_2px_0_0_#000] transition-all duration-100"
                  @click="promptDeleteHistoryTx(tx)"
                >
                  <Trash2 class="h-3.5 w-3.5" />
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
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ createError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleCreateDebt">
        <div class="grid grid-cols-2 gap-2">
          <button
            type="button"
            class="btn-brutal-sm py-2"
            :class="
              createType === 'payable'
                ? 'border-black bg-rose-400 text-black'
                : 'bg-white dark:bg-gray-800 text-black dark:text-white'
            "
            @click="createType = 'payable'"
          >
            Hutang (Aku Pinjam)
          </button>
          <button
            type="button"
            class="btn-brutal-sm py-2"
            :class="
              createType === 'receivable'
                ? 'border-black bg-emerald-400 text-black'
                : 'bg-white dark:bg-gray-800 text-black dark:text-white'
            "
            @click="createType = 'receivable'"
          >
            Piutang (Aku Pinjamkan)
          </button>
        </div>

        <div>
          <label for="debt-person" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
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
            class="input-brutal"
          >
        </div>

        <div>
          <label for="debt-amount" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Nominal
          </label>
          <div class="input-brutal-group">
            <span class="mr-2 font-body text-base font-semibold text-gray-500">Rp</span>
            <input
              id="debt-amount"
              :value="createAmountDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isCreating"
              class="h-full w-full bg-transparent font-body text-xl font-semibold leading-normal tabular-nums placeholder:text-gray-400 focus:outline-none"
              @input="handleCreateAmountInput"
            >
          </div>
        </div>

        <!-- Involve Account Toggle -->
        <div class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-3.5 shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff]">
          <div class="flex items-center justify-between gap-2">
            <div>
              <p class="font-body text-xs font-semibold text-black dark:text-white">
                Libatkan Saldo Akun?
              </p>
              <p class="font-body text-[11px] font-normal text-gray-600 dark:text-gray-400">
                {{
                  createInvolveAccount
                    ? createType === 'payable'
                      ? 'Saldo akun terpilih bertambah otomatis.'
                      : 'Saldo akun terpilih berkurang otomatis.'
                    : 'Non-tunai (paylater atau talangan).'
                }}
              </p>
            </div>
            <button
              type="button"
              role="switch"
              :aria-checked="createInvolveAccount"
              class="relative inline-flex h-7 w-12 shrink-0 items-center rounded-full border-2 border-black transition"
              :class="createInvolveAccount ? 'bg-emerald-400' : 'bg-gray-200 dark:bg-gray-700'"
              @click="createInvolveAccount = !createInvolveAccount"
            >
              <span
                class="inline-block h-5 w-5 transform rounded-full border-2 border-black bg-white transition"
                :class="createInvolveAccount ? 'translate-x-5' : 'translate-x-0.5'"
              />
            </button>
          </div>

          <div v-if="createInvolveAccount" class="mt-3 border-t-2 border-black/15 dark:border-white/15 pt-3">
            <div v-if="activeAccounts.length === 0" class="flex items-center gap-2 font-body text-xs text-gray-600 dark:text-gray-400">
              <Wallet class="h-4 w-4 shrink-0" />
              <span>Belum ada akun aktif.</span>
            </div>
            <div v-else class="grid grid-cols-2 gap-2">
              <button
                v-for="acc in activeAccounts"
                :key="acc.id"
                type="button"
                class="flex flex-col items-start rounded-xl border-2 px-2.5 py-2 text-left transition-all duration-100"
                :class="
                  createAccountId === acc.id
                    ? 'border-black bg-orange-300 text-black shadow-[2px_2px_0_0_#000]'
                    : 'border-black dark:border-white bg-amber-50 dark:bg-gray-900 text-black dark:text-white'
                "
                @click="createAccountId = acc.id"
              >
                <span class="w-full truncate font-body text-xs font-semibold">{{ acc.name }}</span>
                <span class="font-body text-[10px] font-normal opacity-80 tabular-nums">
                  {{ getAccountTypeLabel(acc.type) }} · {{ formatCurrency(acc.current_balance) }}
                </span>
              </button>
            </div>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-2">
          <div>
            <label for="debt-due-date" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
              Jatuh Tempo
            </label>
            <input
              id="debt-due-date"
              v-model="createDueDate"
              type="date"
              :disabled="isCreating"
              class="input-brutal px-2.5 text-xs"
            >
          </div>

          <div>
            <label for="debt-note" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
              Catatan (Opsional)
            </label>
            <input
              id="debt-note"
              v-model="createNote"
              type="text"
              maxlength="120"
              placeholder="Talangan makan"
              :disabled="isCreating"
              class="input-brutal"
            >
          </div>
        </div>

        <button
          type="submit"
          :disabled="isCreating"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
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
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ settleError }}
      </div>

      <form v-if="settleTarget" class="space-y-3.5" @submit.prevent="handleSettleDebt">
        <div>
          <div class="mb-1 flex items-center justify-between">
            <label for="settle-amount" class="font-body text-xs font-normal text-black dark:text-white">
              Nominal Pembayaran
            </label>
            <button
              type="button"
              class="pill-brutal bg-yellow-300 hover:bg-amber-400 px-2.5 py-0.5 font-medium text-black shadow-[2px_2px_0_0_#000]"
              @click="fillFullSettlement"
            >
              Lunasi Semua
            </button>
          </div>
          <div class="input-brutal-group">
            <span class="mr-2 font-body text-base font-semibold text-gray-500">Rp</span>
            <input
              id="settle-amount"
              :value="settleAmountDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isSettling"
              class="h-full w-full bg-transparent font-body text-xl font-semibold leading-normal tabular-nums placeholder:text-gray-400 focus:outline-none"
              @input="handleSettleAmountInput"
            >
          </div>
        </div>

        <div>
          <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            {{ settleTarget.type === 'payable' ? 'Bayar Dari Akun' : 'Masuk Ke Akun' }}
          </span>

          <div
            v-if="activeAccounts.length === 0"
            class="rounded-xl border-3 border-black bg-yellow-300 p-3 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
          >
            Belum ada akun aktif. Tambahkan akun dulu di halaman Akun.
          </div>

          <div v-else class="grid grid-cols-2 gap-2">
            <button
              v-for="acc in activeAccounts"
              :key="acc.id"
              type="button"
              class="flex flex-col items-start rounded-xl border-2 px-2.5 py-2 text-left transition-all duration-100"
              :class="
                settleAccountId === acc.id
                  ? 'border-black bg-orange-300 text-black shadow-[2px_2px_0_0_#000]'
                  : 'border-black dark:border-white bg-white dark:bg-gray-800 text-black dark:text-white'
              "
              @click="settleAccountId = acc.id"
            >
              <span class="w-full truncate font-body text-xs font-semibold">{{ acc.name }}</span>
              <span class="font-body text-[10px] font-normal opacity-80 tabular-nums">
                {{ getAccountTypeLabel(acc.type) }} · {{ formatCurrency(acc.current_balance) }}
              </span>
            </button>
          </div>
        </div>

        <div class="grid grid-cols-2 gap-2">
          <div>
            <label for="settle-date" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
              Tanggal
            </label>
            <input
              id="settle-date"
              v-model="settleDate"
              type="datetime-local"
              :disabled="isSettling"
              class="input-brutal px-2.5 text-xs"
            >
          </div>

          <div>
            <label for="settle-note" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
              Catatan (Opsional)
            </label>
            <input
              id="settle-note"
              v-model="settleNote"
              type="text"
              maxlength="120"
              placeholder="Cicilan ke-1"
              :disabled="isSettling"
              class="input-brutal"
            >
          </div>
        </div>

        <button
          type="submit"
          :disabled="isSettling || activeAccounts.length === 0"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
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
