<script setup lang="ts">
import {
  KeyRound,
  Loader2,
  Lock,
  LogOut,
  Pencil,
  Plus,
  ShieldCheck,
  ShieldOff,
  Tag,
  Trash2,
  User,
} from 'lucide-vue-next'
import type { PinModalMode } from '~/components/PinManageModal.vue'
import type { PinTimeout } from '~/composables/usePinLock'
import type { Category, CategoryType, Database } from '~/types/database.types'

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const toast = useToast()
const { dataVersion, notifyDataChanged } = useFinanceState()
const {
  isPinEnabled,
  autoLockTimeout,
  setAutoLockTimeout,
  lockNow,
  clearLocalPinCache,
} = usePinLock()

const colorSwatches = [
  '#FF7A59', // coral
  '#FFCB77', // peach
  '#FFF07C', // lemon
  '#A6F48C', // mint
  '#83CEE8', // sky
  '#A88BF5', // lavender
  '#FFB0F2', // pink
  '#f97316', // orange
  '#14b8a6', // teal
  '#64748b', // slate
]

const timeoutOptions: { value: PinTimeout; label: string }[] = [
  { value: 'immediate', label: 'Langsung' },
  { value: '5m', label: '5 Menit' },
  { value: '15m', label: '15 Menit' },
]

// PIN Modal state
const isPinModalOpen = ref(false)
const pinModalMode = ref<PinModalMode>('setup')

// Sign-out confirmation modal state
const isSignOutModalOpen = ref(false)
const isSigningOut = ref(false)

// Categories state
const categories = ref<Category[]>([])
const isLoadingCategories = ref(true)
const activeTab = ref<CategoryType>('expense')

// Add / Edit Category modal state
const isCatModalOpen = ref(false)
const editingCategory = ref<Category | null>(null)
const catName = ref('')
const catType = ref<CategoryType>('expense')
const catColor = ref(colorSwatches[0]!)
const isSavingCat = ref(false)
const catFormError = ref<string | null>(null)

// Delete category confirmation state
const deleteTarget = ref<Category | null>(null)
const isDeletingCat = ref(false)

const filteredCategories = computed(() =>
  categories.value.filter(c => c.type === activeTab.value),
)

function openPinModal(mode: PinModalMode) {
  pinModalMode.value = mode
  isPinModalOpen.value = true
}

async function handleSelectTimeout(value: PinTimeout) {
  await setAutoLockTimeout(value)
  toast.success('Waktu kunci otomatis diperbarui.')
}

async function fetchCategories() {
  isLoadingCategories.value = true
  try {
    const { data, error } = await supabase
      .from('categories')
      .select('*')
      .order('is_system', { ascending: false })
      .order('name', { ascending: true })

    if (error) {
      throw error
    }
    categories.value = data ?? []
  }
  catch {
    toast.error('Gagal memuat daftar kategori.')
  }
  finally {
    isLoadingCategories.value = false
  }
}

function openAddCategoryModal() {
  editingCategory.value = null
  catName.value = ''
  catType.value = activeTab.value
  catColor.value = activeTab.value === 'expense' ? '#FF7A59' : '#A6F48C'
  catFormError.value = null
  isCatModalOpen.value = true
}

function openEditCategoryModal(category: Category) {
  if (category.is_system) {
    return
  }
  editingCategory.value = category
  catName.value = category.name
  catType.value = category.type
  catColor.value = category.color || '#64748b'
  catFormError.value = null
  isCatModalOpen.value = true
}

function closeCategoryModal() {
  if (isSavingCat.value) {
    return
  }
  isCatModalOpen.value = false
}

