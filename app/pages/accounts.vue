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

// Selected Account Detail / Actions Modal
const selectedAccount = ref<Account | null>(null)

// Add / Edit Account Modal
const isFormModalOpen = ref(false)
const editingAccount = ref<Account | null>(null)
const formName = ref('')
const formType = ref<AccountType>('bank')
const formInitialBalance = ref('')
const isSaving = ref(false)
const formError = ref<string | null>(null)

// Archive confirmation state
const archiveTarget = ref<Account | null>(null)
const isArchiving = ref(false)

// Reconcile Balance modal state
const reconcileTarget = ref<Account | null>(null)
const reconcileActualDisplay = ref('')
const reconcileNote = ref('Penyesuaian saldo (Rekonsiliasi)')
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
    bank: 'bg-[#83CEE8]',
    ewallet: 'bg-[#A88BF5]',
    cash: 'bg-[#A6F48C]',
    pos: 'bg-[#FFCB77]',
  }
  return fills[type]
}

function getAccountModalAccent(type: AccountType | undefined) {
  if (type === 'bank') return 'sky' as const
  if (type === 'ewallet') return 'lavender' as const
  if (type === 'cash') return 'mint' as const
  return 'peach' as const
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
  catch {
    toast.error('Gagal memuat daftar akun.')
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
        formError.value = 'Sesi kamu berakhir. Silakan masuk ulang.'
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
  catch {
    formError.value = 'Gagal menyimpan akun. Coba lagi ya.'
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
  reconcileNote.value = 'Penyesuaian saldo (Rekonsiliasi)'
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
      p_note: reconcileNote.value.trim() || 'Penyesuaian saldo (Rekonsiliasi)',
    })

    if (error) {
      reconcileError.value = error.message || 'Gagal menyesuaikan saldo.'
      return
    }

    reconcileTarget.value = null
    if (data === null) {
      toast.info('Saldo sudah cocok, tidak ada penyesuaian yang dicatat.')
    }
    else {
      toast.success(`Saldo "${target.name}" berhasil disesuaikan!`)
      notifyDataChanged()
      await fetchAccounts()
    }
  }
  catch {
    reconcileError.value = 'Terjadi kesalahan saat menyesuaikan saldo.'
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
  catch {
    toast.error('Gagal mengubah status arsip akun.')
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
  <section class="space-y-3.5">
    <!-- Compact Page Header -->
    <div class="flex items-center justify-between gap-2">
      <div>
        <h1 class="font-display text-xl font-extrabold tracking-tight text-[#18181B]">
          Akun &amp; Pos
        </h1>
        <p class="text-xs text-zinc-600">
          Ketuk kartu akun untuk sesuaikan saldo, transfer, atau ubah.
        </p>
      </div>

      <div class="flex shrink-0 items-center gap-1.5">
        <button
          v-if="activeAccounts.length >= 2"
          type="button"
          aria-label="Transfer antar akun"
          class="nb-icon-btn h-9 w-9 bg-[#83CEE8] text-[#18181B]"
          @click="handleQuickTransfer()"
        >
          <ArrowLeftRight class="h-4 w-4" :stroke-width="2.5" />
        </button>
        <button
          type="button"
          aria-label="Tambah akun baru"
          class="nb-icon-btn h-9 w-9 bg-[#A6F48C] text-[#18181B]"
          @click="openAddModal"
        >
          <Plus class="h-4 w-4" :stroke-width="2.75" />
        </button>
      </div>
    </div>

    <!-- Total Active Balance Compact Hero Card (Lavender) -->
    <div class="nb-card bg-[#A88BF5] p-3.5">
      <div class="flex items-center justify-between gap-2">
        <p class="text-[11px] font-bold uppercase tracking-wide text-[#18181B]/75">
          Total Saldo Aktif
        </p>
        <span class="nb-pill bg-[#FFF07C] px-2.5 py-0.5 text-[10px] font-bold text-[#18181B]">
          {{ activeAccounts.length }} aktif
        </span>
      </div>
      <div v-if="isLoading" class="mt-1.5 h-7 w-40 animate-pulse rounded-xl bg-black/15" />
      <p v-else class="mt-1 font-display text-2xl font-extrabold tracking-tight text-[#18181B] tabular-nums">
        {{ formatCurrency(totalActiveBalance) }}
      </p>
    </div>

    <!-- Loading Skeletons (2-col grid) -->
    <div v-if="isLoading" class="grid grid-cols-2 gap-2.5">
      <div
        v-for="n in 4"
        :key="n"
        class="nb-card space-y-2.5 p-3"
      >
        <div class="flex items-center justify-between">
          <div class="h-8 w-8 animate-pulse rounded-full bg-zinc-200" />
          <div class="h-4 w-12 animate-pulse rounded-full bg-zinc-100" />
        </div>
        <div class="h-3.5 w-20 animate-pulse rounded bg-zinc-200" />
        <div class="h-5 w-24 animate-pulse rounded bg-zinc-200" />
      </div>
    </div>

    <!-- Empty State -->
    <div
      v-else-if="activeAccounts.length === 0"
      class="nb-card bg-white p-5 text-center"
    >
      <div class="mx-auto flex h-11 w-11 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FFCB77]">
        <Wallet class="h-5 w-5 text-[#18181B]" :stroke-width="2.25" />
      </div>
      <h2 class="mt-2.5 font-display text-sm font-bold text-[#18181B]">
        Belum ada akun aktif
      </h2>
      <p class="mt-1 text-xs text-zinc-600">
        Tambahkan rekening bank, e-wallet, atau dompet tunai pertamamu.
      </p>
      <button
        type="button"
        class="nb-btn-primary mt-3.5 px-4 py-2 text-xs"
        @click="openAddModal"
      >
        <Plus class="h-3.5 w-3.5" />
        <span>Tambah Akun Pertama</span>
      </button>
    </div>

    <!-- Color-Coded 2-Column Account Cards -->
    <div v-else class="grid grid-cols-2 gap-2.5">
      <button
        v-for="account in activeAccounts"
        :key="account.id"
        type="button"
        class="nb-card flex flex-col justify-between p-3 text-left shadow-[2px_2px_0px_#18181B] transition hover:brightness-95 active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
        :class="getAccountCardFill(account.type)"
        @click="selectedAccount = account"
      >
        <div class="flex w-full items-center justify-between gap-1">
          <div class="flex h-8 w-8 shrink-0 items-center justify-center rounded-full border-2 border-[#18181B] bg-white text-[#18181B]">
            <component :is="getAccountTypeIcon(account.type)" class="h-4 w-4" :stroke-width="2.25" />
          </div>
          <span class="nb-pill bg-white px-2 py-0.5 text-[9px] font-bold text-[#18181B]">
            {{ getAccountTypeLabel(account.type) }}
          </span>
        </div>

        <div class="mt-3 w-full">
          <p class="truncate text-xs font-bold text-[#18181B]/85">
            {{ account.name }}
          </p>
          <p
            class="mt-0.5 truncate font-display text-base font-extrabold tabular-nums"
            :class="Number(account.current_balance) < 0 ? 'text-rose-800' : 'text-[#18181B]'"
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
        class="nb-pill flex w-full items-center justify-between bg-white px-3.5 py-2 text-xs font-bold text-[#18181B] hover:bg-zinc-50"
        @click="showArchived = !showArchived"
      >
        <span>Akun Diarsipkan ({{ archivedAccounts.length }})</span>
        <span>{{ showArchived ? 'Sembunyikan' : 'Lihat' }}</span>
      </button>

      <div v-if="showArchived" class="mt-2 space-y-1.5">
        <div
          v-for="account in archivedAccounts"
          :key="account.id"
          class="flex items-center justify-between gap-2 rounded-2xl border-2 border-[#18181B] bg-zinc-100 px-3 py-2.5"
        >
          <div class="min-w-0">
            <p class="truncate text-xs font-bold text-zinc-700">
              {{ account.name }}
            </p>
            <p class="text-[11px] text-zinc-500 tabular-nums">
              {{ getAccountTypeLabel(account.type) }} · {{ formatCurrency(account.current_balance) }}
            </p>
          </div>
          <button
            type="button"
            class="nb-pill shrink-0 bg-[#A6F48C] px-2.5 py-1 text-[11px] font-bold text-[#18181B]"
            @click="promptArchive(account)"
          >
            <ArchiveRestore class="h-3 w-3" />
            <span>Aktifkan</span>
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
      <div v-if="selectedAccount" class="space-y-3">
        <div class="nb-card bg-white p-3.5 text-center">
          <p class="text-[11px] font-bold uppercase tracking-wide text-zinc-500">
            Saldo Saat Ini
          </p>
          <p class="mt-1 font-display text-2xl font-extrabold text-[#18181B] tabular-nums">
            {{ formatCurrency(selectedAccount.current_balance) }}
          </p>
          <p class="mt-0.5 text-[11px] text-zinc-500 tabular-nums">
            Saldo awal: {{ formatCurrency(selectedAccount.initial_balance) }}
          </p>
        </div>

        <div class="grid grid-cols-2 gap-2">
          <button
            type="button"
            class="nb-btn bg-[#FFB0F2] py-2.5 text-xs text-[#18181B]"
            @click="openReconcileModal(selectedAccount)"
          >
            <Scale class="h-4 w-4" :stroke-width="2.5" />
            <span>Sesuaikan Saldo</span>
          </button>

          <button
            v-if="activeAccounts.length >= 2"
            type="button"
            class="nb-btn bg-[#83CEE8] py-2.5 text-xs text-[#18181B]"
            @click="handleQuickTransfer(selectedAccount.id)"
          >
            <ArrowLeftRight class="h-4 w-4" :stroke-width="2.5" />
            <span>Transfer</span>
          </button>

          <button
            type="button"
            class="nb-btn bg-[#FFF07C] py-2.5 text-xs text-[#18181B]"
            @click="openEditModal(selectedAccount)"
          >
            <Pencil class="h-4 w-4" :stroke-width="2.5" />
            <span>Ubah Akun</span>
          </button>

          <button
            type="button"
            class="nb-btn bg-[#FFCB77] py-2.5 text-xs text-[#18181B]"
            @click="promptArchive(selectedAccount)"
          >
            <Archive class="h-4 w-4" :stroke-width="2.5" />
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
        class="mb-3 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B]"
      >
        {{ formError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleSaveAccount">
        <div>
          <label for="account-name" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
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
            class="nb-input"
          >
        </div>

        <div>
          <span class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Tipe Akun
          </span>
          <div class="grid grid-cols-2 gap-1.5">
            <button
              v-for="opt in accountTypeOptions"
              :key="opt.value"
              type="button"
              class="nb-pill py-2 text-xs"
              :class="
                formType === opt.value
                  ? 'bg-[#FFF07C] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                  : 'bg-white text-[#18181B] hover:bg-zinc-50'
              "
              @click="formType = opt.value"
            >
              {{ opt.label }}
            </button>
          </div>
        </div>

        <div v-if="!editingAccount">
          <label for="account-initial-balance" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Saldo Awal
          </label>
          <div class="flex items-center rounded-2xl border-2 border-[#18181B] bg-white px-3.5 py-2 focus-within:ring-2 focus-within:ring-[#A88BF5]">
            <span class="mr-2 text-sm font-bold text-zinc-400">Rp</span>
            <input
              id="account-initial-balance"
              :value="formInitialBalance"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isSaving"
              class="w-full bg-transparent text-sm font-bold text-[#18181B] tabular-nums placeholder:text-zinc-400 focus:outline-none"
              @input="handleBalanceInput"
            >
          </div>
          <p class="mt-1 text-[11px] text-zinc-600">
            Kosongkan jika saldo awal Rp 0.
          </p>
        </div>

        <p
          v-else
          class="rounded-2xl border-2 border-[#18181B] bg-[#FFF07C] px-3 py-2 text-xs font-semibold text-[#18181B] tabular-nums"
        >
          Saldo saat ini ({{ formatCurrency(editingAccount.current_balance) }}) diubah lewat transaksi atau fitur Sesuaikan Saldo.
        </p>

        <button
          type="submit"
          :disabled="isSaving"
          class="nb-btn-primary w-full py-3 text-sm"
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
      accent="pink"
      :loading="isReconciling"
      @close="closeReconcileModal"
    >
      <div
        v-if="reconcileError"
        role="alert"
        class="mb-3 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B]"
      >
        {{ reconcileError }}
      </div>

      <form v-if="reconcileTarget" class="space-y-3.5" @submit.prevent="handleReconcileSubmit">
        <div class="rounded-2xl border-2 border-[#18181B] bg-white px-3.5 py-2.5">
          <p class="text-[10px] font-bold uppercase tracking-wide text-zinc-500">
            Saldo di Aplikasi
          </p>
          <p class="mt-0.5 font-display text-lg font-extrabold text-[#18181B] tabular-nums">
            {{ formatCurrency(reconcileTarget.current_balance) }}
          </p>
        </div>

        <div>
          <label for="reconcile-actual" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Saldo Asli Sekarang
          </label>
          <div class="flex items-center rounded-2xl border-2 border-[#18181B] bg-white px-3.5 py-2.5 focus-within:ring-2 focus-within:ring-[#A88BF5]">
            <span class="mr-2 font-display text-lg font-bold text-zinc-400">Rp</span>
            <input
              id="reconcile-actual"
              ref="reconcileInputRef"
              :value="reconcileActualDisplay"
              type="text"
              inputmode="numeric"
              autocomplete="off"
              placeholder="0"
              :disabled="isReconciling"
              class="w-full bg-transparent font-display text-2xl font-extrabold text-[#18181B] tabular-nums placeholder:text-zinc-300 focus:outline-none"
              @input="handleReconcileInput"
            >
          </div>

          <div class="mt-2">
            <div
              v-if="reconcileDelta > 0"
              class="rounded-2xl border-2 border-[#18181B] bg-[#A6F48C] px-3 py-2 text-xs font-bold text-[#18181B] tabular-nums"
            >
              Selisih +{{ formatCurrency(reconcileDelta) }} (dicatat sebagai Pemasukan Penyesuaian)
            </div>
            <div
              v-else-if="reconcileDelta < 0"
              class="rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B] tabular-nums"
            >
              Selisih -{{ formatCurrency(Math.abs(reconcileDelta)) }} (dicatat sebagai Pengeluaran Penyesuaian)
            </div>
            <div
              v-else
              class="rounded-2xl border-2 border-[#18181B] bg-white px-3 py-2 text-xs font-bold text-zinc-600"
            >
              Saldo sudah cocok
            </div>
          </div>
        </div>

        <div>
          <label for="reconcile-note" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Catatan (Opsional)
          </label>
          <input
            id="reconcile-note"
            v-model="reconcileNote"
            type="text"
            maxlength="120"
            placeholder="Penyesuaian saldo (Rekonsiliasi)"
            :disabled="isReconciling"
            class="nb-input text-xs"
          >
        </div>

        <button
          type="submit"
          :disabled="isReconciling"
          class="nb-btn-primary w-full py-3 text-sm"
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
