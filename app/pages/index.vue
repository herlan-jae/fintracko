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
  PieChart,
  Wallet,
} from 'lucide-vue-next'
import type { Account, Category, Database, Debt, Transaction } from '~/types/database.types'

interface MonthlyCashflowTx {
  id: string
  type: Transaction['type']
  amount: number
  category_id: string | null
  category: Pick<Category, 'id' | 'name' | 'color'> | null
}

interface RecentTx extends Transaction {
  account: Pick<Account, 'id' | 'name' | 'type'> | null
  target_account: Pick<Account, 'id' | 'name' | 'type'> | null
  category: Pick<Category, 'id' | 'name' | 'color' | 'type'> | null
  debt: Pick<Debt, 'id' | 'person_name' | 'type'> | null
}

interface ExpenseCategoryStat {
  key: string
  name: string
  color: string
  amount: number
  percent: number
}

const supabase = useSupabaseClient<Database>()
const toast = useToast()
const {
  formatCurrency,
  formatDate,
  formatMonthYear,
  getTransactionTypeLabel,
  getFriendlyErrorMessage,
} = useFormatters()
const { dataVersion, openQuickAdd } = useFinanceState()
const { displayName, avatarInitial } = useProfile()

const now = new Date()
const selectedYear = ref(now.getFullYear())
const selectedMonth = ref(now.getMonth())

const isLoadingOverview = ref(true)
const isLoadingMonthly = ref(true)

const activeAccounts = ref<Account[]>([])
const openDebts = ref<Debt[]>([])
const recentTransactions = ref<RecentTx[]>([])
const monthlyTransactions = ref<MonthlyCashflowTx[]>([])

const isCurrentMonth = computed(
  () => selectedYear.value === now.getFullYear() && selectedMonth.value === now.getMonth(),
)

const monthLabel = computed(() => formatMonthYear(selectedYear.value, selectedMonth.value))

const totalLiquidCash = computed(() =>
  activeAccounts.value.reduce((sum, acc) => sum + Number(acc.current_balance || 0), 0),
)

const totalOpenPayables = computed(() =>
  openDebts.value
    .filter(d => d.type === 'payable')
    .reduce((sum, d) => sum + Number(d.remaining_amount || 0), 0),
)

const totalOpenReceivables = computed(() =>
  openDebts.value
    .filter(d => d.type === 'receivable')
    .reduce((sum, d) => sum + Number(d.remaining_amount || 0), 0),
)

const netWorth = computed(
  () => totalLiquidCash.value + totalOpenReceivables.value - totalOpenPayables.value,
)

const monthlyIncome = computed(() =>
  monthlyTransactions.value
    .filter(tx => tx.type === 'income')
    .reduce((sum, tx) => sum + Number(tx.amount || 0), 0),
)

const monthlyExpense = computed(() =>
  monthlyTransactions.value
    .filter(tx => tx.type === 'expense')
    .reduce((sum, tx) => sum + Number(tx.amount || 0), 0),
)

const monthlyNet = computed(() => monthlyIncome.value - monthlyExpense.value)

const expenseBreakdown = computed<ExpenseCategoryStat[]>(() => {
  const total = monthlyExpense.value
  if (total <= 0) {
    return []
  }

  const bucket = new Map<string, { name: string; color: string; amount: number }>()
  for (const tx of monthlyTransactions.value) {
    if (tx.type !== 'expense') {
      continue
    }
    const key = tx.category_id ?? '__uncategorized__'
    const name = tx.category?.name ?? 'Tanpa Kategori'
    const color = tx.category?.color ?? '#FDBA74'
    const existing = bucket.get(key)
    if (existing) {
      existing.amount += Number(tx.amount || 0)
    }
    else {
      bucket.set(key, { name, color, amount: Number(tx.amount || 0) })
    }
  }

  const sorted = Array.from(bucket.entries())
    .map(([key, item]) => ({
      key,
      name: item.name,
      color: item.color,
      amount: item.amount,
      percent: Math.max(1, Math.round((item.amount / total) * 100)),
    }))
    .sort((a, b) => b.amount - a.amount)

  if (sorted.length <= 5) {
    return sorted
  }

  const topFour = sorted.slice(0, 4)
  const othersAmount = sorted.slice(4).reduce((sum, item) => sum + item.amount, 0)
  topFour.push({
    key: '__others__',
    name: 'Lainnya',
    color: '#D8B4FE',
    amount: othersAmount,
    percent: Math.max(1, Math.round((othersAmount / total) * 100)),
  })
  return topFour
})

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

