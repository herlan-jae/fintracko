<script setup lang="ts">
import {
  ArrowLeftRight,
  HandCoins,
  LayoutDashboard,
  Lock,
  Moon,
  Plus,
  Settings,
  ShieldCheck,
  Sun,
  Wallet,
  X,
} from 'lucide-vue-next'

const route = useRoute()
const user = useSupabaseUser()
const { openQuickAdd } = useFinanceState()
const { isDark, initTheme, toggleTheme } = useTheme()
const {
  isPinEnabled,
  isInitialized,
  pinBannerDismissed,
  initPinState,
  checkAutoLockOnResume,
  recordActivity,
  lockNow,
  dismissPinBanner,
} = usePinLock()
const { refreshProfile } = useProfile()

const showQuickPinSetup = ref(false)

const navItems = [
  { label: 'Beranda', to: '/', icon: LayoutDashboard },
  { label: 'Transaksi', to: '/transactions', icon: ArrowLeftRight },
  { label: 'Akun', to: '/accounts', icon: Wallet },
  { label: 'Hutang', to: '/debts', icon: HandCoins },
  { label: 'Atur', to: '/settings', icon: Settings },
]

function isActive(path: string): boolean {
  if (path === '/') {
    return route.path === '/'
  }
  return route.path.startsWith(path)
}

function handleVisibilityChange() {
  if (document.visibilityState === 'hidden') {
    recordActivity()
  }
  else if (document.visibilityState === 'visible') {
    checkAutoLockOnResume()
  }
}

watch(
  () => user.value?.sub,
  () => {
    initPinState()
    void refreshProfile()
  },
  { immediate: true },
)

onMounted(() => {
  initTheme()
  initPinState()
  void refreshProfile()
  document.addEventListener('visibilitychange', handleVisibilityChange)
})

onBeforeUnmount(() => {
  document.removeEventListener('visibilitychange', handleVisibilityChange)
})
</script>