async function handleSaveCategory() {
  catFormError.value = null
  const trimmedName = catName.value.trim()

  if (!trimmedName) {
    catFormError.value = 'Nama kategori wajib diisi.'
    return
  }

  isSavingCat.value = true
  try {
    if (editingCategory.value) {
      if (editingCategory.value.is_system) {
        catFormError.value = 'Kategori sistem tidak bisa diubah.'
        return
      }

      const { error } = await supabase
        .from('categories')
        .update({
          name: trimmedName,
          type: catType.value,
          color: catColor.value,
        })
        .eq('id', editingCategory.value.id)
        .eq('is_system', false)

      if (error) {
        throw error
      }

      toast.success('Kategori berhasil diperbarui.')
    }
    else {
      const userId = user.value?.sub
      if (!userId) {
        catFormError.value = 'Sesi kamu berakhir. Silakan masuk ulang.'
        return
      }

      const { error } = await supabase
        .from('categories')
        .insert({
          user_id: userId,
          name: trimmedName,
          type: catType.value,
          color: catColor.value,
          is_system: false,
        })

      if (error) {
        throw error
      }

      activeTab.value = catType.value
      toast.success(`Kategori "${trimmedName}" ditambahkan.`)
    }

    isCatModalOpen.value = false
    notifyDataChanged()
    await fetchCategories()
  }
  catch {
    catFormError.value = 'Gagal menyimpan kategori. Coba lagi ya.'
  }
  finally {
    isSavingCat.value = false
  }
}

function promptDeleteCategory(category: Category) {
  if (category.is_system) {
    return
  }
  deleteTarget.value = category
}

async function confirmDeleteCategory() {
  if (!deleteTarget.value || deleteTarget.value.is_system) {
    return
  }
  isDeletingCat.value = true
  const target = deleteTarget.value

  try {
    const { error } = await supabase
      .from('categories')
      .delete()
      .eq('id', target.id)
      .eq('is_system', false)

    if (error) {
      throw error
    }

    toast.success(`Kategori "${target.name}" dihapus.`)
    deleteTarget.value = null
    notifyDataChanged()
    await fetchCategories()
  }
  catch {
    toast.error('Gagal menghapus kategori.')
  }
  finally {
    isDeletingCat.value = false
  }
}

async function confirmSignOut() {
  isSigningOut.value = true
  try {
    clearLocalPinCache()
    const { error } = await supabase.auth.signOut()
    if (error) {
      toast.error('Gagal keluar dari akun. Coba lagi sebentar ya.')
      return
    }
    isSignOutModalOpen.value = false
    await navigateTo('/login', { replace: true })
  }
  catch {
    toast.error('Terjadi kesalahan saat keluar. Coba lagi ya.')
  }
  finally {
    isSigningOut.value = false
  }
}

watch(dataVersion, () => {
  fetchCategories()
})

onMounted(() => {
  fetchCategories()
})
</script>