function getRecentTitle(tx: RecentTx): string {
  if (tx.type === 'transfer') {
    return `${tx.account?.name ?? 'Akun'} → ${tx.target_account?.name ?? 'Tujuan'}`
  }
  if (tx.type === 'debt_open') {
    const who = tx.debt?.person_name ? ` — ${tx.debt.person_name}` : ''
    return tx.debt?.type === 'receivable' ? `Pinjamkan${who}` : `Pinjam${who}`
  }
  if (tx.type === 'debt_settlement') {
    const who = tx.debt?.person_name ? ` — ${tx.debt.person_name}` : ''
    return tx.debt?.type === 'receivable' ? `Terima Cicilan${who}` : `Bayar Hutang${who}`
  }
  return tx.category?.name || getTransactionTypeLabel(tx.type)
}

function getRecentIconBg(tx: RecentTx): string {
  if (tx.type === 'income') {
    return 'bg-emerald-300'
  }
  if (tx.type === 'expense') {
    return 'bg-rose-300'
  }
  if (tx.type === 'transfer') {
    return 'bg-blue-300'
  }
  return tx.debt?.type === 'receivable' ? 'bg-emerald-300' : 'bg-purple-300'
}

function getRecentPrefix(tx: RecentTx): string {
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

async function fetchOverview() {
  isLoadingOverview.value = true
  try {
    const [accountsRes, debtsRes, recentRes] = await Promise.all([
      supabase
        .from('accounts')
        .select('*')
        .eq('is_archived', false),
      supabase
        .from('debts')
        .select('*')
        .eq('status', 'open'),
      supabase
        .from('transactions')
        .select(`
          *,
          account:accounts!transactions_account_id_fkey(id, name, type),
          target_account:accounts!transactions_target_account_id_fkey(id, name, type),
          category:categories!transactions_category_id_fkey(id, name, color, type),
          debt:debts!transactions_debt_id_fkey(id, person_name, type)
        `)
        .order('transaction_date', { ascending: false })
        .order('created_at', { ascending: false })
        .limit(5),
    ])

    if (accountsRes.error) {
      throw accountsRes.error
    }
    if (debtsRes.error) {
      throw debtsRes.error
    }
    if (recentRes.error) {
      throw recentRes.error
    }

    activeAccounts.value = accountsRes.data ?? []
    openDebts.value = debtsRes.data ?? []
    recentTransactions.value = (recentRes.data ?? []) as RecentTx[]
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat ringkasan beranda.'))
  }
  finally {
    isLoadingOverview.value = false
  }
}

async function fetchMonthlyCashflow() {
  isLoadingMonthly.value = true
  try {
    const startOfMonth = new Date(selectedYear.value, selectedMonth.value, 1, 0, 0, 0, 0).toISOString()
    const startOfNextMonth = new Date(selectedYear.value, selectedMonth.value + 1, 1, 0, 0, 0, 0).toISOString()

    const { data, error } = await supabase
      .from('transactions')
      .select(`
        id,
        type,
        amount,
        category_id,
        category:categories!transactions_category_id_fkey(id, name, color)
      `)
      .in('type', ['income', 'expense'])
      .gte('transaction_date', startOfMonth)
      .lt('transaction_date', startOfNextMonth)

    if (error) {
      throw error
    }

    monthlyTransactions.value = (data ?? []) as MonthlyCashflowTx[]
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat arus kas bulanan.'))
  }
  finally {
    isLoadingMonthly.value = false
  }
}

watch([selectedYear, selectedMonth], () => {
  fetchMonthlyCashflow()
})

watch(dataVersion, () => {
  fetchOverview()
  fetchMonthlyCashflow()
})

onMounted(() => {
  fetchOverview()
  fetchMonthlyCashflow()
})
</script>

<template>
  <section class="space-y-5 font-body">
    <!-- Page Heading & Personalized Greeting -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
          {{ displayName ? `HALO, ${displayName}` : 'BERANDA' }}
        </h1>
        <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Ringkasan kondisi keuanganmu hari ini.
        </p>
      </div>

      <span
        v-if="displayName"
        class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border-3 border-black bg-yellow-300 font-heading text-sm font-black text-black shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff]"
      >
        {{ avatarInitial }}
      </span>
    </div>

    <!-- Hero Net Worth Banner (Deeper Pastel Purple + 8px hard shadow) -->
    <div class="rounded-2xl border-4 border-black bg-purple-300 p-4 text-black shadow-[8px_8px_0_0_#000] dark:shadow-[8px_8px_0_0_#fff]">
      <div class="flex items-start justify-between gap-2">
        <div>
          <p class="font-body text-xs font-medium text-black/80">
            Kekayaan Bersih
          </p>
          <div v-if="isLoadingOverview" class="mt-1.5 h-8 w-44 animate-pulse rounded-xl bg-black/15" />
          <p
            v-else
            class="mt-1 font-body text-3xl font-semibold tracking-tight text-black tabular-nums"
          >
            {{ formatCurrency(netWorth) }}
          </p>
        </div>

        <button
          v-if="activeAccounts.length >= 2"
          type="button"
          class="btn-brutal-sm border-black bg-blue-400 hover:bg-blue-500 px-3 py-2 text-black"
          @click="openQuickAdd({ type: 'transfer' })"
        >
          <ArrowLeftRight class="h-3.5 w-3.5" :stroke-width="2.5" />
          <span>Transfer</span>
        </button>
      </div>

      <div class="mt-3 flex flex-wrap items-center gap-2">
        <NuxtLink
          to="/accounts"
          class="pill-brutal bg-yellow-300 hover:bg-amber-400 px-3 py-1 font-medium text-black shadow-[2px_2px_0_0_#000]"
        >
          <Wallet class="h-3.5 w-3.5" :stroke-width="2.25" />
          <span v-if="isLoadingOverview">Uang Likuid: ...</span>
          <span v-else class="tabular-nums">Uang Likuid: {{ formatCurrency(totalLiquidCash) }}</span>
        </NuxtLink>
      </div>
    </div>

    <!-- Debt & Loan Stat Widgets (border-3, 4px shadow) -->
    <div class="grid grid-cols-2 gap-3">
      <NuxtLink
        to="/debts"
        class="stat-brutal block bg-rose-300 p-3.5 hover:-translate-y-0.5 active:translate-y-0.5 active:shadow-none"
      >
        <div class="flex items-center justify-between">
          <span class="font-body text-xs font-medium text-black">Hutang Aktif</span>
          <HandCoins class="h-4 w-4 text-black" :stroke-width="2.25" />
        </div>
        <div v-if="isLoadingOverview" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1.5 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(totalOpenPayables) }}
        </p>
        <p class="mt-0.5 font-body text-[11px] font-normal text-black/75">
          Perlu dibayar
        </p>
      </NuxtLink>

      <NuxtLink
        to="/debts"
        class="stat-brutal block bg-emerald-300 p-3.5 hover:-translate-y-0.5 active:translate-y-0.5 active:shadow-none"
      >
        <div class="flex items-center justify-between">
          <span class="font-body text-xs font-medium text-black">Piutang Aktif</span>
          <HandCoins class="h-4 w-4 text-black" :stroke-width="2.25" />
        </div>
        <div v-if="isLoadingOverview" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1.5 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
          {{ formatCurrency(totalOpenReceivables) }}
        </p>
        <p class="mt-0.5 font-body text-[11px] font-normal text-black/75">
          Menunggu dibayar
        </p>
      </NuxtLink>
    </div>

    <!-- Monthly Cash Flow & Category Breakdown -->
    <div class="space-y-3">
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

        <div class="flex items-center gap-2">
          <span class="font-body text-sm font-semibold tracking-tight text-black">
            {{ monthLabel }}
          </span>
          <button
            v-if="!isCurrentMonth"
            type="button"
            class="pill-brutal bg-white px-2.5 py-0.5 text-[11px] font-medium text-black"
            @click="resetToCurrentMonth"
          >
            Bulan Ini
          </button>
        </div>

        <button
          type="button"
          aria-label="Bulan berikutnya"
          class="flex h-8 w-8 items-center justify-center rounded-lg border-2 border-black bg-white text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
          @click="nextMonth"
        >
          <ChevronRight class="h-4 w-4" :stroke-width="2.5" />
        </button>
      </div>

      <!-- Income vs Expense Stat Widgets -->
      <div class="grid grid-cols-2 gap-3">
        <div class="stat-brutal bg-emerald-300 p-3.5">
          <div class="flex items-center gap-1.5">
            <span class="flex h-6 w-6 items-center justify-center rounded-lg border-2 border-black bg-white">
              <ArrowDownLeft class="h-3.5 w-3.5 text-black" :stroke-width="2.5" />
            </span>
            <span class="font-body text-xs font-medium text-black">Pemasukan</span>
          </div>
          <div v-if="isLoadingMonthly" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
          <p v-else class="mt-1.5 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
            {{ formatCurrency(monthlyIncome) }}
          </p>
        </div>

        <div class="stat-brutal bg-rose-300 p-3.5">
          <div class="flex items-center gap-1.5">
            <span class="flex h-6 w-6 items-center justify-center rounded-lg border-2 border-black bg-white">
              <ArrowUpRight class="h-3.5 w-3.5 text-black" :stroke-width="2.5" />
            </span>
            <span class="font-body text-xs font-medium text-black">Pengeluaran</span>
          </div>
          <div v-if="isLoadingMonthly" class="mt-2 h-6 w-24 animate-pulse rounded-lg bg-black/15" />
          <p v-else class="mt-1.5 font-body text-lg font-semibold tracking-tight text-black tabular-nums">
            {{ formatCurrency(monthlyExpense) }}
          </p>
        </div>
      </div>

      <!-- Expense Category Breakdown Section Card -->
      <section class="card-brutal p-4">
        <div class="mb-3 flex items-center justify-between gap-2 border-b-4 border-black dark:border-white pb-2.5">
          <div class="flex items-center gap-2">
            <span class="flex h-7 w-7 items-center justify-center rounded-lg border-2 border-black bg-orange-300 text-black">
              <PieChart class="h-4 w-4" :stroke-width="2.25" />
            </span>
            <h2 class="font-body text-base font-semibold tracking-tight text-black dark:text-white">
              Rincian Pengeluaran
            </h2>
          </div>
          <span
            v-if="!isLoadingMonthly && (monthlyIncome > 0 || monthlyExpense > 0)"
            class="pill-brutal px-2.5 py-0.5 text-[11px] font-medium text-black tabular-nums"
            :class="monthlyNet >= 0 ? 'bg-emerald-300' : 'bg-rose-300'"
          >
            {{ monthlyNet >= 0 ? '+' : '' }}{{ formatCurrency(monthlyNet) }}
          </span>
        </div>

        <div v-if="isLoadingMonthly" class="space-y-3">
          <div v-for="n in 3" :key="n" class="space-y-1.5">
            <div class="flex justify-between">
              <div class="h-3 w-24 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
              <div class="h-3 w-20 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
            </div>
            <div class="h-3 w-full animate-pulse rounded-full bg-gray-100 dark:bg-gray-700" />
          </div>
        </div>

        <p
          v-else-if="expenseBreakdown.length === 0"
          class="py-3 text-center font-body text-xs font-normal text-gray-600 dark:text-gray-400"
        >
          Belum ada pengeluaran di {{ monthLabel }}.
        </p>

        <div v-else class="space-y-2.5">
          <div
            v-for="item in expenseBreakdown"
            :key="item.key"
            class="space-y-1"
          >
            <div class="flex items-center justify-between gap-2 font-body text-xs">
              <div class="flex min-w-0 items-center gap-1.5">
                <span
                  class="h-3 w-3 shrink-0 rounded-full border-2 border-black"
                  :style="{ backgroundColor: item.color }"
                />
                <span class="truncate font-medium text-black dark:text-white">{{ item.name }}</span>
              </div>
              <span class="shrink-0 font-semibold text-black dark:text-white tabular-nums">
                {{ formatCurrency(item.amount) }}
                <span class="font-normal text-gray-600 dark:text-gray-400">({{ item.percent }}%)</span>
              </span>
            </div>

            <div class="h-3 w-full overflow-hidden rounded-full border-2 border-black dark:border-white bg-amber-50 dark:bg-gray-900">
              <div
                class="h-full rounded-full transition-all duration-300"
                :style="{
                  width: `${item.percent}%`,
                  backgroundColor: item.color,
                }"
              />
            </div>
          </div>
        </div>
      </section>
    </div>

    <!-- Recent Transactions -->
    <section class="space-y-2.5">
      <div class="flex items-center justify-between">
        <h2 class="font-body text-base font-semibold tracking-tight text-black dark:text-white">
          Transaksi Terbaru
        </h2>
        <NuxtLink
          to="/transactions"
          class="btn-brutal-sm border-black bg-yellow-300 hover:bg-amber-400 px-3 py-1 text-black"
        >
          <span>Lihat Semua</span>
          <ArrowRight class="h-3.5 w-3.5" :stroke-width="2.5" />
        </NuxtLink>
      </div>

      <div v-if="isLoadingOverview" class="space-y-2">
        <div
          v-for="n in 3"
          :key="n"
          class="flex items-center justify-between rounded-xl border-2 border-black/20 bg-white dark:bg-gray-800 p-3"
        >
          <div class="flex items-center gap-2.5">
            <div class="h-9 w-9 animate-pulse rounded-xl bg-gray-200 dark:bg-gray-700" />
            <div class="space-y-1">
              <div class="h-3 w-24 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
              <div class="h-2.5 w-16 animate-pulse rounded bg-gray-100 dark:bg-gray-700" />
            </div>
          </div>
          <div class="h-3.5 w-16 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
        </div>
      </div>

      <div
        v-else-if="recentTransactions.length === 0"
        class="card-brutal p-5 text-center"
      >
        <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Belum ada transaksi. Tekan tombol <strong class="font-semibold text-black dark:text-white">+</strong> di kanan bawah untuk mulai mencatat.
        </p>
      </div>

      <div v-else class="space-y-2">
        <NuxtLink
          v-for="tx in recentTransactions"
          :key="tx.id"
          to="/transactions"
          class="flex items-center justify-between gap-2.5 rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-900 px-3 py-2.5 shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff] transition-all duration-100 hover:-translate-y-0.5 hover:bg-yellow-50 dark:hover:bg-gray-800"
        >
          <div class="flex min-w-0 items-center gap-2.5">
            <div
              class="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border-2 border-black text-black"
              :class="getRecentIconBg(tx)"
            >
              <ArrowDownLeft v-if="tx.type === 'income'" class="h-4 w-4" :stroke-width="2.5" />
              <ArrowUpRight v-else-if="tx.type === 'expense'" class="h-4 w-4" :stroke-width="2.5" />
              <ArrowLeftRight v-else-if="tx.type === 'transfer'" class="h-4 w-4" :stroke-width="2.5" />
              <HandCoins v-else class="h-4 w-4" :stroke-width="2.5" />
            </div>

            <div class="min-w-0">
              <p class="truncate font-body text-sm font-medium text-black dark:text-white">
                {{ getRecentTitle(tx) }}
              </p>
              <div class="mt-0.5 flex flex-wrap items-center gap-1.5 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
                <span class="truncate">{{ tx.account?.name || 'Akun' }} · {{ formatDate(tx.transaction_date) }}</span>
                <span
                  v-if="tx.place"
                  class="pill-brutal max-w-[130px] bg-yellow-300 px-2 py-0 text-[10px] text-black"
                >
                  <MapPin class="h-2.5 w-2.5 shrink-0" :stroke-width="2.5" />
                  <span class="truncate">{{ tx.place }}</span>
                </span>
              </div>
            </div>
          </div>

          <p
            class="shrink-0 font-body text-sm font-semibold tabular-nums"
            :class="
              getRecentPrefix(tx) === '+'
                ? 'text-emerald-700 dark:text-emerald-300'
                : getRecentPrefix(tx) === '-'
                  ? 'text-rose-700 dark:text-rose-300'
                  : 'text-black dark:text-white'
            "
          >
            {{ getRecentPrefix(tx) }}{{ formatCurrency(tx.amount) }}
          </p>
        </NuxtLink>
      </div>
    </section>
  </section>
</template>
