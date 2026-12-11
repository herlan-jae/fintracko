<script setup lang="ts">
import {
  ArrowDownLeft,
  ArrowLeftRight,
  ArrowRight,
  ArrowUpRight,
  ChevronLeft,
  ChevronRight,
  HandCoins,
  MapPin,
  Search,
  SlidersHorizontal,
  Trash2,
  X,
} from 'lucide-vue-next'
import type { Account, Category, Database, Debt, Transaction } from '~/types/database.types'

type LedgerFilterType = 'all' | 'expense' | 'income' | 'transfer' | 'debt'

interface TransactionWithRelations extends Transaction {
  account: Pick<Account, 'id' | 'name' | 'type'> | null
  target_account: Pick<Account, 'id' | 'name' | 'type'> | null
  category: Pick<Category, 'id' | 'name' | 'color' | 'type'> | null
  debt: Pick<Debt, 'id' | 'person_name' | 'type'> | null
}

const supabase = useSupabaseClient<Database>()
const toast = useToast()
const {
  formatCurrency,
  formatDateTime,
  formatDayHeader,
  formatMonthYear,
  formatTime,
  getTransactionTypeLabel,
  getFriendlyErrorMessage,
} = useFormatters()
const { dataVersion, notifyDataChanged } = useFinanceState()

const now = new Date()
const selectedYear = ref(now.getFullYear())
const selectedMonth = ref(now.getMonth())

const filterType = ref<LedgerFilterType>('all')
const filterAccountId = ref<string>('all')
const filterCategoryId = ref<string>('all')
const searchQuery = ref('')
const showAdvancedFilters = ref(false)

const transactions = ref<TransactionWithRelations[]>([])
const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])
const isLoading = ref(true)

const detailTarget = ref<TransactionWithRelations | null>(null)
const deleteTarget = ref<TransactionWithRelations | null>(null)
const isDeleting = ref(false)

const isCurrentMonth = computed(
  () => selectedYear.value === now.getFullYear() && selectedMonth.value === now.getMonth(),
)

const monthLabel = computed(() => formatMonthYear(selectedYear.value, selectedMonth.value))

const availableFilterCategories = computed(() => {
  if (filterType.value === 'income' || filterType.value === 'expense') {
    return categories.value.filter(c => c.type === filterType.value)
  }
  return categories.value
})

const hasActiveFilters = computed(
  () =>
    filterType.value !== 'all'
    || filterAccountId.value !== 'all'
    || filterCategoryId.value !== 'all'
    || searchQuery.value.trim().length > 0,
)

const filteredTransactions = computed(() => {
  const q = searchQuery.value.trim().toLowerCase()
  return transactions.value.filter((tx) => {
    if (filterType.value === 'debt') {
      if (tx.type !== 'debt_open' && tx.type !== 'debt_settlement') {
        return false
      }
    }
    else if (filterType.value !== 'all' && tx.type !== filterType.value) {
      return false
    }

    if (filterAccountId.value !== 'all') {
      const matchesAccount =
        tx.account_id === filterAccountId.value
        || tx.target_account_id === filterAccountId.value
      if (!matchesAccount) {
        return false
      }
    }

    if (filterCategoryId.value !== 'all' && tx.category_id !== filterCategoryId.value) {
      return false
    }

    if (q) {
      const noteText = (tx.note ?? '').toLowerCase()
      const placeText = (tx.place ?? '').toLowerCase()
      const catText = (tx.category?.name ?? '').toLowerCase()
      const accText = (tx.account?.name ?? '').toLowerCase()
      const targetAccText = (tx.target_account?.name ?? '').toLowerCase()
      const debtPersonText = (tx.debt?.person_name ?? '').toLowerCase()
      if (
        !noteText.includes(q)
        && !placeText.includes(q)
        && !catText.includes(q)
        && !accText.includes(q)
        && !targetAccText.includes(q)
        && !debtPersonText.includes(q)
      ) {
        return false
      }
    }
    return true
  })
})

const monthSummary = computed(() => {
  let income = 0
  let expense = 0
  for (const tx of filteredTransactions.value) {
    const amt = Number(tx.amount || 0)
    if (tx.type === 'income') {
      income += amt
    }
    else if (tx.type === 'expense') {
      expense += amt
    }
  }
  return { income, expense }
})

