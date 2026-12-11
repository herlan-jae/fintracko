<script setup lang="ts">
import {
  Archive,
  ArchiveRestore,
  ArrowLeftRight,
  Banknote,
  Landmark,
  Loader2,
  Pencil,
  PiggyBank,
  Plus,
  Scale,
  Smartphone,
  Wallet,
} from 'lucide-vue-next'
import type { Account, AccountType, Database } from '~/types/database.types'

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const toast = useToast()
const {
  formatCurrency,
  formatNumberInput,
  parseNumberInput,
  getAccountTypeLabel,
  getFriendlyErrorMessage,
} = useFormatters()
const { dataVersion, notifyDataChanged, openQuickAdd } = useFinanceState()

const accountTypeOptions: { value: AccountType; label: string }[] = [
  { value: 'bank', label: 'Bank' },
  { value: 'ewallet', label: 'E-Wallet' },
  { value: 'cash', label: 'Tunai' },
  { value: 'pos', label: 'Pos Tabungan' },
]

const accounts = ref<Account[]>([])
const isLoading = ref(true)
const showArchived = ref(false)

const selectedAccount = ref<Account | null>(null)

const isFormModalOpen = ref(false)
const editingAccount = ref<Account | null>(null)
const formName = ref('')
const formType = ref<AccountType>('bank')
const formInitialBalance = ref('')
const isSaving = ref(false)
const formError = ref<string | null>(null)

const archiveTarget = ref<Account | null>(null)
const isArchiving = ref(false)

const reconcileTarget = ref<Account | null>(null)
const reconcileActualDisplay = ref('')
const reconcileNote = ref('Penyesuaian saldo')
const reconcileInputRef = ref<HTMLInputElement | null>(null)
const isReconciling = ref(false)
const reconcileError = ref<string | null>(null)

const reconcileActualNumeric = computed(() => parseNumberInput(reconcileActualDisplay.value))
const reconcileDelta = computed(() => {
  if (!reconcileTarget.value) {
    return 0
  }
  return reconcileActualNumeric.value - Number(reconcileTarget.value.current_balance || 0)
})

const activeAccounts = computed(() => accounts.value.filter(a => !a.is_archived))
const archivedAccounts = computed(() => accounts.value.filter(a => a.is_archived))

const totalActiveBalance = computed(() =>
  activeAccounts.value.reduce((sum, acc) => sum + Number(acc.current_balance || 0), 0),
)

function getAccountCardFill(type: AccountType): string {
  const fills: Record<AccountType, string> = {
    bank: 'bg-blue-300',
    ewallet: 'bg-purple-300',
    cash: 'bg-emerald-300',
    pos: 'bg-yellow-300',
  }
  return fills[type]
}

function getAccountModalAccent(type: AccountType | undefined) {
  if (type === 'bank') return 'sky' as const
  if (type === 'ewallet') return 'lavender' as const
  if (type === 'cash') return 'mint' as const
  return 'lemon' as const
}

function getAccountTypeIcon(type: AccountType) {
  switch (type) {
    case 'bank':
      return Landmark
    case 'ewallet':
      return Smartphone
    case 'cash':
      return Banknote
    case 'pos':
      return PiggyBank
  }
}

function handleQuickTransfer(sourceAccountId?: string) {
  selectedAccount.value = null
  openQuickAdd({
    type: 'transfer',
    accountId: sourceAccountId,
  })
}

async function fetchAccounts() {
  isLoading.value = true
  try {
    const { data, error } = await supabase
      .from('accounts')
      .select('*')
      .order('created_at', { ascending: true })

    if (error) {
      throw error
    }
    accounts.value = data ?? []
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat daftar akun.'))
  }
  finally {
    isLoading.value = false
  }
}

function openAddModal() {
  editingAccount.value = null
  formName.value = ''
  formType.value = 'bank'
  formInitialBalance.value = ''
  formError.value = null
  isFormModalOpen.value = true
}