<template>
  <section class="space-y-4">
    <div>
      <h1 class="font-display text-xl font-extrabold tracking-tight text-[#18181B]">
        Pengaturan
      </h1>
      <p class="text-xs text-zinc-600">
        Kelola keamanan PIN, kategori, dan akunmu.
      </p>
    </div>

    <!-- Compact Account Info Card -->
    <div class="nb-card flex items-center justify-between gap-2.5 bg-[#FFB0F2] p-3">
      <div class="flex min-w-0 items-center gap-2.5">
        <div class="flex h-9 w-9 shrink-0 items-center justify-center rounded-full border-2 border-[#18181B] bg-white text-[#18181B]">
          <User class="h-4 w-4" :stroke-width="2.5" />
        </div>
        <div class="min-w-0">
          <p class="text-[10px] font-bold uppercase tracking-wide text-[#18181B]/75">
            Masuk sebagai
          </p>
          <p class="truncate text-xs font-extrabold text-[#18181B]">
            {{ user?.email ?? 'Pengguna' }}
          </p>
        </div>
      </div>

      <button
        type="button"
        class="nb-btn shrink-0 bg-[#FF7A59] px-3 py-1.5 text-[11px] text-[#18181B]"
        @click="isSignOutModalOpen = true"
      >
        <LogOut class="h-3.5 w-3.5" :stroke-width="2.5" />
        <span>Keluar</span>
      </button>
    </div>

    <!-- Keamanan & PIN Card -->
    <div
      class="nb-card space-y-3 p-3.5"
      :class="isPinEnabled ? 'bg-[#A6F48C]/40' : 'bg-[#FFF07C]'"
    >
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2">
          <div class="flex h-9 w-9 shrink-0 items-center justify-center rounded-full border-2 border-[#18181B] bg-white text-[#18181B]">
            <ShieldCheck v-if="isPinEnabled" class="h-4 w-4" :stroke-width="2.5" />
            <KeyRound v-else class="h-4 w-4" :stroke-width="2.5" />
          </div>
          <div>
            <h2 class="font-display text-sm font-extrabold text-[#18181B]">
              Keamanan &amp; PIN
            </h2>
            <p class="text-[11px] font-medium text-[#18181B]/75">
              Akses cepat pakai 6 angka tanpa login ulang
            </p>
          </div>
        </div>

        <span
          class="nb-pill shrink-0 px-2.5 py-0.5 text-[10px] font-bold text-[#18181B]"
          :class="isPinEnabled ? 'bg-[#A6F48C]' : 'bg-white'"
        >
          {{ isPinEnabled ? 'Aktif' : 'Belum Aktif' }}
        </span>
      </div>

      <!-- Actions when PIN is OFF -->
      <div v-if="!isPinEnabled">
        <button
          type="button"
          class="nb-btn-primary w-full py-2.5 text-xs"
          @click="openPinModal('setup')"
        >
          <KeyRound class="h-3.5 w-3.5" />
          <span>Pasang PIN 6 Angka</span>
        </button>
      </div>

      <!-- Actions & Auto-Lock Timeout when PIN is ON -->
      <template v-else>
        <div class="grid grid-cols-3 gap-1.5">
          <button
            type="button"
            class="nb-btn bg-[#FFF07C] py-2 text-[11px] text-[#18181B]"
            @click="openPinModal('change')"
          >
            <KeyRound class="h-3 w-3" />
            <span>Ubah PIN</span>
          </button>
          <button
            type="button"
            class="nb-btn bg-[#83CEE8] py-2 text-[11px] text-[#18181B]"
            @click="lockNow"
          >
            <Lock class="h-3 w-3" />
            <span>Kunci</span>
          </button>
          <button
            type="button"
            class="nb-btn bg-[#FF7A59] py-2 text-[11px] text-[#18181B]"
            @click="openPinModal('disable')"
          >
            <ShieldOff class="h-3 w-3" />
            <span>Matikan</span>
          </button>
        </div>

        <div class="border-t-2 border-[#18181B]/15 pt-2.5">
          <p class="mb-1.5 text-[10px] font-bold uppercase tracking-wide text-[#18181B]/80">
            Kunci Otomatis
          </p>
          <div class="grid grid-cols-3 gap-1.5">
            <button
              v-for="opt in timeoutOptions"
              :key="opt.value"
              type="button"
              class="nb-pill py-1.5 text-[11px]"
              :class="
                autoLockTimeout === opt.value
                  ? 'bg-[#18181B] font-bold text-white'
                  : 'bg-white text-[#18181B] hover:bg-zinc-50'
              "
              @click="handleSelectTimeout(opt.value)"
            >
              {{ opt.label }}
            </button>
          </div>
        </div>
      </template>
    </div>

    <!-- Kelola Kategori Section -->
    <div class="space-y-2.5">
      <div class="flex items-center justify-between gap-2">
        <div>
          <h2 class="font-display text-sm font-extrabold text-[#18181B]">
            Kelola Kategori
          </h2>
          <p class="text-[11px] text-zinc-600">
            Kelompokkan pengeluaran &amp; pemasukanmu.
          </p>
        </div>
        <button
          type="button"
          aria-label="Tambah kategori baru"
          class="nb-icon-btn h-9 w-9 shrink-0 bg-[#A6F48C] text-[#18181B]"
          @click="openAddCategoryModal"
        >
          <Plus class="h-4 w-4" :stroke-width="2.75" />
        </button>
      </div>

      <!-- Segmented Tabs -->
      <div class="grid grid-cols-2 gap-1.5">
        <button
          type="button"
          class="nb-pill py-2 text-xs"
          :class="
            activeTab === 'expense'
              ? 'bg-[#FF7A59] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
              : 'bg-white text-[#18181B] hover:bg-zinc-50'
          "
          @click="activeTab = 'expense'"
        >
          Pengeluaran
        </button>
        <button
          type="button"
          class="nb-pill py-2 text-xs"
          :class="
            activeTab === 'income'
              ? 'bg-[#A6F48C] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
              : 'bg-white text-[#18181B] hover:bg-zinc-50'
          "
          @click="activeTab = 'income'"
        >
          Pemasukan
        </button>
      </div>

      <!-- Loading Skeletons -->
      <div v-if="isLoadingCategories" class="space-y-1.5">
        <div
          v-for="n in 3"
          :key="n"
          class="flex items-center justify-between rounded-2xl border-2 border-[#18181B]/20 bg-white px-3.5 py-2.5"
        >
          <div class="flex items-center gap-2">
            <div class="h-3.5 w-3.5 animate-pulse rounded-full bg-zinc-200" />
            <div class="h-3.5 w-24 animate-pulse rounded bg-zinc-200" />
          </div>
          <div class="h-3.5 w-10 animate-pulse rounded bg-zinc-100" />
        </div>
      </div>

      <!-- Empty State -->
      <div
        v-else-if="filteredCategories.length === 0"
        class="nb-card bg-white p-4 text-center"
      >
        <div class="mx-auto flex h-10 w-10 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FFCB77]">
          <Tag class="h-4 w-4 text-[#18181B]" />
        </div>
        <p class="mt-2 text-xs font-bold text-[#18181B]">
          Belum ada kategori {{ activeTab === 'expense' ? 'pengeluaran' : 'pemasukan' }}
        </p>
        <p class="mt-0.5 text-[11px] text-zinc-600">
          Contoh: {{ activeTab === 'expense' ? 'Makan, Transport, Tagihan' : 'Gaji, Bonus, Freelance' }}
        </p>
      </div>

      <!-- Compact Category List -->
      <div v-else class="space-y-1.5">
        <div
          v-for="cat in filteredCategories"
          :key="cat.id"
          class="flex items-center justify-between gap-2 rounded-2xl border-2 border-[#18181B] bg-white px-3 py-2"
        >
          <div class="flex min-w-0 items-center gap-2">
            <span
              class="h-3.5 w-3.5 shrink-0 rounded-full border-2 border-[#18181B]"
              :style="{ backgroundColor: cat.color || '#64748b' }"
            />
            <span class="truncate text-xs font-bold text-[#18181B]">
              {{ cat.name }}
            </span>
            <span
              v-if="cat.is_system"
              class="nb-pill shrink-0 bg-[#FFCB77] px-2 py-0.5 text-[9px] font-bold text-[#18181B]"
            >
              <Lock class="h-2.5 w-2.5" />
              Sistem
            </span>
          </div>

          <div v-if="!cat.is_system" class="flex shrink-0 items-center gap-1">
            <button
              type="button"
              aria-label="Ubah kategori"
              class="rounded-full border-2 border-[#18181B] bg-[#FFF07C] p-1 text-[#18181B] transition hover:brightness-95"
              @click="openEditCategoryModal(cat)"
            >
              <Pencil class="h-3 w-3" />
            </button>
            <button
              type="button"
              aria-label="Hapus kategori"
              class="rounded-full border-2 border-[#18181B] bg-[#FF7A59] p-1 text-[#18181B] transition hover:brightness-95"
              @click="promptDeleteCategory(cat)"
            >
              <Trash2 class="h-3 w-3" />
            </button>
          </div>
        </div>
      </div>
    </div>

    <!-- PIN Setup / Change / Disable Modal -->
    <PinManageModal
      :open="isPinModalOpen"
      :mode="pinModalMode"
      @close="isPinModalOpen = false"
    />

    <!-- Add / Edit Category Modal -->
    <BaseModal
      :open="isCatModalOpen"
      :title="editingCategory ? 'Ubah Kategori' : 'Tambah Kategori'"
      :accent="catType === 'expense' ? 'coral' : 'mint'"
      :loading="isSavingCat"
      @close="closeCategoryModal"
    >
      <div
        v-if="catFormError"
        role="alert"
        class="mb-3 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] px-3 py-2 text-xs font-bold text-[#18181B]"
      >
        {{ catFormError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleSaveCategory">
        <div>
          <label for="cat-name" class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Nama Kategori
          </label>
          <input
            id="cat-name"
            v-model="catName"
            type="text"
            maxlength="50"
            required
            placeholder="Contoh: Makan & Minum, Gaji"
            :disabled="isSavingCat"
            class="nb-input"
          >
        </div>

        <div>
          <span class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Jenis
          </span>
          <div class="grid grid-cols-2 gap-1.5">
            <button
              type="button"
              class="nb-pill py-2 text-xs"
              :class="
                catType === 'expense'
                  ? 'bg-[#FF7A59] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                  : 'bg-white text-[#18181B] hover:bg-zinc-50'
              "
              @click="catType = 'expense'"
            >
              Pengeluaran
            </button>
            <button
              type="button"
              class="nb-pill py-2 text-xs"
              :class="
                catType === 'income'
                  ? 'bg-[#A6F48C] font-bold text-[#18181B] shadow-[2px_2px_0px_#18181B]'
                  : 'bg-white text-[#18181B] hover:bg-zinc-50'
              "
              @click="catType = 'income'"
            >
              Pemasukan
            </button>
          </div>
        </div>

        <div>
          <span class="mb-1 block text-[11px] font-bold uppercase tracking-wide text-[#18181B]">
            Warna Label
          </span>
          <div class="flex flex-wrap gap-2">
            <button
              v-for="color in colorSwatches"
              :key="color"
              type="button"
              :aria-label="`Pilih warna ${color}`"
              class="h-7 w-7 rounded-full border-2 border-[#18181B] transition"
              :class="catColor === color ? 'scale-110 ring-2 ring-[#18181B] ring-offset-2' : 'hover:scale-105'"
              :style="{ backgroundColor: color }"
              @click="catColor = color"
            />
          </div>
        </div>

        <button
          type="submit"
          :disabled="isSavingCat"
          class="nb-btn-primary w-full py-3 text-sm"
        >
          <Loader2 v-if="isSavingCat" class="h-4 w-4 animate-spin" />
          <span>{{ isSavingCat ? 'Menyimpan...' : editingCategory ? 'Simpan Perubahan' : 'Tambah Kategori' }}</span>
        </button>
      </form>
    </BaseModal>

    <!-- Delete Category Confirmation Modal -->
    <ConfirmModal
      :open="Boolean(deleteTarget)"
      title="Hapus Kategori Ini?"
      :description="`Kategori &quot;${deleteTarget?.name}&quot; akan dihapus. Transaksi lama yang memakai kategori ini tetap tersimpan tanpa kategori.`"
      confirm-text="Ya, Hapus"
      variant="danger"
      :loading="isDeletingCat"
      @confirm="confirmDeleteCategory"
      @cancel="deleteTarget = null"
    />

    <!-- Sign Out Confirmation Modal -->
    <ConfirmModal
      :open="isSignOutModalOpen"
      title="Keluar dari Fintracko?"
      description="Kamu perlu masuk lagi menggunakan Email & Kata Sandi untuk membuka catatan keuanganmu."
      confirm-text="Ya, Keluar"
      variant="danger"
      :loading="isSigningOut"
      @confirm="confirmSignOut"
      @cancel="isSignOutModalOpen = false"
    />
  </section>
</template>