const groupedTransactions = computed(() => {
  const groups: { key: string; label: string; items: TransactionWithRelations[] }[] = []
  const map = new Map<string, { key: string; label: string; items: TransactionWithRelations[] }>()

  for (const tx of filteredTransactions.value) {
    const d = new Date(tx.transaction_date)
    const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    let group = map.get(key)
    if (!group) {
      group = {
        key,
        label: formatDayHeader(tx.transaction_date),
        items: [],
      }
      map.set(key, group)
      groups.push(group)
    }
    group.items.push(tx)
  }

  return groups
})

const linkedChildFee = computed(() => {
  if (!detailTarget.value || detailTarget.value.type !== 'transfer') {
    return null
  }
  return transactions.value.find(tx => tx.parent_transaction_id === detailTarget.value?.id) ?? null
})

function getRowTitle(tx: TransactionWithRelations): string {
  if (tx.type === 'transfer') {
    return `${tx.account?.name ?? 'Akun'} → ${tx.target_account?.name ?? 'Tujuan'}`
  }
  if (tx.type === 'debt_open') {
    const who = tx.debt?.person_name ? ` — ${tx.debt.person_name}` : ''
    return tx.debt?.type === 'receivable'
      ? `Pinjamkan${who}`
      : `Pinjam${who}`
  }
  if (tx.type === 'debt_settlement') {
    const who = tx.debt?.person_name ? ` — ${tx.debt.person_name}` : ''
    return tx.debt?.type === 'receivable'
      ? `Terima Cicilan${who}`
      : `Bayar Hutang${who}`
  }
  return tx.category?.name || getTransactionTypeLabel(tx.type)
}

function getRowIconBg(tx: TransactionWithRelations): string {
  if (tx.type === 'income') {
    return 'bg-emerald-300'
  }
  if (tx.type === 'expense') {
    return 'bg-rose-300'
  }
  if (tx.type === 'transfer') {
    return 'bg-blue-300'
  }
  if (tx.debt?.type === 'receivable') {
    return 'bg-emerald-300'
  }
  return 'bg-purple-300'
}

function getDetailAccent(tx: TransactionWithRelations | null) {
  if (!tx) {
    return 'white' as const
  }
  if (tx.type === 'income') {
    return 'mint' as const
  }
  if (tx.type === 'expense') {
    return 'coral' as const
  }
  if (tx.type === 'transfer') {
    return 'sky' as const
  }
  return tx.debt?.type === 'receivable' ? ('mint' as const) : ('lavender' as const)
}

function getAmountPrefix(tx: TransactionWithRelations): string {
  if (tx.type === 'income') {
    return '+'
  }
  if (tx.type === 'expense') {
    return '-'
  }
  if (tx.type === 'debt_open') {
    return tx.debt?.type === 'payable' ? '+' : '-'
  }
  if (tx.type === 'debt_settlement') {
    return tx.debt?.type === 'receivable' ? '+' : '-'
  }
  return ''
}

function getAmountColorClass(tx: TransactionWithRelations): string {
  const prefix = getAmountPrefix(tx)
  if (prefix === '+') {
    return 'text-emerald-700 dark:text-emerald-300'
  }
  if (prefix === '-') {
    return 'text-rose-700 dark:text-rose-300'
  }
  return 'text-black dark:text-white'
}

function getDeleteDescription(tx: TransactionWithRelations): string {
  if (tx.type === 'transfer') {
    return `Transfer ${formatCurrency(tx.amount)} (${tx.account?.name ?? 'Akun Asal'} → ${tx.target_account?.name ?? 'Akun Tujuan'}) beserta biaya admin terkait (jika ada) akan dihapus dan saldo kedua akun dikembalikan otomatis.`
  }
  if (tx.type === 'debt_open') {
    return `Catatan awal hutang/piutang ${formatCurrency(tx.amount)} dan data hutang terkait akan dihapus, serta saldo akun dikembalikan otomatis.`
  }
  if (tx.type === 'debt_settlement') {
    return `Pembayaran hutang/piutang sebesar ${formatCurrency(tx.amount)} akan dibatalkan, sisa hutang akan dikembalikan, dan saldo akun disesuaikan otomatis.`
  }
  return `Transaksi ${getRowTitle(tx)} sebesar ${formatCurrency(tx.amount)} akan dihapus dan saldo akun dikembalikan otomatis.`
}

function prevMonth() {
  if (selectedMonth.value === 0) {
    selectedMonth.value = 11
    selectedYear.value -= 1
  }
  else {
    selectedMonth.value -= 1
  }
}

