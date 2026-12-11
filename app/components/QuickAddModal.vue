<script setup lang="ts">
import { ArrowDownLeft, ArrowLeftRight, ArrowUpRight, Info, Loader2, MapPin, Wallet } from 'lucide-vue-next'
import type { Account, Category, Database } from '~/types/database.types'

type QuickAddType = 'expense' | 'income' | 'transfer'

const supabase = useSupabaseClient<Database>()
const toast = useToast()
const {
  formatCurrency,
  formatNumberInput,
  parseNumberInput,
  toLocalDateTimeInput,
  getAccountTypeLabel,
  getFriendlyErrorMessage,
} = useFormatters()
const { isQuickAddOpen, quickAddPreset, closeQuickAdd, notifyDataChanged } = useFinanceState()

const amountInputRef = ref<HTMLInputElement | null>(null)
const isFetchingOptions = ref(false)
const isSubmitting = ref(false)
const formError = ref<string | null>(null)

const accounts = ref<Account[]>([])
const categories = ref<Category[]>([])

const amountDisplay = ref('')
const feeDisplay = ref('')
const txType = ref<QuickAddType>('expense')
const selectedAccountId = ref('')
const selectedTargetAccountId = ref('')
const selectedCategoryId = ref<string | null>(null)
const transactionDate = ref('')
const note = ref('')
const place = ref('')

const modalAccent = computed(() => {
  if (txType.value === 'income') {
    return 'mint' as const
  }
  if (txType.value === 'transfer') {
    return 'sky' as const
  }
  return 'coral' as const
})

const filteredCategories = computed(() =>
  categories.value.filter(cat => cat.type === txType.value && !cat.is_system),
)

const targetAccounts = computed(() =>
  accounts.value.filter(acc => acc.id !== selectedAccountId.value),
)

const sourceAccount = computed(() =>
  accounts.value.find(acc => acc.id === selectedAccountId.value) ?? null,
)

const numericAmount = computed(() => parseNumberInput(amountDisplay.value))
const numericFee = computed(() => parseNumberInput(feeDisplay.value))
const totalTransferDeduction = computed(() => numericAmount.value + numericFee.value)

function ensureValidTargetAccount() {
  if (txType.value !== 'transfer') {
    return
  }
  const available = targetAccounts.value
  if (available.length === 0) {
    selectedTargetAccountId.value = ''
    return
  }
  const stillValid = available.some(a => a.id === selectedTargetAccountId.value)
  if (!stillValid) {
    selectedTargetAccountId.value = available[0]!.id
  }
}

function resetForm() {
  amountDisplay.value = ''
  feeDisplay.value = ''
  txType.value = quickAddPreset.value?.type ?? 'expense'
  selectedCategoryId.value = null
  transactionDate.value = toLocalDateTimeInput(new Date())
  note.value = ''
  place.value = ''
  formError.value = null
}

async function fetchOptions() {
  isFetchingOptions.value = true
  try {
    const [accountsRes, categoriesRes] = await Promise.all([
      supabase
        .from('accounts')
        .select('*')
        .eq('is_archived', false)
        .order('created_at', { ascending: true }),
      supabase
        .from('categories')
        .select('*')
        .order('name', { ascending: true }),
    ])

    if (accountsRes.error) {
      throw accountsRes.error
    }
    if (categoriesRes.error) {
      throw categoriesRes.error
    }

    accounts.value = accountsRes.data ?? []
    categories.value = categoriesRes.data ?? []

    if (accounts.value.length > 0) {
      const presetAccId = quickAddPreset.value?.accountId
      if (presetAccId && accounts.value.some(a => a.id === presetAccId)) {
        selectedAccountId.value = presetAccId
      }
      else if (!accounts.value.some(a => a.id === selectedAccountId.value)) {
        selectedAccountId.value = accounts.value[0]!.id
      }
    }
    else {
      selectedAccountId.value = ''
    }

    ensureValidTargetAccount()
  }
  catch (err) {
    formError.value = getFriendlyErrorMessage(err, 'Gagal memuat daftar akun dan kategori.')
  }
  finally {
    isFetchingOptions.value = false
  }
}

watch(txType, () => {
  selectedCategoryId.value = null
  place.value = ''
  formError.value = null
  ensureValidTargetAccount()
})

watch(selectedAccountId, () => {
  ensureValidTargetAccount()
})

watch(isQuickAddOpen, async (open) => {
  if (open) {
    resetForm()
    await fetchOptions()
    await nextTick()
    amountInputRef.value?.focus()
  }
  else {
    place.value = ''
  }
})

function handleAmountInput(event: Event) {
  const target = event.target as HTMLInputElement
  amountDisplay.value = formatNumberInput(target.value)
}