<template>
  <div class="min-h-dvh bg-[#FDFBF7] dark:bg-gray-950 text-black dark:text-white font-body transition-colors duration-100">
    <div class="mx-auto flex min-h-dvh w-full max-w-md flex-col">
      <!-- Topbar (border-b-4, deeper pastel light / gray-900 dark) -->
      <header class="sticky top-0 z-20 flex items-center justify-between border-b-4 border-black dark:border-white bg-orange-300 dark:bg-gray-900 px-4 py-3 shadow-[0_4px_0_0_#000] dark:shadow-[0_4px_0_0_#fff]">
        <NuxtLink to="/" class="flex items-center gap-2.5">
          <div class="flex h-10 w-10 items-center justify-center rounded-xl border-3 border-black bg-yellow-300 font-heading font-black text-base text-black shadow-[2px_2px_0_0_#000]">
            F
          </div>
          <span class="font-heading font-black text-lg uppercase tracking-tighter text-black dark:text-white">
            FINTRACKO
          </span>
        </NuxtLink>

        <div class="flex items-center gap-2">
          <button
            v-if="isPinEnabled"
            type="button"
            aria-label="Kunci aplikasi sekarang"
            class="btn-brutal-icon h-9 w-9 bg-yellow-300 text-black"
            @click="lockNow"
          >
            <Lock class="h-4 w-4" :stroke-width="2.5" />
          </button>

          <button
            type="button"
            :aria-label="isDark ? 'Ganti ke mode terang' : 'Ganti ke mode gelap'"
            class="btn-brutal-icon h-9 w-9 bg-white dark:bg-gray-800 text-black dark:text-white dark:border-white"
            @click="toggleTheme"
          >
            <Sun v-if="isDark" class="h-4 w-4" :stroke-width="2.5" />
            <Moon v-else class="h-4 w-4" :stroke-width="2.5" />
          </button>
        </div>
      </header>

      <!-- Dismissible Quick PIN Setup Banner -->
      <div
        v-if="isInitialized && !isPinEnabled && !pinBannerDismissed && route.path !== '/settings'"
        class="px-4 pt-3"
      >
        <div class="flex items-center justify-between gap-2 rounded-xl border-3 border-black bg-yellow-300 px-3 py-2 text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          <div class="flex min-w-0 items-center gap-2">
            <ShieldCheck class="h-4 w-4 shrink-0 text-black" :stroke-width="2.25" />
            <p class="truncate font-body text-xs font-medium text-black">
              Pasang PIN 6 angka biar buka aplikasi lebih cepat.
            </p>
          </div>
          <div class="flex shrink-0 items-center gap-1">
            <button
              type="button"
              class="rounded-lg border-2 border-black bg-emerald-400 hover:bg-emerald-500 px-2.5 py-0.5 font-body text-xs font-semibold text-black shadow-[2px_2px_0_0_#000] transition-all duration-100"
              @click="showQuickPinSetup = true"
            >
              Pasang
            </button>
            <button
              type="button"
              aria-label="Tutup saran PIN"
              class="rounded-lg p-1 text-black/70 hover:bg-black/10"
              @click="dismissPinBanner"
            >
              <X class="h-3.5 w-3.5" />
            </button>
          </div>
        </div>
      </div>

      <!-- Main Content -->
      <main class="flex-1 px-4 pb-36 pt-4">
        <slot />
      </main>
    </div>

    <!-- Full-Screen PIN Lock Overlay -->
    <PinLockScreen />

    <!-- Quick PIN Setup Modal -->
    <PinManageModal
      :open="showQuickPinSetup"
      mode="setup"
      @close="showQuickPinSetup = false"
    />

    <!-- Global Toast Notifications -->
    <ToastContainer />

    <!-- Quick-Add Transaction Modal -->
    <QuickAddModal />

    <!-- Persistent Floating Action Button (+) -->
    <div class="pointer-events-none fixed inset-x-0 bottom-24 z-30 mx-auto flex max-w-md justify-end px-4">
      <button
        type="button"
        aria-label="Catat transaksi baru"
        class="pointer-events-auto flex h-14 w-14 items-center justify-center rounded-2xl border-4 border-black bg-emerald-400 hover:bg-emerald-500 text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff] transition-all duration-100 ease-out hover:-translate-x-0.5 hover:-translate-y-0.5 hover:shadow-[6px_6px_0_0_#000] active:translate-x-1 active:translate-y-1 active:shadow-none"
        @click="openQuickAdd()"
      >
        <Plus class="h-7 w-7" :stroke-width="2.75" />
      </button>
    </div>

    <!-- Floating Bottom Navigation Dock (zero-blur hard shadow) -->
    <div class="pointer-events-none fixed inset-x-0 bottom-0 z-30 mx-auto max-w-md px-4 pb-3.5">
      <nav
        aria-label="Navigasi utama"
        class="pointer-events-auto flex items-center justify-between gap-1 rounded-2xl border-4 border-black dark:border-white bg-white dark:bg-gray-900 p-1.5 shadow-[6px_6px_0_0_#000] dark:shadow-[6px_6px_0_0_#fff]"
      >
        <NuxtLink
          v-for="item in navItems"
          :key="item.to"
          :to="item.to"
          :aria-label="item.label"
          class="flex items-center justify-center rounded-xl font-body text-xs transition-all duration-100"
          :class="
            isActive(item.to)
              ? 'gap-1.5 border-2 border-black bg-emerald-400 px-3 py-2 font-semibold text-black shadow-[2px_2px_0_0_#000]'
              : 'h-10 w-10 border-2 border-transparent text-black/75 dark:text-white/75 hover:bg-yellow-200 hover:text-black dark:hover:bg-gray-800 dark:hover:text-white'
          "
        >
          <component
            :is="item.icon"
            class="h-4 w-4 shrink-0"
            :stroke-width="isActive(item.to) ? 2.5 : 2"
          />
          <span v-if="isActive(item.to)" class="whitespace-nowrap">
            {{ item.label }}
          </span>
        </NuxtLink>
      </nav>
    </div>
  </div>
</template>