function openEditModal(account: Account) {
  selectedAccount.value = null
  editingAccount.value = account
  formName.value = account.name
  formType.value = account.type
  formInitialBalance.value = ''
  formError.value = null
  isFormModalOpen.value = true
}

function closeFormModal() {
  if (isSaving.value) {
    return
  }
  isFormModalOpen.value = false
}

function handleBalanceInput(event: Event) {
  const target = event.target as HTMLInputElement
  formInitialBalance.value = formatNumberInput(target.value)
}

async function handleSaveAccount() {
  formError.value = null
  const trimmedName = formName.value.trim()

  if (!trimmedName) {
    formError.value = 'Nama akun wajib diisi.'
    return
  }

  isSaving.value = true
  try {
    if (editingAccount.value) {
      const { error } = await supabase
        .from('accounts')
        .update({
          name: trimmedName,
          type: formType.value,
          updated_at: new Date().toISOString(),
        })
        .eq('id', editingAccount.value.id)

      if (error) {
        throw error
      }

      toast.success('Akun berhasil diperbarui.')
    }
    else {
      const userId = user.value?.sub
      if (!userId) {
        formError.value = 'Sesi kamu sudah berakhir, silakan masuk kembali.'
        return
      }

      const initialVal = parseNumberInput(formInitialBalance.value)
      const { error } = await supabase
        .from('accounts')
        .insert({
          user_id: userId,
          name: trimmedName,
          type: formType.value,
          initial_balance: initialVal,
          current_balance: initialVal,
        })

      if (error) {
        throw error
      }

      toast.success(`Akun "${trimmedName}" berhasil ditambahkan.`)
    }

    isFormModalOpen.value = false
    notifyDataChanged()
    await fetchAccounts()
  }
  catch (err) {
    formError.value = getFriendlyErrorMessage(err, 'Gagal menyimpan akun. Silakan coba lagi.')
  }
  finally {
    isSaving.value = false
  }
}

function promptArchive(account: Account) {
  selectedAccount.value = null
  archiveTarget.value = account
}

async function openReconcileModal(account: Account) {
  selectedAccount.value = null
  reconcileTarget.value = account
  reconcileActualDisplay.value = formatNumberInput(String(Math.max(0, Math.round(Number(account.current_balance || 0)))))
  reconcileNote.value = 'Penyesuaian saldo'
  reconcileError.value = null
  await nextTick()
  reconcileInputRef.value?.focus()
  reconcileInputRef.value?.select()
}

function closeReconcileModal() {
  if (isReconciling.value) {
    return
  }
  reconcileTarget.value = null
}

function handleReconcileInput(event: Event) {
  const target = event.target as HTMLInputElement
  reconcileActualDisplay.value = formatNumberInput(target.value)
}

async function handleReconcileSubmit() {
  if (!reconcileTarget.value) {
    return
  }
  reconcileError.value = null
  isReconciling.value = true
  const target = reconcileTarget.value

  try {
    const { data, error } = await supabase.rpc('reconcile_account', {
      p_account_id: target.id,
      p_actual_balance: reconcileActualNumeric.value,
      p_note: reconcileNote.value.trim() || 'Penyesuaian saldo',
    })

    if (error) {
      reconcileError.value = getFriendlyErrorMessage(error, 'Gagal menyesuaikan saldo.')
      return
    }

    reconcileTarget.value = null
    if (data === null) {
      toast.info('Saldo sudah cocok, tidak ada penyesuaian yang dicatat.')
    }
    else {
      toast.success(`Saldo "${target.name}" berhasil disesuaikan.`)
      notifyDataChanged()
      await fetchAccounts()
    }
  }
  catch (err) {
    reconcileError.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat menyesuaikan saldo.')
  }
  finally {
    isReconciling.value = false
  }
}

