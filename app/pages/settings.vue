<script setup lang="ts">
import {
  KeyRound,
  Loader2,
  Lock,
  LogOut,
  Moon,
  Pencil,
  Plus,
  ShieldCheck,
  ShieldOff,
  Sun,
  Tag,
  Trash2,
} from 'lucide-vue-next'
import type { PinModalMode } from '~/components/PinManageModal.vue'
import type { PinTimeout } from '~/composables/usePinLock'
import type { Category, CategoryType, Database } from '~/types/database.types'

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const toast = useToast()
const { getFriendlyErrorMessage } = useFormatters()
const { dataVersion, notifyDataChanged } = useFinanceState()
const { isDark, toggleTheme } = useTheme()
const {
  isPinEnabled,
  autoLockTimeout,
  setAutoLockTimeout,
  lockNow,
  clearLocalPinCache,
} = usePinLock()
const {
  displayName,
  avatarInitial,
  updateDisplayName,
  clearProfileCache,
} = useProfile()

const colorSwatches = [
  '#FDA4AF', // rose
  '#FDBA74', // peach
  '#FDE047', // yellow
  '#6EE7B7', // mint
  '#93C5FD', // blue
  '#D8B4FE', // lavender
  '#FB7185', // coral
  '#34D399', // emerald
  '#60A5FA', // sky
  '#94A3B8', // slate
]

const timeoutOptions: { value: PinTimeout; label: string }[] = [
  { value: 'immediate', label: 'Langsung' },
  { value: '5m', label: '5 Menit' },
  { value: '15m', label: '15 Menit' },
]

const isProfileModalOpen = ref(false)
const profileNameInput = ref('')
const isSavingProfile = ref(false)
const profileError = ref<string | null>(null)

const isPinModalOpen = ref(false)
const pinModalMode = ref<PinModalMode>('setup')

const isSignOutModalOpen = ref(false)
const isSigningOut = ref(false)

const categories = ref<Category[]>([])
const isLoadingCategories = ref(true)
const activeTab = ref<CategoryType>('expense')

const isCatModalOpen = ref(false)
const editingCategory = ref<Category | null>(null)
const catName = ref('')
const catType = ref<CategoryType>('expense')
const catColor = ref(colorSwatches[0]!)
const isSavingCat = ref(false)
const catFormError = ref<string | null>(null)

const deleteTarget = ref<Category | null>(null)
const isDeletingCat = ref(false)

const filteredCategories = computed(() =>
  categories.value.filter(c => c.type === activeTab.value),
)

function openProfileModal() {
  profileNameInput.value = displayName.value
  profileError.value = null
  isProfileModalOpen.value = true
}

function closeProfileModal() {
  if (isSavingProfile.value) {
    return
  }
  isProfileModalOpen.value = false
}

async function handleSaveProfile() {
  profileError.value = null
  const trimmed = profileNameInput.value.trim()
  if (!trimmed) {
    profileError.value = 'Nama panggilan tidak boleh kosong.'
    return
  }
  if (trimmed.length > 40) {
    profileError.value = 'Nama maksimal 40 karakter.'
    return
  }

  isSavingProfile.value = true
  try {
    const res = await updateDisplayName(trimmed)
    if (!res.ok) {
      profileError.value = res.error || 'Gagal menyimpan nama.'
      return
    }
    isProfileModalOpen.value = false
    toast.success(`Nama profil diperbarui menjadi "${trimmed}".`)
  }
  catch (err) {
    profileError.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat menyimpan nama.')
  }
  finally {
    isSavingProfile.value = false
  }
}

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
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal memuat daftar kategori.'))
  }
  finally {
    isLoadingCategories.value = false
  }
}

function openAddCategoryModal() {
  editingCategory.value = null
  catName.value = ''
  catType.value = activeTab.value
  catColor.value = activeTab.value === 'expense' ? '#FDA4AF' : '#6EE7B7'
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
  catColor.value = category.color || '#94A3B8'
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
        catFormError.value = 'Sesi kamu sudah berakhir, silakan masuk kembali.'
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
      toast.success(`Kategori "${trimmedName}" berhasil ditambahkan.`)
    }

    isCatModalOpen.value = false
    notifyDataChanged()
    await fetchCategories()
  }
  catch (err) {
    catFormError.value = getFriendlyErrorMessage(err, 'Gagal menyimpan kategori. Silakan coba lagi.')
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

    toast.success(`Kategori "${target.name}" berhasil dihapus.`)
    deleteTarget.value = null
    notifyDataChanged()
    await fetchCategories()
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Gagal menghapus kategori.'))
  }
  finally {
    isDeletingCat.value = false
  }
}