function handleFeeInput(event: Event) {
  const target = event.target as HTMLInputElement
  feeDisplay.value = formatNumberInput(target.value)
}

async function handleSubmit() {
  formError.value = null

  if (numericAmount.value <= 0) {
    formError.value = 'Masukkan nominal lebih dari Rp 0.'
    amountInputRef.value?.focus()
    return
  }

  if (!selectedAccountId.value) {
    formError.value = txType.value === 'transfer'
      ? 'Pilih akun asal terlebih dahulu.'
      : 'Pilih akun terlebih dahulu.'
    return
  }

  if (txType.value === 'transfer') {
    if (!selectedTargetAccountId.value) {
      formError.value = 'Pilih akun tujuan terlebih dahulu (minimal perlu 2 akun aktif).'
      return
    }
    if (selectedTargetAccountId.value === selectedAccountId.value) {
      formError.value = 'Akun asal dan akun tujuan tidak boleh sama.'
      return
    }
  }

  isSubmitting.value = true
  try {
    const isoDate = transactionDate.value
      ? new Date(transactionDate.value).toISOString()
      : new Date().toISOString()

    if (txType.value === 'transfer') {
      const { error } = await supabase.rpc('record_transaction', {
        p_type: 'transfer',
        p_amount: numericAmount.value,
        p_account_id: selectedAccountId.value,
        p_target_account_id: selectedTargetAccountId.value,
        p_fee_amount: numericFee.value,
        p_transaction_date: isoDate,
        p_note: note.value.trim() || null,
      })

      if (error) {
        formError.value = getFriendlyErrorMessage(error, 'Gagal mencatat transfer.')
        return
      }

      toast.success(
        numericFee.value > 0
          ? `Transfer ${formatCurrency(numericAmount.value)} + biaya admin ${formatCurrency(numericFee.value)} dicatat.`
          : `Transfer ${formatCurrency(numericAmount.value)} berhasil dicatat.`,
      )
    }
    else {
      const { error } = await supabase.rpc('record_transaction', {
        p_type: txType.value,
        p_amount: numericAmount.value,
        p_account_id: selectedAccountId.value,
        p_category_id: selectedCategoryId.value,
        p_transaction_date: isoDate,
        p_note: note.value.trim() || null,
        p_place: txType.value === 'expense' ? (place.value.trim() || null) : null,
      })

      if (error) {
        formError.value = getFriendlyErrorMessage(error, 'Gagal menyimpan transaksi.')
        return
      }

      toast.success(
        txType.value === 'expense'
          ? `Pengeluaran ${formatCurrency(numericAmount.value)} berhasil dicatat.`
          : `Pemasukan ${formatCurrency(numericAmount.value)} berhasil dicatat.`,
      )
    }

    notifyDataChanged()
    closeQuickAdd()
  }
  catch (err) {
    formError.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat menyimpan transaksi.')
  }
  finally {
    isSubmitting.value = false
  }
}

function goToAccounts() {
  closeQuickAdd()
  navigateTo('/accounts')
}

function goToSettings() {
  closeQuickAdd()
  navigateTo('/settings')
}
</script>

