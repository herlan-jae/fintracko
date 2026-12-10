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
} = useFormatters()
const { dataVersion, openQuickAdd } = useFinanceState()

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
    const color = tx.category?.color ?? '#FFCB77'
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
    color: '#A88BF5',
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
    return 'bg-[#A6F48C]'
  }
  if (tx.type === 'expense') {
    return 'bg-[#FF7A59]'
  }
  if (tx.type === 'transfer') {
    return 'bg-[#83CEE8]'
  }
  return tx.debt?.type === 'receivable' ? 'bg-[#A6F48C]' : 'bg-[#FFB0F2]'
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
  catch {
    toast.error('Gagal memuat ringkasan beranda.')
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
  catch {
    toast.error('Gagal memuat arus kas bulanan.')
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
  <section class="space-y-3.5">
    <!-- Hero Net Worth Card (Lavender) -->
    <div class="nb-card bg-[#A88BF5] p-3.5">
      <div class="flex items-start justify-between gap-2">
        <div>
          <p class="text-[11px] font-bold uppercase tracking-wide text-[#18181B]/75">
            Kekayaan Bersih
          </p>
          <div v-if="isLoadingOverview" class="mt-1.5 h-8 w-44 animate-pulse rounded-xl bg-black/15" />
          <p
            v-else
            class="mt-0.5 font-display text-2xl font-extrabold tracking-tight text-[#18181B] tabular-nums"
          >
            {{ formatCurrency(netWorth) }}
          </p>
        </div>

        <button
          v-if="activeAccounts.length >= 2"
          type="button"
          class="nb-btn bg-[#83CEE8] px-2.5 py-1.5 text-[11px] text-[#18181B]"
          @click="openQuickAdd({ type: 'transfer' })"
        >
          <ArrowLeftRight class="h-3.5 w-3.5" :stroke-width="2.5" />
          <span>Transfer</span>
        </button>
      </div>

      <div class="mt-2.5 flex flex-wrap items-center gap-1.5">
        <NuxtLink
          to="/accounts"
          class="nb-pill bg-[#FFF07C] px-2.5 py-1 text-[11px] font-bold text-[#18181B] hover:brightness-95"
        >
          <Wallet class="h-3 w-3" :stroke-width="2.5" />
          <span v-if="isLoadingOverview">Uang Likuid: ...</span>
          <span v-else class="tabular-nums">Uang Likuid: {{ formatCurrency(totalLiquidCash) }}</span>
        </NuxtLink>
      </div>
    </div>

    <!-- Debt & Loan Position Cards (Compact 2-column grid) -->
    <div class="grid grid-cols-2 gap-2.5">
      <NuxtLink
        to="/debts"
        class="nb-card block bg-[#FF7A59] p-3 shadow-[2px_2px_0px_#18181B] transition hover:brightness-95 active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
      >
        <div class="flex items-center justify-between">
          <p class="text-[10px] font-bold uppercase tracking-wide text-[#18181B]/80">
            Hutang Aktif
          </p>
          <HandCoins class="h-3.5 w-3.5 text-[#18181B]" :stroke-width="2.5" />
        </div>
        <div v-if="isLoadingOverview" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
          {{ formatCurrency(totalOpenPayables) }}
        </p>
      </NuxtLink>

      <NuxtLink
        to="/debts"
        class="nb-card block bg-[#A6F48C] p-3 shadow-[2px_2px_0px_#18181B] transition hover:brightness-95 active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
      >
        <div class="flex items-center justify-between">
          <p class="text-[10px] font-bold uppercase tracking-wide text-[#18181B]/80">
            Piutang Aktif
          </p>
          <HandCoins class="h-3.5 w-3.5 text-[#18181B]" :stroke-width="2.5" />
        </div>
        <div v-if="isLoadingOverview" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/15" />
        <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
          {{ formatCurrency(totalOpenReceivables) }}
        </p>
      </NuxtLink>
    </div>

    <!-- Monthly Cash Flow & Category Breakdown -->
    <div class="space-y-2.5">
      <!-- Compact Month Selector Row -->
      <div class="flex items-center justify-between rounded-full border-2 border-[#18181B] bg-[#FFCB77] px-1.5 py-1">
        <button
          type="button"
          aria-label="Bulan sebelumnya"
          class="flex h-7 w-7 items-center justify-center rounded-full border-2 border-[#18181B] bg-white text-[#18181B] transition hover:bg-[#FFF07C]"
          @click="prevMonth"
        >
          <ChevronLeft class="h-3.5 w-3.5" :stroke-width="2.5" />
        </button>

        <div class="flex items-center gap-1.5">
          <span class="font-display text-xs font-extrabold text-[#18181B]">
            {{ monthLabel }}
          </span>
          <button
            v-if="!isCurrentMonth"
            type="button"
            class="nb-pill bg-white px-2 py-0.5 text-[10px] font-bold text-[#18181B]"
            @click="resetToCurrentMonth"
          >
            Bulan Ini
          </button>
        </div>

        <button
          type="button"
          aria-label="Bulan berikutnya"
          class="flex h-7 w-7 items-center justify-center rounded-full border-2 border-[#18181B] bg-white text-[#18181B] transition hover:bg-[#FFF07C]"
          @click="nextMonth"
        >
          <ChevronRight class="h-3.5 w-3.5" :stroke-width="2.5" />
        </button>
      </div>

      <!-- Income vs Expense Compact Cards -->
      <div class="grid grid-cols-2 gap-2.5">
        <div class="nb-card bg-[#A6F48C]/45 p-3">
          <div class="flex items-center gap-1.5">
            <span class="flex h-5 w-5 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#A6F48C]">
              <ArrowDownLeft class="h-3 w-3 text-[#18181B]" :stroke-width="2.75" />
            </span>
            <p class="text-[11px] font-bold text-[#18181B]">
              Pemasukan
            </p>
          </div>
          <div v-if="isLoadingMonthly" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/10" />
          <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
            {{ formatCurrency(monthlyIncome) }}
          </p>
        </div>

        <div class="nb-card bg-[#FF7A59]/35 p-3">
          <div class="flex items-center gap-1.5">
            <span class="flex h-5 w-5 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FF7A59]">
              <ArrowUpRight class="h-3 w-3 text-[#18181B]" :stroke-width="2.75" />
            </span>
            <p class="text-[11px] font-bold text-[#18181B]">
              Pengeluaran
            </p>
          </div>
          <div v-if="isLoadingMonthly" class="mt-1.5 h-5 w-24 animate-pulse rounded-lg bg-black/10" />
          <p v-else class="mt-1 font-display text-base font-extrabold text-[#18181B] tabular-nums">
            {{ formatCurrency(monthlyExpense) }}
          </p>
        </div>
      </div>

      <!-- Expense Category Breakdown -->
      <div class="nb-card bg-white p-3.5">
        <div class="mb-2.5 flex items-center justify-between gap-2">
          <div class="flex items-center gap-1.5">
            <span class="flex h-6 w-6 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FFB0F2]">
              <PieChart class="h-3.5 w-3.5 text-[#18181B]" :stroke-width="2.5" />
            </span>
            <h2 class="font-display text-xs font-extrabold uppercase tracking-wide text-[#18181B]">
              Rincian Pengeluaran
            </h2>
          </div>
          <span
            v-if="!isLoadingMonthly && (monthlyIncome > 0 || monthlyExpense > 0)"
            class="nb-pill px-2 py-0.5 text-[10px] font-bold text-[#18181B] tabular-nums"
            :class="monthlyNet >= 0 ? 'bg-[#A6F48C]' : 'bg-[#FF7A59]'"
          >
            {{ monthlyNet >= 0 ? '+' : '' }}{{ formatCurrency(monthlyNet) }}
          </span>
        </div>

        <div v-if="isLoadingMonthly" class="space-y-2.5">
          <div v-for="n in 3" :key="n" class="space-y-1">
            <div class="flex justify-between">
              <div class="h-3 w-20 animate-pulse rounded bg-zinc-200" />
              <div class="h-3 w-16 animate-pulse rounded bg-zinc-200" />
            </div>
            <div class="h-3 w-full animate-pulse rounded-full bg-zinc-100" />
          </div>
        </div>

        <p
          v-else-if="expenseBreakdown.length === 0"
          class="py-2 text-center text-xs text-zinc-500"
        >
          Belum ada pengeluaran di {{ monthLabel }}.
        </p>

        <div v-else class="space-y-2">
          <div
            v-for="item in expenseBreakdown"
            :key="item.key"
            class="space-y-1"
          >
            <div class="flex items-center justify-between gap-2 text-[11px]">
              <div class="flex min-w-0 items-center gap-1.5">
                <span
                  class="h-2.5 w-2.5 shrink-0 rounded-full border border-[#18181B]"
                  :style="{ backgroundColor: item.color }"
                />
                <span class="truncate font-bold text-[#18181B]">{{ item.name }}</span>
              </div>
              <span class="shrink-0 font-bold text-[#18181B] tabular-nums">
                {{ formatCurrency(item.amount) }}
                <span class="font-medium text-zinc-500">({{ item.percent }}%)</span>
              </span>
            </div>

            <div class="h-3 w-full overflow-hidden rounded-full border-2 border-[#18181B] bg-[#FAF8F5]">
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
      </div>
    </div>

    <!-- Recent Transactions -->
    <div class="space-y-2">
      <div class="flex items-center justify-between">
        <h2 class="font-display text-sm font-extrabold text-[#18181B]">
          Transaksi Terbaru
        </h2>
        <NuxtLink
          to="/transactions"
          class="nb-pill bg-[#FFF07C] px-2.5 py-0.5 text-[11px] font-bold text-[#18181B] hover:brightness-95"
        >
          <span>Lihat Semua</span>
          <ArrowRight class="h-3 w-3" :stroke-width="2.5" />
        </NuxtLink>
      </div>

      <div v-if="isLoadingOverview" class="space-y-2">
        <div
          v-for="n in 3"
          :key="n"
          class="nb-card flex items-center justify-between p-3"
        >
          <div class="flex items-center gap-2.5">
            <div class="h-8 w-8 animate-pulse rounded-full bg-zinc-200" />
            <div class="space-y-1">
              <div class="h-3 w-24 animate-pulse rounded bg-zinc-200" />
              <div class="h-2.5 w-16 animate-pulse rounded bg-zinc-100" />
            </div>
          </div>
          <div class="h-3.5 w-16 animate-pulse rounded bg-zinc-200" />
        </div>
      </div>

      <div
        v-else-if="recentTransactions.length === 0"
        class="nb-card bg-white p-4 text-center"
      >
        <p class="text-xs font-semibold text-zinc-600">
          Belum ada transaksi. Tekan tombol <strong>+</strong> untuk mulai mencatat!
        </p>
      </div>

      <div v-else class="space-y-1.5">
        <NuxtLink
          v-for="tx in recentTransactions"
          :key="tx.id"
          to="/transactions"
          class="flex items-center justify-between gap-2.5 rounded-2xl border-2 border-[#18181B] bg-white px-3 py-2.5 transition hover:bg-[#FFF07C]/30"
        >
          <div class="flex min-w-0 items-center gap-2.5">
            <div
              class="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border-2 border-[#18181B] text-[#18181B]"
              :class="getRecentIconBg(tx)"
            >
              <ArrowDownLeft v-if="tx.type === 'income'" class="h-3.5 w-3.5" :stroke-width="2.5" />
              <ArrowUpRight v-else-if="tx.type === 'expense'" class="h-3.5 w-3.5" :stroke-width="2.5" />
              <ArrowLeftRight v-else-if="tx.type === 'transfer'" class="h-3.5 w-3.5" :stroke-width="2.5" />
              <HandCoins v-else class="h-3.5 w-3.5" :stroke-width="2.5" />
            </div>

            <div class="min-w-0">
              <p class="truncate text-xs font-bold text-[#18181B]">
                {{ getRecentTitle(tx) }}
              </p>
              <div class="mt-0.5 flex flex-wrap items-center gap-1.5 text-[10px] font-medium text-zinc-500">
                <span class="truncate">{{ tx.account?.name || 'Akun' }} · {{ formatDate(tx.transaction_date) }}</span>
                <span
                  v-if="tx.place"
                  class="inline-flex max-w-[130px] items-center gap-0.5 truncate rounded-full border border-[#18181B] bg-[#FFF07C] px-1.5 py-0.5 text-[9px] font-bold text-[#18181B]"
                >
                  <MapPin class="h-2.5 w-2.5 shrink-0" :stroke-width="2.5" />
                  <span class="truncate">{{ tx.place }}</span>
                </span>
              </div>
            </div>
          </div>

          <p
            class="shrink-0 font-display text-xs font-extrabold tabular-nums"
            :class="
              getRecentPrefix(tx) === '+'
                ? 'text-emerald-700'
                : getRecentPrefix(tx) === '-'
                  ? 'text-rose-700'
                  : 'text-[#18181B]'
            "
          >
            {{ getRecentPrefix(tx) }}{{ formatCurrency(tx.amount) }}
          </p>
        </NuxtLink>
      </div>
    </div>
  </section>
</template>