async function confirmSignOut() {
  isSigningOut.value = true
  try {
    clearLocalPinCache()
    clearProfileCache()
    const { error } = await supabase.auth.signOut()
    if (error) {
      toast.error(getFriendlyErrorMessage(error, 'Gagal keluar dari akun. Silakan coba lagi.'))
      return
    }
    isSignOutModalOpen.value = false
    await navigateTo('/login', { replace: true })
  }
  catch (err) {
    toast.error(getFriendlyErrorMessage(err, 'Terjadi kesalahan saat keluar. Silakan coba lagi.'))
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
  <section class="space-y-5 font-body">
    <!-- Page Heading -->
    <div>
      <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
        PENGATURAN
      </h1>
      <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
        Kelola profil, tampilan, PIN keamanan, dan kategori transaksi.
      </p>
    </div>

    <!-- Profil Card (Purple Deeper Pastel) -->
    <div class="card-brutal-pastel space-y-3.5 bg-purple-300 p-4">
      <div class="flex items-center gap-3">
        <div class="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl border-3 border-black bg-yellow-300 font-heading text-lg font-black text-black shadow-[3px_3px_0_0_#000]">
          {{ avatarInitial }}
        </div>
        <div class="min-w-0 flex-1">
          <p class="font-body text-xs font-normal text-black/75">
            Profil Pengguna
          </p>
          <p class="truncate font-body text-base font-semibold tracking-tight text-black">
            {{ displayName || 'Belum diatur' }}
          </p>
          <p class="truncate font-body text-xs font-normal text-black/80">
            {{ user?.email ?? 'Pengguna' }}
          </p>
        </div>
      </div>

      <div class="grid grid-cols-2 gap-2.5">
        <button
          type="button"
          class="btn-brutal-sm border-black bg-white hover:bg-yellow-200 py-2.5 text-black"
          @click="openProfileModal"
        >
          <Pencil class="h-3.5 w-3.5" :stroke-width="2.25" />
          <span>Ubah Nama</span>
        </button>

        <button
          type="button"
          class="btn-brutal-sm border-black bg-rose-400 hover:bg-rose-500 py-2.5 text-black"
          @click="isSignOutModalOpen = true"
        >
          <LogOut class="h-3.5 w-3.5" :stroke-width="2.25" />
          <span>Keluar</span>
        </button>
      </div>
    </div>

    <!-- Tampilan (Light / Dark Mode) -->
    <div class="stat-brutal flex items-center justify-between gap-3 bg-blue-300 p-3.5">
      <div class="flex items-center gap-2.5">
        <div class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border-2 border-black bg-white text-black">
          <Moon v-if="isDark" class="h-4 w-4" :stroke-width="2.25" />
          <Sun v-else class="h-4 w-4" :stroke-width="2.25" />
        </div>
        <div>
          <h2 class="font-body text-sm font-semibold tracking-tight text-black">
            Tema Tampilan
          </h2>
          <p class="font-body text-xs font-normal text-black/75">
            {{ isDark ? 'Mode Gelap aktif' : 'Mode Terang aktif' }}
          </p>
        </div>
      </div>

      <button
        type="button"
        class="btn-brutal-sm border-black bg-yellow-300 hover:bg-amber-400 px-3.5 py-2 text-black"
        @click="toggleTheme"
      >
        {{ isDark ? 'Mode Terang' : 'Mode Gelap' }}
      </button>
    </div>

    <!-- Keamanan & PIN Card -->
    <div
      class="card-brutal-pastel space-y-3.5 p-4"
      :class="isPinEnabled ? 'bg-emerald-300' : 'bg-yellow-300'"
    >
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-2.5">
          <div class="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border-2 border-black bg-white text-black">
            <ShieldCheck v-if="isPinEnabled" class="h-4 w-4" :stroke-width="2.25" />
            <KeyRound v-else class="h-4 w-4" :stroke-width="2.25" />
          </div>
          <div>
            <h2 class="font-body text-sm font-semibold tracking-tight text-black">
              Keamanan &amp; PIN
            </h2>
            <p class="font-body text-xs font-normal text-black/75">
              Akses cepat pakai 6 angka tanpa login ulang
            </p>
          </div>
        </div>

        <span
          class="pill-brutal shrink-0 px-2.5 py-0.5 font-medium text-black"
          :class="isPinEnabled ? 'bg-white' : 'bg-orange-300'"
        >
          {{ isPinEnabled ? 'Aktif' : 'Belum Aktif' }}
        </span>
      </div>

      <div v-if="!isPinEnabled">
        <button
          type="button"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-2.5 text-black"
          @click="openPinModal('setup')"
        >
          <KeyRound class="h-4 w-4" />
          <span>Pasang PIN 6 Angka</span>
        </button>
      </div>

      <template v-else>
        <div class="grid grid-cols-3 gap-2">
          <button
            type="button"
            class="btn-brutal-sm border-black bg-yellow-300 hover:bg-amber-400 py-2 text-black"
            @click="openPinModal('change')"
          >
            <KeyRound class="h-3.5 w-3.5" />
            <span>Ubah</span>
          </button>
          <button
            type="button"
            class="btn-brutal-sm border-black bg-blue-400 hover:bg-blue-500 py-2 text-black"
            @click="lockNow"
          >
            <Lock class="h-3.5 w-3.5" />
            <span>Kunci</span>
          </button>
          <button
            type="button"
            class="btn-brutal-sm border-black bg-rose-400 hover:bg-rose-500 py-2 text-black"
            @click="openPinModal('disable')"
          >
            <ShieldOff class="h-3.5 w-3.5" />
            <span>Matikan</span>
          </button>
        </div>

        <div class="border-t-2 border-black/20 pt-3">
          <p class="mb-2 font-body text-xs font-medium text-black">
            Kunci Otomatis
          </p>
          <div class="grid grid-cols-3 gap-2">
            <button
              v-for="opt in timeoutOptions"
              :key="opt.value"
              type="button"
              class="rounded-lg border-2 border-black py-1.5 font-body text-xs font-semibold transition-all duration-100"
              :class="
                autoLockTimeout === opt.value
                  ? 'bg-black text-white shadow-[2px_2px_0_0_#000]'
                  : 'bg-white text-black hover:bg-yellow-200'
              "
              @click="handleSelectTimeout(opt.value)"
            >
              {{ opt.label }}
            </button>
          </div>
        </div>
      </template>
    </div>

    <!-- Kelola Kategori Section Card -->
    <section class="card-brutal space-y-3.5 p-4">
      <div class="flex items-center justify-between gap-2 border-b-4 border-black dark:border-white pb-3">
        <div>
          <h2 class="font-body text-base font-semibold tracking-tight text-black dark:text-white">
            Kelola Kategori
          </h2>
          <p class="font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Kelompokkan pengeluaran dan pemasukanmu.
          </p>
        </div>
        <button
          type="button"
          aria-label="Tambah kategori baru"
          class="btn-brutal-icon h-9 w-9 shrink-0 bg-emerald-400 hover:bg-emerald-500 text-black"
          @click="openAddCategoryModal"
        >
          <Plus class="h-4 w-4" :stroke-width="2.75" />
        </button>
      </div>

      <!-- Segmented Tabs -->
      <div class="grid grid-cols-2 gap-2">
        <button
          type="button"
          class="btn-brutal-sm py-2"
          :class="
            activeTab === 'expense'
              ? 'border-black bg-rose-400 text-black'
              : 'bg-white dark:bg-gray-900 text-black dark:text-white'
          "
          @click="activeTab = 'expense'"
        >
          Pengeluaran
        </button>
        <button
          type="button"
          class="btn-brutal-sm py-2"
          :class="
            activeTab === 'income'
              ? 'border-black bg-emerald-400 text-black'
              : 'bg-white dark:bg-gray-900 text-black dark:text-white'
          "
          @click="activeTab = 'income'"
        >
          Pemasukan
        </button>
      </div>

      <!-- Loading Skeletons -->
      <div v-if="isLoadingCategories" class="space-y-2">
        <div
          v-for="n in 3"
          :key="n"
          class="flex items-center justify-between rounded-xl border-2 border-black/20 bg-white dark:bg-gray-900 px-3.5 py-2.5"
        >
          <div class="flex items-center gap-2">
            <div class="h-3.5 w-3.5 animate-pulse rounded-full bg-gray-200 dark:bg-gray-700" />
            <div class="h-3.5 w-24 animate-pulse rounded bg-gray-200 dark:bg-gray-700" />
          </div>
          <div class="h-3.5 w-10 animate-pulse rounded bg-gray-100 dark:bg-gray-700" />
        </div>
      </div>

      <!-- Empty State -->
      <div
        v-else-if="filteredCategories.length === 0"
        class="rounded-xl border-2 border-black dark:border-white bg-amber-50 dark:bg-gray-900 p-4 text-center"
      >
        <div class="mx-auto flex h-10 w-10 items-center justify-center rounded-xl border-2 border-black bg-orange-300 text-black">
          <Tag class="h-4 w-4" />
        </div>
        <p class="mt-2 font-body text-xs font-medium text-black dark:text-white">
          Belum ada kategori {{ activeTab === 'expense' ? 'pengeluaran' : 'pemasukan' }}
        </p>
        <p class="mt-0.5 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          Contoh: {{ activeTab === 'expense' ? 'Makan, Transport, Tagihan' : 'Gaji, Bonus, Freelance' }}
        </p>
      </div>

      <!-- Category List -->
      <div v-else class="space-y-2">
        <div
          v-for="cat in filteredCategories"
          :key="cat.id"
          class="flex items-center justify-between gap-2 rounded-xl border-2 border-black dark:border-white bg-white dark:bg-gray-900 px-3 py-2.5"
        >
          <div class="flex min-w-0 items-center gap-2">
            <span
              class="h-3.5 w-3.5 shrink-0 rounded-full border-2 border-black"
              :style="{ backgroundColor: cat.color || '#94A3B8' }"
            />
            <span class="truncate font-body text-sm font-medium text-black dark:text-white">
              {{ cat.name }}
            </span>
            <span
              v-if="cat.is_system"
              class="pill-brutal shrink-0 bg-yellow-300 px-2 py-0.5 text-[10px] text-black"
            >
              <Lock class="h-2.5 w-2.5" />
              Sistem
            </span>
          </div>

          <div v-if="!cat.is_system" class="flex shrink-0 items-center gap-1.5">
            <button
              type="button"
              aria-label="Ubah kategori"
              class="rounded-lg border-2 border-black bg-blue-400 hover:bg-blue-500 p-1.5 text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
              @click="openEditCategoryModal(cat)"
            >
              <Pencil class="h-3.5 w-3.5" />
            </button>
            <button
              type="button"
              aria-label="Hapus kategori"
              class="rounded-lg border-2 border-black bg-rose-400 hover:bg-rose-500 p-1.5 text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5"
              @click="promptDeleteCategory(cat)"
            >
              <Trash2 class="h-3.5 w-3.5" />
            </button>
          </div>
        </div>
      </div>
    </section>

    <!-- Edit Profile Name Modal -->
    <BaseModal
      :open="isProfileModalOpen"
      title="Ubah Nama Profil"
      subtitle="Nama ini tampil di sapaan beranda dan layar PIN"
      accent="lavender"
      :loading="isSavingProfile"
      max-width="sm"
      @close="closeProfileModal"
    >
      <div
        v-if="profileError"
        role="alert"
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ profileError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleSaveProfile">
        <div>
          <label for="profile-display-name" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Nama Panggilan / Nama
          </label>
          <input
            id="profile-display-name"
            v-model="profileNameInput"
            type="text"
            maxlength="40"
            required
            placeholder="Contoh: Budi, Rina"
            :disabled="isSavingProfile"
            class="input-brutal"
          >
          <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
            Maksimal 40 karakter.
          </p>
        </div>

        <button
          type="submit"
          :disabled="isSavingProfile"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
        >
          <Loader2 v-if="isSavingProfile" class="h-4 w-4 animate-spin" />
          <span>{{ isSavingProfile ? 'Menyimpan...' : 'Simpan Nama' }}</span>
        </button>
      </form>
    </BaseModal>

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
        class="mb-3 rounded-xl border-3 border-black bg-rose-300 px-3.5 py-2.5 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
      >
        {{ catFormError }}
      </div>

      <form class="space-y-3.5" @submit.prevent="handleSaveCategory">
        <div>
          <label for="cat-name" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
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
            class="input-brutal"
          >
        </div>

        <div>
          <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Jenis
          </span>
          <div class="grid grid-cols-2 gap-2">
            <button
              type="button"
              class="btn-brutal-sm py-2"
              :class="
                catType === 'expense'
                  ? 'border-black bg-rose-400 text-black'
                  : 'bg-white dark:bg-gray-800 text-black dark:text-white'
              "
              @click="catType = 'expense'"
            >
              Pengeluaran
            </button>
            <button
              type="button"
              class="btn-brutal-sm py-2"
              :class="
                catType === 'income'
                  ? 'border-black bg-emerald-400 text-black'
                  : 'bg-white dark:bg-gray-800 text-black dark:text-white'
              "
              @click="catType = 'income'"
            >
              Pemasukan
            </button>
          </div>
        </div>

        <div>
          <span class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
            Warna Label
          </span>
          <div class="flex flex-wrap gap-2">
            <button
              v-for="color in colorSwatches"
              :key="color"
              type="button"
              :aria-label="`Pilih warna ${color}`"
              class="h-8 w-8 rounded-full border-2 border-black transition-all duration-100"
              :class="catColor === color ? 'scale-110 ring-2 ring-black dark:ring-white ring-offset-2' : 'hover:scale-105'"
              :style="{ backgroundColor: color }"
              @click="catColor = color"
            />
          </div>
        </div>

        <button
          type="submit"
          :disabled="isSavingCat"
          class="btn-brutal w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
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
      title="Konfirmasi Keluar"
      description="Kamu perlu masuk lagi menggunakan Email dan Kata Sandi untuk membuka catatan keuanganmu."
      confirm-text="Ya, Keluar"
      variant="danger"
      :loading="isSigningOut"
      @confirm="confirmSignOut"
      @cancel="isSignOutModalOpen = false"
    />
  </section>
</template>