function nextMonth() {
  if (selectedMonth.value === 11) {
    selectedMonth.value = 0
    selectedYear.value += 1
  }
  else {
    selectedMonth.value += 1
  }
}

function resetToCurrentMonth() {
  selectedYear.value = now.getFullYear()
  selectedMonth.value = now.getMonth()
}

function clearFilters() {
  filterType.value = 'all'
  filterAccountId.value = 'all'
  filterCategoryId.value = 'all'
  searchQuery.value = ''
}

async function fetchFilterOptions() {
  const [accountsRes, categoriesRes] = await Promise.all([
    supabase
      .from('accounts')
      .select('*')
      .order('is_archived', { ascending: true })
      .order('name', { ascending: true }),
    supabase
      .from('categories')
      .select('*')
      .order('name', { ascending: true }),
  ])

  if (!accountsRes.error) {
    accounts.value = accountsRes.data ?? []
  }
  if (!categoriesRes.error) {
    categories.value = categoriesRes.data ?? []
  }
}

async function fetchTransactions() {
  isLoading.value = true
  try {
    const startOfMonth = new Date(selectedYear.value, selectedMonth.value, 1, 0, 0, 0, 0).toISOString()
    const startOfNextMonth = new Date(selectedYear.value, selectedMonth.value + 1, 1, 0, 0, 0, 0).toISOString()

    const { data, error } = await supabase
      .from('transactions')
      .select(`
        *,
        account:accounts!transactions_account_id_fkey(id, name, type),
        target_account:accounts!transactions_target_account_id_fkey(id, name, type),
        category:categories!transactions_category_id_fkey(id, name, color, type),
        debt:debts!transactions_debt_id_fkey(id, person_name, type)
      `)
      .gte('transaction_date', startOfMonth)
      .lt('transaction_date', startOfNextMonth)
      .order('transaction_date', { ascending: false })
      .order('created_at', { ascending: false })

    if (error) {
      throw error
    }

    transactions.value = (data ?? []) as TransactionWithRelations[]
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat daftar transaksi.'))
  }
  finally {
    isLoading.value = false
  }
}

function openDetail(tx: TransactionWithRelations) {
  detailTarget.value = tx
}

function promptDeleteFromDetail() {
  if (!detailTarget.value) {
    return
  }
  deleteTarget.value = detailTarget.value
}

async function confirmDeleteTransaction() {
  if (!deleteTarget.value) {
    return
  }
  isDeleting.value = true
  const target = deleteTarget.value

  try {
    const { error } = await supabase.rpc('delete_transaction', {
      p_transaction_id: target.id,
    })

    if (error) {
      toast.error(getFriendlyErrorMessage(error, 'Gagal menghapus transaksi.'))
      return
    }

    toast.success('Transaksi dihapus dan saldo dikembalikan.')
    deleteTarget.value = null
    detailTarget.value = null
    notifyDataChanged()
    await fetchTransactions()
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal menghapus transaksi. Silakan coba lagi.'))
  }
  finally {
    isDeleting.value = false
  }
}

watch(filterType, () => {
  if (filterCategoryId.value !== 'all') {
    const stillValid = availableFilterCategories.value.some(c => c.id === filterCategoryId.value)
    if (!stillValid) {
      filterCategoryId.value = 'all'
    }
  }
})

watch([selectedYear, selectedMonth], () => {
  fetchTransactions()
})

watch(dataVersion, () => {
  fetchFilterOptions()
  fetchTransactions()
})

onMounted(() => {
  fetchFilterOptions()
  fetchTransactions()
})
</script>