<template>
  <BaseModal
    :open="isQuickAddOpen"
    title="Catat Transaksi"
    subtitle="Pemasukan, pengeluaran, atau pindah dana"
    :accent="modalAccent"
    :loading="isSubmitting"
    @close="closeQuickAdd"
  >
    <form class="space-y-3.5" @submit.prevent="handleSubmit">
      <!-- Inline Error -->
      <div
        v-if="formError"
        role="alert"
        class="rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ formError }}
      </div>

      <!-- 1. Nominal -->
      <div>
        <label for="quick-add-amount" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
          {{ txType === 'transfer' ? 'Nominal Transfer' : 'Nominal' }}
        </label>
        <div class="input-brutal-group h-14">
          <span class="mr-2 font-body text-base font-semibold text-gray-500">Rp</span>
          <input
            id="quick-add-amount"
            ref="amountInputRef"
            :value="amountDisplay"
            type="text"
            inputmode="numeric"
            autocomplete="off"
            placeholder="0"
            :disabled="isSubmitting"
            class="h-full w-full bg-transparent font-body text-2xl font-semibold tracking-tight tabular-nums placeholder:text-gray-400 focus:outline-none"
            @input="handleAmountInput"
          >
        </div>
      </div>

      <!-- 2. Tipe -->
      <div class="grid grid-cols-3 gap-2">
        <button
          type="button"
          class="btn-brutal-sm py-2"
          :class="
            txType === 'expense'
              ? 'border-black bg-rose-400 text-black'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white'
          "
          @click="txType = 'expense'"
        >
          <ArrowUpRight class="h-3.5 w-3.5" :stroke-width="2.5" />
          <span>Keluar</span>
        </button>
        <button
          type="button"
          class="btn-brutal-sm py-2"
          :class="
            txType === 'income'
              ? 'border-black bg-emerald-400 text-black'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white'
          "
          @click="txType = 'income'"
        >
          <ArrowDownLeft class="h-3.5 w-3.5" :stroke-width="2.5" />
          <span>Masuk</span>
        </button>
        <button
          type="button"
          class="btn-brutal-sm py-2"
          :class="
            txType === 'transfer'
              ? 'border-black bg-blue-400 text-black'
              : 'bg-white dark:bg-gray-800 text-black dark:text-white'
          "
          @click="txType = 'transfer'"
        >
          <ArrowLeftRight class="h-3.5 w-3.5" :stroke-width="2.5" />
          <span>Transfer</span>
        </button>
      </div>

      <!-- 3. Akun -->
      <div>
        <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
          {{ txType === 'transfer' ? 'Dari Akun' : 'Akun' }}
        </span>

        <div v-if="isFetchingOptions" class="grid grid-cols-2 gap-2">
          <div class="h-14 animate-pulse rounded-xl border-3 border-black/20 bg-white dark:bg-gray-800" />
          <div class="h-14 animate-pulse rounded-xl border-3 border-black/20 bg-white dark:bg-gray-800" />
        </div>

        <div
          v-else-if="accounts.length === 0"
          class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-3.5 text-center shadow-[3px_3px_0_0_#000]"
        >
          <Wallet class="mx-auto h-5 w-5 text-gray-500" />
          <p class="mt-1 font-body text-xs font-medium text-black dark:text-white">
            Belum ada akun aktif.
          </p>
          <button
            type="button"
            class="mt-1 font-body text-xs font-semibold text-black dark:text-white underline"
            @click="goToAccounts"
          >
            Buka Halaman Akun
          </button>
        </div>

        <div v-else class="grid grid-cols-2 gap-2">
          <button
            v-for="account in accounts"
            :key="account.id"
            type="button"
            class="flex flex-col items-start rounded-xl border-3 px-3 py-2 text-left transition-all duration-100"
            :class="
              selectedAccountId === account.id
                ? 'border-black bg-orange-300 text-black shadow-[3px_3px_0_0_#000]'
                : 'border-black dark:border-white bg-white dark:bg-gray-800 text-black dark:text-white hover:bg-yellow-100 dark:hover:bg-gray-700'
            "
            @click="selectedAccountId = account.id"
          >
            <span class="w-full truncate font-body text-xs font-semibold">{{ account.name }}</span>
            <span class="font-body text-[11px] font-normal opacity-80 tabular-nums">
              {{ getAccountTypeLabel(account.type) }} · {{ formatCurrency(account.current_balance) }}
            </span>
          </button>
        </div>
      </div>

      <!-- 4A. Transfer Target + Fee -->
      <template v-if="txType === 'transfer'">
        <div>
          <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Ke Akun
          </span>

          <div
            v-if="!isFetchingOptions && targetAccounts.length === 0"
            class="rounded-xl border-3 border-black bg-yellow-300 p-3 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
          >
            Perlu minimal 2 akun aktif untuk melakukan transfer.
          </div>

          <div v-else class="grid grid-cols-2 gap-2">
            <button
              v-for="account in targetAccounts"
              :key="account.id"
              type="button"
              class="flex flex-col items-start rounded-xl border-3 px-3 py-2 text-left transition-all duration-100"
              :class="
                selectedTargetAccountId === account.id
                  ? 'border-black bg-blue-300 text-black shadow-[3px_3px_0_0_#000]'
                  : 'border-black dark:border-white bg-white dark:bg-gray-800 text-black dark:text-white hover:bg-yellow-100 dark:hover:bg-gray-700'
              "
              @click="selectedTargetAccountId = account.id"
            >
              <span class="w-full truncate font-body text-xs font-semibold">{{ account.name }}</span>
              <span class="font-body text-[11px] font-normal opacity-80 tabular-nums">
                {{ getAccountTypeLabel(account.type) }} · {{ formatCurrency(account.current_balance) }}
              </span>
            </button>
          </div>
        </div>

        <div>
          <label for="quick-add-fee" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Biaya Admin (Opsional)
          </label>
          <div class="input-brutal-group">
            <span class="mr-2 font-body text-sm font-semibold text-gray-500">Rp</span>
            <input
              id="quick-add-fee"
              :value="feeDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0 (contoh: 2.500)"
              :disabled="isSubmitting"
              class="h-full w-full bg-transparent font-body text-sm font-semibold leading-normal tabular-nums placeholder:font-normal placeholder:text-gray-400 focus:outline-none"
              @input="handleFeeInput"
            >
          </div>

          <div
            v-if="numericFee > 0 && numericAmount > 0 && sourceAccount"
            class="mt-2 flex items-start gap-2 rounded-xl border-3 border-black bg-yellow-300 px-3 py-2 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000] tabular-nums"
          >
            <Info class="mt-0.5 h-4 w-4 shrink-0" :stroke-width="2.25" />
            <span>
              Total terpotong dari {{ sourceAccount.name }}: {{ formatCurrency(totalTransferDeduction) }}
              (termasuk biaya admin {{ formatCurrency(numericFee) }})
            </span>
          </div>
        </div>
      </template>

      <!-- 4B. Kategori -->
      <div v-else>
        <div class="mb-1 flex items-center justify-between">
          <span class="font-body text-xs font-normal text-black dark:text-white">
            Kategori
          </span>
          <button
            type="button"
            class="font-body text-xs font-semibold text-black dark:text-white underline"
            @click="goToSettings"
          >
            Atur kategori
          </button>
        </div>

        <div v-if="isFetchingOptions" class="flex flex-wrap gap-1.5">
          <div class="h-7 w-20 animate-pulse rounded-full border-2 border-black/20 bg-white dark:bg-gray-800" />
          <div class="h-7 w-24 animate-pulse rounded-full border-2 border-black/20 bg-white dark:bg-gray-800" />
        </div>

        <div v-else-if="filteredCategories.length === 0" class="rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-800 px-3 py-2 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Belum ada kategori {{ txType === 'expense' ? 'pengeluaran' : 'pemasukan' }}. Tetap bisa simpan tanpa kategori.
        </div>

        <div v-else class="flex flex-wrap gap-1.5">
          <button
            type="button"
            class="pill-brutal px-3 py-1"
            :class="
              selectedCategoryId === null
                ? 'bg-yellow-300 font-medium text-black shadow-[2px_2px_0_0_#000]'
                : 'bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white hover:bg-yellow-100'
            "
            @click="selectedCategoryId = null"
          >
            Tanpa kategori
          </button>
          <button
            v-for="cat in filteredCategories"
            :key="cat.id"
            type="button"
            class="pill-brutal px-3 py-1"
            :class="
              selectedCategoryId === cat.id
                ? 'bg-yellow-300 font-medium text-black shadow-[2px_2px_0_0_#000]'
                : 'bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white hover:bg-yellow-100'
            "
            @click="selectedCategoryId = cat.id"
          >
            <span
              class="h-2.5 w-2.5 rounded-full border border-black"
              :style="{ backgroundColor: cat.color || '#64748b' }"
            />
            <span>{{ cat.name }}</span>
          </button>
        </div>
      </div>

      <!-- 5. Tempat (Pengeluaran only) -->
      <div v-if="txType === 'expense'">
        <label for="quick-add-place" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
          Tempat (Opsional)
        </label>
        <div class="relative">
          <MapPin class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-gray-500" :stroke-width="2.25" />
          <input
            id="quick-add-place"
            v-model="place"
            type="text"
            maxlength="80"
            placeholder="Indomaret, Warung, Shopee..."
            :disabled="isSubmitting"
            class="input-brutal-leading"
          >
        </div>
      </div>

      <!-- 6. Tanggal & Catatan -->
      <div class="grid grid-cols-2 gap-2">
        <div>
          <label for="quick-add-date" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Tanggal
          </label>
          <input
            id="quick-add-date"
            v-model="transactionDate"
            type="datetime-local"
            :disabled="isSubmitting"
            class="input-brutal px-2.5 text-xs"
          >
        </div>

        <div>
          <label for="quick-add-note" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Catatan (Opsional)
          </label>
          <input
            id="quick-add-note"
            v-model="note"
            type="text"
            maxlength="120"
            :placeholder="txType === 'transfer' ? 'Top-up GoPay' : 'Kopi pagi'"
            :disabled="isSubmitting"
            class="input-brutal"
          >
        </div>
      </div>

      <!-- Submit -->
      <button
        type="submit"
        :disabled="isSubmitting || accounts.length === 0 || (txType === 'transfer' && targetAccounts.length === 0)"
        class="btn-brutal w-full border-black py-3 text-black"
        :class="
          txType === 'income'
            ? 'bg-emerald-400 hover:bg-emerald-500'
            : txType === 'transfer'
              ? 'bg-blue-400 hover:bg-blue-500'
              : 'bg-rose-400 hover:bg-rose-500'
        "
      >
        <Loader2 v-if="isSubmitting" class="h-4 w-4 animate-spin" />
        <span>
          {{
            isSubmitting
              ? 'Menyimpan...'
              : txType === 'transfer'
                ? 'Simpan Transfer'
                : txType === 'expense'
                  ? 'Simpan Pengeluaran'
                  : 'Simpan Pemasukan'
          }}
        </span>
      </button>
    </form>
  </BaseModal>
</template>