async function confirmArchiveToggle() {
  if (!archiveTarget.value) {
    return
  }
  isArchiving.value = true
  const target = archiveTarget.value
  const nextArchivedState = !target.is_archived

  try {
    const { error } = await supabase
      .from('accounts')
      .update({
        is_archived: nextArchivedState,
        updated_at: new Date().toISOString(),
      })
      .eq('id', target.id)

    if (error) {
      throw error
    }

    toast.success(
      nextArchivedState
        ? `Akun "${target.name}" diarsipkan.`
        : `Akun "${target.name}" diaktifkan kembali.`,
    )
    archiveTarget.value = null
    notifyDataChanged()
    await fetchAccounts()
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal mengubah status arsip akun.'))
  }
  finally {
    isArchiving.value = false
  }
}

watch(dataVersion, () => {
  fetchAccounts()
})

onMounted(() => {
  fetchAccounts()
})
</script>

<template>
  <section class="space-y-4 font-body">
    <!-- Page Heading -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
          AKUN &amp; POS
        </h1>
        <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Ketuk kartu akun untuk sesuaikan saldo, transfer, atau ubah.
        </p>
      </div>

      <div class="flex shrink-0 items-center gap-2">
        <button
          v-if="activeAccounts.length >= 2"
          type="button"
          aria-label="Transfer antar akun"
          class="btn-brutal-icon bg-blue-400 hover:bg-blue-500 text-black"
          @click="handleQuickTransfer()"
        >
          <ArrowLeftRight class="h-4 w-4" :stroke-width="2.5" />
        </button>
        <button
          type="button"
          aria-label="Tambah akun baru"
          class="btn-brutal-icon bg-emerald-400 hover:bg-emerald-500 text-black"
          @click="openAddModal"
        >
          <Plus class="h-5 w-5" :stroke-width="2.75" />
        </button>
      </div>
    </div>

    <!-- Total Active Balance Hero Card (Purple + 8px hard shadow) -->
    <div class="rounded-2xl border-4 border-black bg-purple-300 p-4 text-black shadow-[8px_8px_0_0_#000] dark:shadow-[8px_8px_0_0_#fff]">
      <div class="flex items-center justify-between gap-2">
        <p class="font-body text-xs font-medium text-black/80">
          Total Saldo Aktif
        </p>
        <span class="pill-brutal bg-yellow-300 px-2.5 py-0.5 font-medium text-black shadow-[2px_2px_0_0_#000]">
          {{ activeAccounts.length }} aktif
        </span>
      </div>
      <div v-if="isLoading" class="mt-2 h-8 w-44 animate-pulse rounded-xl bg-black/15" />
      <p v-else class="mt-1 font-body text-3xl font-semibold tracking-tight text-black tabular-nums">
        {{ formatCurrency(totalActiveBalance) }}
      </p>
    </div>

    <!-- Loading Skeletons -->
    <div v-if="isLoading" class="grid grid-cols-2 gap-3">
      <div
        v-for="n in 4"
        :key="n"
        class="stat-brutal space-y-2.5 bg-white dark:bg-gray-800 p-3.5"
      >
        <div class="flex items-center justify-between">
          <div class="h-8 w-8 animate-pulse rounded-lg bg-gray-200 dark:bg-gray-700" />
          <div class="h-4 w-12 animate-pulse rounded-full bg-gray-100 dark:bg-gray-700" />
        </div>
        <div class="h-3.5 w-20 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
        <div class="h-5 w-24 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
      </div>
    </div>

    <!-- Empty State -->
    <div
      v-else-if="activeAccounts.length === 0"
      class="card-brutal p-6 text-center"
    >
      <div class="mx-auto flex h-12 w-12 items-center justify-center rounded-xl border-3 border-black bg-orange-300 text-black shadow-[3px_3px_0_0_#000]">
        <Wallet class="h-5 w-5" :stroke-width="2.25" />
      </div>
      <h2 class="mt-3 font-body text-base font-semibold tracking-tight text-black dark:text-white">
        Belum ada akun aktif
      </h2>
      <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
        Tambahkan rekening bank, e-wallet, atau dompet tunai pertamamu.
      </p>
      <button
        type="button"
        class="btn-brutal mt-4 border-black bg-emerald-400 hover:bg-emerald-500 px-5 py-2.5 text-black"
        @click="openAddModal"
      >
        <Plus class="h-4 w-4" />
        <span>Tambah Akun Pertama</span>
      </button>
    </div>

    <!-- Color-Coded 2-Column Account Cards -->
    <div v-else class="grid grid-cols-2 gap-3">
      <button
        v-for="account in activeAccounts"
        :key="account.id"
        type="button"
        class="stat-brutal flex flex-col justify-between p-3.5 text-left hover:-translate-y-0.5 active:translate-y-0.5 active:shadow-none"
        :class="getAccountCardFill(account.type)"
        @click="selectedAccount = account"
      >
        <div class="flex w-full items-center justify-between gap-1">
          <div class="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border-2 border-black bg-white text-black">
            <component :is="getAccountTypeIcon(account.type)" class="h-4 w-4" :stroke-width="2.25" />
          </div>
          <span class="pill-brutal bg-white px-2 py-0.5 text-[10px] text-black">
            {{ getAccountTypeLabel(account.type) }}
          </span>
        </div>

        <div class="mt-3 w-full">
          <p class="truncate font-body text-xs font-medium text-black/80">
            {{ account.name }}
          </p>
          <p
            class="mt-0.5 truncate font-body text-base font-semibold tracking-tight tabular-nums"
            :class="Number(account.current_balance) < 0 ? 'text-rose-800' : 'text-black'"
          >
            {{ formatCurrency(account.current_balance) }}
          </p>
        </div>
      </button>
    </div>

    <!-- Archived Accounts Toggle & Section -->
    <div v-if="!isLoading && archivedAccounts.length > 0" class="pt-1">
      <button
        type="button"
        class="btn-brutal-sm flex w-full items-center justify-between bg-white dark:bg-gray-800 px-4 py-2.5 text-black dark:text-white"
        @click="showArchived = !showArchived"
      >
        <span>Akun Diarsipkan ({{ archivedAccounts.length }})</span>
        <span>{{ showArchived ? 'Sembunyikan' : 'Lihat' }}</span>
      </button>

      <div v-if="showArchived" class="mt-2.5 space-y-2">
        <div
          v-for="account in archivedAccounts"
          :key="account.id"
          class="flex items-center justify-between gap-2 rounded-xl border-2 border-black dark:border-white bg-amber-50 dark:bg-gray-900 px-3.5 py-2.5 shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff]"
        >
          <div class="min-w-0">
            <p class="truncate font-body text-sm font-medium text-black dark:text-white">
              {{ account.name }}
            </p>
            <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400 tabular-nums">
              {{ getAccountTypeLabel(account.type) }} · {{ formatCurrency(account.current_balance) }}
            </p>
          </div>
          <button
            type="button"
            class="rounded-lg border-2 border-black bg-emerald-400 hover:bg-emerald-500 px-2.5 py-1.5 font-body text-xs font-semibold text-black shadow-[2px_2px_0_0_#000] transition-all duration-100"
            @click="promptArchive(account)"
          >
            <ArchiveRestore class="mr-1 inline h-3.5 w-3.5" />
            Aktifkan
          </button>
        </div>
      </div>
    </div>

    <!-- Account Actions / Detail Modal -->
    <BaseModal
      :open="Boolean(selectedAccount)"
      :title="selectedAccount?.name || 'Detail Akun'"
      :subtitle="selectedAccount ? getAccountTypeLabel(selectedAccount.type) : ''"
      :accent="getAccountModalAccent(selectedAccount?.type)"
      max-width="sm"
      @close="selectedAccount = null"
    >
      <div v-if="selectedAccount" class="space-y-3.5">
        <div class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 p-4 text-center shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Saldo Saat Ini
          </p>
          <p class="mt-1 font-body text-2xl font-semibold tracking-tight text-black dark:text-white tabular-nums">
            {{ formatCurrency(selectedAccount.current_balance) }}
          </p>
          <p class="mt-1 font-body text-xs font-normal text-gray-500 dark:text-gray-400 tabular-nums">
            Saldo awal: {{ formatCurrency(selectedAccount.initial_balance) }}
          </p>
        </div>

        <div class="grid grid-cols-2 gap-2.5">
          <button
            type="button"
            class="btn-brutal-sm border-black bg-purple-300 hover:bg-purple-400 py-2.5 text-black"
            @click="openReconcileModal(selectedAccount)"
          >
            <Scale class="h-4 w-4" :stroke-width="2.25" />
            <span>Sesuaikan Saldo</span>
          </button>

          <button
            v-if="activeAccounts.length >= 2"
            type="button"
            class="btn-brutal-sm border-black bg-blue-400 hover:bg-blue-500 py-2.5 text-black"
            @click="handleQuickTransfer(selectedAccount.id)"
          >
            <ArrowLeftRight class="h-4 w-4" :stroke-width="2.25" />
            <span>Transfer</span>
          </button>

          <button
            type="button"
            class="btn-brutal-sm border-black bg-yellow-300 hover:bg-amber-400 py-2.5 text-black"
            @click="openEditModal(selectedAccount)"
          >
            <Pencil class="h-4 w-4" :stroke-width="2.25" />
            <span>Ubah Akun</span>
          </button>

          <button
            type="button"
            class="btn-brutal-sm border-black bg-orange-300 hover:bg-orange-400 py-2.5 text-black"
            @click="promptArchive(selectedAccount)"
          >
            <Archive class="h-4 w-4" :stroke-width="2.25" />
            <span>Arsipkan</span>
          </button>
        </div>
      </div>
    </BaseModal>

    <!-- Add / Edit Account Modal -->
    <BaseModal
      :open="isFormModalOpen"
      :title="editingAccount ? 'Ubah Akun' : 'Tambah Akun Baru'"
      :accent="editingAccount ? 'peach' : 'mint'"
      :loading="isSaving"
      @close="closeFormModal"
    >
      <div
        v-if="formError"
        role="alert"
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ formError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleSaveAccount">
        <div>
          <label for="account-name" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Nama Akun
          </label>
          <input
            id="account-name"
            v-model="formName"
            type="text"
            maxlength="60"
            required
            placeholder="Contoh: BCA Utama, GoPay, Dompet"
            :disabled="isSaving"
            class="input-brutal"
          >
        </div>

        <div>
          <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Jenis Akun
          </span>
          <div class="grid grid-cols-2 gap-2">
            <button
              v-for="opt in accountTypeOptions"
              :key="opt.value"
              type="button"
              class="btn-brutal-sm py-2"
              :class="
                formType === opt.value
                  ? 'border-black bg-yellow-300 text-black'
                  : 'bg-white dark:bg-gray-800 text-black dark:text-white'
              "
              @click="formType = opt.value"
            >
              {{ opt.label }}
            </button>
          </div>
        </div>

        <div v-if="!editingAccount">
          <label for="account-initial-balance" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Saldo Awal
          </label>
          <div class="input-brutal-group">
            <span class="mr-2 font-body text-sm font-semibold text-gray-500">Rp</span>
            <input
              id="account-initial-balance"
              :value="formInitialBalance"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isSaving"
              class="h-full w-full bg-transparent font-body text-sm font-semibold leading-normal tabular-nums placeholder:font-normal placeholder:text-gray-400 focus:outline-none"
              @input="handleBalanceInput"
            >
          </div>
          <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Kosongkan jika saldo awal Rp 0.
          </p>
        </div>

        <p
          v-else
          class="rounded-xl border-3 border-black bg-yellow-300 px-3.5 py-2.5 font-body text-xs font-normal text-black shadow-[3px_3px_0_0_#000] tabular-nums"
        >
          Saldo saat ini (<strong class="font-semibold">{{ formatCurrency(editingAccount.current_balance) }}</strong>) diubah lewat transaksi atau fitur Sesuaikan Saldo.
        </p>

        <button
          type="submit"
          :disabled="isSaving"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
        >
          <Loader2 v-if="isSaving" class="h-4 w-4 animate-spin" />
          <span>{{ isSaving ? 'Menyimpan...' : editingAccount ? 'Simpan Perubahan' : 'Tambah Akun' }}</span>
        </button>
      </form>
    </BaseModal>

    <!-- Reconcile Balance Modal -->
    <BaseModal
      :open="Boolean(reconcileTarget)"
      title="Sesuaikan Saldo"
      :subtitle="reconcileTarget?.name || ''"
      accent="lavender"
      :loading="isReconciling"
      @close="closeReconcileModal"
    >
      <div
        v-if="reconcileError"
        role="alert"
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ reconcileError }}
      </div>

      <form v-if="reconcileTarget" class="space-y-3.5" @submit.prevent="handleReconcileSubmit">
        <div class="rounded-xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 px-4 py-3 shadow-[3px_3px_0_0_#000] dark:shadow-[3px_3px_0_0_#fff]">
          <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Saldo di Aplikasi
          </p>
          <p class="mt-0.5 font-body text-lg font-semibold tracking-tight text-black dark:text-white tabular-nums">
            {{ formatCurrency(reconcileTarget.current_balance) }}
          </p>
        </div>

        <div>
          <label for="reconcile-actual" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Saldo Asli Sekarang
          </label>
          <div class="input-brutal-group h-14">
            <span class="mr-2 font-body text-base font-semibold text-gray-500">Rp</span>
            <input
              id="reconcile-actual"
              ref="reconcileInputRef"
              :value="reconcileActualDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isReconciling"
              class="h-full w-full bg-transparent font-body text-2xl font-semibold tracking-tight tabular-nums placeholder:text-gray-400 focus:outline-none"
              @input="handleReconcileInput"
            >
          </div>

          <div class="mt-2.5">
            <div
              v-if="reconcileDelta > 0"
              class="rounded-xl border-3 border-black bg-emerald-300 px-3.5 py-2 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000] tabular-nums"
            >
              Selisih +{{ formatCurrency(reconcileDelta) }} (dicatat sebagai Pemasukan Penyesuaian)
            </div>
            <div
              v-else-if="reconcileDelta < 0"
              class="rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000] tabular-nums"
            >
              Selisih -{{ formatCurrency(Math.abs(reconcileDelta)) }} (dicatat sebagai Pengeluaran Penyesuaian)
            </div>
            <div
              v-else
              class="rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-800 px-3.5 py-2 font-body text-xs font-normal text-gray-600 dark:text-gray-400"
            >
              Saldo sudah cocok.
            </div>
          </div>
        </div>

        <div>
          <label for="reconcile-note" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Catatan (Opsional)
          </label>
          <input
            id="reconcile-note"
            v-model="reconcileNote"
            type="text"
            maxlength="120"
            placeholder="Penyesuaian saldo"
            :disabled="isReconciling"
            class="input-brutal"
          >
        </div>

        <button
          type="submit"
          :disabled="isReconciling"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
        >
          <Loader2 v-if="isReconciling" class="h-4 w-4 animate-spin" />
          <span>{{ isReconciling ? 'Menyimpan...' : 'Simpan Penyesuaian' }}</span>
        </button>
      </form>
    </BaseModal>

    <!-- Archive / Unarchive Confirmation Modal -->
    <ConfirmModal
      :open="Boolean(archiveTarget)"
      :title="archiveTarget?.is_archived ? 'Aktifkan Kembali Akun?' : 'Arsipkan Akun Ini?'"
      :description="
        archiveTarget?.is_archived
          ? `Akun &quot;${archiveTarget.name}&quot; akan muncul lagi di daftar akun aktif dan pilihan transaksi.`
          : `Akun &quot;${archiveTarget?.name}&quot; akan disembunyikan dari daftar aktif, tapi riwayat transaksinya tetap aman.`
      "
      :confirm-text="archiveTarget?.is_archived ? 'Ya, Aktifkan' : 'Ya, Arsipkan'"
      variant="warning"
      :loading="isArchiving"
      @confirm="confirmArchiveToggle"
      @cancel="archiveTarget = null"
    />
  </section>
</template>