<template>
  <section class="space-y-4 font-body">
    <!-- Page Heading -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
          TRANSAKSI
        </h1>
        <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Riwayat pemasukan, pengeluaran, dan pindah dana.
        </p>
      </div>
      <button
        v-if="!isCurrentMonth"
        type="button"
        class="btn-brutal-sm border-black bg-emerald-400 hover:bg-emerald-500 px-3 py-1.5 text-black"
        @click="resetToCurrentMonth"
      >
        Bulan Ini
      </button>
    </div>

    <!-- Month Selector -->
    <div class="flex items-center justify-between rounded-xl border-3 border-black bg-yellow-300 px-2 py-1.5 text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
      <button
        type="button"
        aria-label="Bulan sebelumnya"
        class="flex h-8 w-8 items-center justify-center rounded-lg border-2 border-black bg-white text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
        @click="prevMonth"
      >
        <ChevronLeft class="h-4 w-4" :stroke-width="2.5" />
      </button>
      <span class="font-body text-sm font-semibold tracking-tight text-black">
        {{ monthLabel }}
      </span>
      <button
        type="button"
        aria-label="Bulan berikutnya"
        class="flex h-8 w-8 items-center justify-center rounded-lg border-2 border-black bg-white text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
        @click="nextMonth"
      >
        <ChevronRight class="h-4 w-4" :stroke-width="2.5" />
      </button>
    </div>

    <!-- Monthly Stat Widgets -->
    <div class="grid grid-cols-2 gap-3">
      <div class="stat-brutal bg-emerald-300 px-3.5 py-3">
        <p class="font-body text-xs font-medium text-black">
          Pemasukan
        </p>
        <div v-if="isLoading" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(monthSummary.income) }}
        </p>
      </div>
      <div class="stat-brutal bg-rose-300 px-3.5 py-3">
        <p class="font-body text-xs font-medium text-black">
          Pengeluaran
        </p>
        <div v-if="isLoading" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(monthSummary.expense) }}
        </p>
      </div>
    </div>

    <!-- Search + Filter Bar -->
    <div class="space-y-2.5">
      <div class="flex items-center gap-2">
        <div class="relative flex-1">
          <Search class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-gray-500" />
          <input
            v-model="searchQuery"
            type="search"
            placeholder="Cari catatan, tempat, kategori..."
            class="input-brutal-leading"
          >
        </div>

        <button
          type="button"
          class="btn-brutal-sm h-12 shrink-0 px-3.5"
          :class="
            showAdvancedFilters || filterAccountId !== 'all' || filterCategoryId !== 'all'
              ? 'border-black bg-blue-400 text-black'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white'
          "
          @click="showAdvancedFilters = !showAdvancedFilters"
        >
          <SlidersHorizontal class="h-4 w-4" />
          <span>Filter</span>
        </button>
      </div>

      <!-- Type Quick Pills -->
      <div class="flex flex-wrap items-center gap-1.5">
        <button
          v-for="tab in ([
            { value: 'all', label: 'Semua' },
            { value: 'expense', label: 'Keluar' },
            { value: 'income', label: 'Masuk' },
            { value: 'transfer', label: 'Transfer' },
            { value: 'debt', label: 'Hutang/Piutang' },
          ] as const)"
          :key="tab.value"
          type="button"
          class="pill-brutal px-3 py-1"
          :class="
            filterType === tab.value
              ? 'bg-emerald-300 font-medium text-black shadow-[2px_2px_0_0_#000]'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white hover:bg-yellow-100'
          "
          @click="filterType = tab.value"
        >
          {{ tab.label }}
        </button>

        <button
          v-if="hasActiveFilters"
          type="button"
          class="ml-auto inline-flex items-center gap-0.5 font-body text-xs font-semibold text-black dark:text-white underline"
          @click="clearFilters"
        >
          <X class="h-3.5 w-3.5" />
          Reset
        </button>
      </div>

      <!-- Expandable Account & Category Filters -->
      <div
        v-if="showAdvancedFilters"
        class="grid grid-cols-2 gap-2.5 rounded-2xl border-3 border-black bg-yellow-300 p-3 text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]"
      >
        <div>
          <label for="filter-account" class="mb-1 block font-body text-xs font-normal text-black">
            Akun
          </label>
          <select
            id="filter-account"
            v-model="filterAccountId"
            class="input-brutal border-black bg-white text-black"
          >
            <option value="all">
              Semua Akun
            </option>
            <option
              v-for="acc in accounts"
              :key="acc.id"
              :value="acc.id"
            >
              {{ acc.name }}{{ acc.is_archived ? ' (Arsip)' : '' }}
            </option>
          </select>
        </div>

        <div>
          <label for="filter-category" class="mb-1 block font-body text-xs font-normal text-black">
            Kategori
          </label>
          <select
            id="filter-category"
            v-model="filterCategoryId"
            class="input-brutal border-black bg-white text-black"
          >
            <option value="all">
              Semua Kategori
            </option>
            <option
              v-for="cat in availableFilterCategories"
              :key="cat.id"
              :value="cat.id"
            >
              {{ cat.name }}
            </option>
          </select>
        </div>
      </div>
    </div>

    <!-- Loading Skeletons -->
    <div v-if="isLoading" class="space-y-2.5 pt-1">
      <div class="h-3.5 w-36 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
      <div
        v-for="n in 4"
        :key="n"
        class="flex items-center justify-between rounded-xl border-2 border-black/20 bg-white dark:bg-gray-800 p-3"
      >
        <div class="flex items-center gap-2.5">
          <div class="h-9 w-9 animate-pulse rounded-xl bg-gray-200 dark:bg-gray-700" />
          <div class="space-y-1.5">
            <div class="h-3.5 w-28 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
            <div class="h-3 w-20 animate-pulse rounded bg-gray-100 dark:bg-gray-700" />
          </div>
        </div>
        <div class="h-4 w-20 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
      </div>
    </div>

    <!-- Empty State -->
    <div
      v-else-if="groupedTransactions.length === 0"
      class="card-brutal p-6 text-center"
    >
      <div class="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border-3 border-black bg-blue-300 text-black shadow-[3px_3px_0_0_#000]">
        <ArrowLeftRight class="h-5 w-5" />
      </div>
      <h2 class="mt-3 font-body text-base font-semibold tracking-tight text-black dark:text-white">
        {{ hasActiveFilters ? 'Tidak ada transaksi yang cocok' : 'Belum ada transaksi di bulan ini' }}
      </h2>
      <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
        {{
          hasActiveFilters
            ? 'Coba ubah atau reset filter pencarian kamu.'
            : 'Tekan tombol + di kanan bawah untuk mencatat transaksi.'
        }}
      </p>
    </div>

    <!-- Grouped Transaction List -->
    <div v-else class="space-y-4">
      <div
        v-for="group in groupedTransactions"
        :key="group.key"
        class="space-y-2"
      >
        <h2 class="px-0.5 font-body text-xs font-semibold tracking-tight text-gray-600 dark:text-gray-400">
          {{ group.label }}
        </h2>

        <div class="space-y-2">
          <button
            v-for="tx in group.items"
            :key="tx.id"
            type="button"
            class="flex w-full items-center justify-between gap-2.5 rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-900 px-3 py-2.5 text-left shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff] transition-all duration-100 hover:-translate-y-0.5 hover:bg-yellow-50 dark:hover:bg-gray-800 active:translate-y-0.5 active:shadow-none"
            @click="openDetail(tx)"
          >
            <div class="flex min-w-0 items-center gap-2.5">
              <div
                class="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border-2 border-black text-black"
                :class="getRowIconBg(tx)"
              >
                <ArrowDownLeft v-if="tx.type === 'income'" class="h-4 w-4" :stroke-width="2.5" />
                <ArrowUpRight v-else-if="tx.type === 'expense'" class="h-4 w-4" :stroke-width="2.5" />
                <ArrowLeftRight v-else-if="tx.type === 'transfer'" class="h-4 w-4" :stroke-width="2.5" />
                <HandCoins v-else class="h-4 w-4" :stroke-width="2.5" />
              </div>

              <div class="min-w-0">
                <div class="flex items-center gap-1.5">
                  <span
                    v-if="tx.category"
                    class="h-2.5 w-2.5 shrink-0 rounded-full border border-black"
                    :style="{ backgroundColor: tx.category.color || '#64748b' }"
                  />
                  <p class="truncate font-body text-sm font-medium text-black dark:text-white">
                    {{ getRowTitle(tx) }}
                  </p>
                  <span
                    v-if="tx.parent_transaction_id"
                    class="pill-brutal shrink-0 bg-blue-300 px-2 py-0 text-[10px] text-black"
                  >
                    Biaya Transfer
                  </span>
                </div>

                <div class="mt-0.5 flex flex-wrap items-center gap-1.5 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
                  <span class="truncate">{{ tx.account?.name || 'Akun' }} · {{ formatTime(tx.transaction_date) }}</span>
                  <span
                    v-if="tx.place"
                    class="pill-brutal max-w-[140px] bg-yellow-300 px-2 py-0 text-[10px] text-black"
                  >
                    <MapPin class="h-2.5 w-2.5 shrink-0" :stroke-width="2.5" />
                    <span class="truncate">{{ tx.place }}</span>
                  </span>
                  <span v-if="tx.note" class="truncate text-gray-500 dark:text-gray-400">— {{ tx.note }}</span>
                </div>
              </div>
            </div>

            <p
              class="shrink-0 font-body text-sm font-semibold tabular-nums"
              :class="getAmountColorClass(tx)"
            >
              {{ getAmountPrefix(tx) }}{{ formatCurrency(tx.amount) }}
            </p>
          </button>
        </div>
      </div>
    </div>

    <!-- Transaction Detail Modal -->
    <BaseModal
      :open="Boolean(detailTarget)"
      :title="detailTarget ? getRowTitle(detailTarget) : 'Detail Transaksi'"
      :subtitle="detailTarget ? formatDateTime(detailTarget.transaction_date) : ''"
      :accent="getDetailAccent(detailTarget)"
      @close="detailTarget = null"
    >
      <div v-if="detailTarget" class="space-y-3.5">
        <!-- Amount Card -->
        <div class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-4 text-center shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            {{ getTransactionTypeLabel(detailTarget.type) }}
          </p>
          <p
            class="mt-1 font-body text-2xl font-semibold tracking-tight tabular-nums"
            :class="getAmountColorClass(detailTarget)"
          >
            {{ getAmountPrefix(detailTarget) }}{{ formatCurrency(detailTarget.amount) }}
          </p>
          <div v-if="detailTarget.parent_transaction_id" class="mt-2">
            <span class="pill-brutal bg-blue-300 px-2.5 py-0.5 text-black">
              Biaya Admin Transfer
            </span>
          </div>
        </div>

        <!-- Metadata Breakdown -->
        <div class="space-y-2.5 rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-4 font-body text-xs shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          <div v-if="detailTarget.type === 'transfer'" class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Rute Transfer</span>
            <span class="pill-brutal bg-blue-300 px-2.5 py-0.5 font-medium text-black">
              {{ detailTarget.account?.name || 'Asal' }}
              <ArrowRight class="h-3 w-3" />
              {{ detailTarget.target_account?.name || 'Tujuan' }}
            </span>
          </div>

          <div v-else class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Akun</span>
            <span class="font-medium text-black dark:text-white">{{ detailTarget.account?.name || '-' }}</span>
          </div>

          <div v-if="linkedChildFee" class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Biaya Admin Terkait</span>
            <span class="font-semibold text-rose-700 dark:text-rose-300 tabular-nums">{{ formatCurrency(linkedChildFee.amount) }}</span>
          </div>

          <div v-if="detailTarget.category" class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Kategori</span>
            <span class="inline-flex items-center gap-1.5 font-medium text-black dark:text-white">
              <span
                class="h-2.5 w-2.5 rounded-full border border-black"
                :style="{ backgroundColor: detailTarget.category.color || '#64748b' }"
              />
              {{ detailTarget.category.name }}
            </span>
          </div>

          <div v-if="detailTarget.debt" class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Terkait Orang</span>
            <span class="font-medium text-black dark:text-white">{{ detailTarget.debt.person_name }}</span>
          </div>

          <div v-if="detailTarget.place" class="flex items-center justify-between gap-2">
            <span class="font-normal text-gray-600 dark:text-gray-400">Tempat</span>
            <span class="pill-brutal bg-yellow-300 px-2.5 py-0.5 font-medium text-black">
              <MapPin class="h-3 w-3 shrink-0" :stroke-width="2.5" />
              <span>{{ detailTarget.place }}</span>
            </span>
          </div>

          <div class="flex items-start justify-between gap-4">
            <span class="shrink-0 font-normal text-gray-600 dark:text-gray-400">Catatan</span>
            <span class="text-right font-normal text-black dark:text-white">{{ detailTarget.note || '—' }}</span>
          </div>
        </div>

        <!-- Delete Action -->
        <button
          type="button"
          class="btn-brutal w-full border-black bg-rose-400 hover:bg-rose-500 py-3 text-black"
          @click="promptDeleteFromDetail"
        >
          <Trash2 class="h-4 w-4" :stroke-width="2.5" />
          <span>Hapus Transaksi &amp; Kembalikan Saldo</span>
        </button>
      </div>
    </BaseModal>

    <!-- Delete Confirmation Modal -->
    <ConfirmModal
      :open="Boolean(deleteTarget)"
      title="Hapus Transaksi Ini?"
      :description="deleteTarget ? getDeleteDescription(deleteTarget) : ''"
      confirm-text="Ya, Hapus"
      variant="danger"
      :loading="isDeleting"
      @confirm="confirmDeleteTransaction"
      @cancel="deleteTarget = null"
    />
  </section>
</template>
