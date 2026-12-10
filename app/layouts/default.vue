<script setup lang="ts">
import {
  ArrowLeftRight,
  HandCoins,
  LayoutDashboard,
  Lock,
  Plus,
  Settings,
  ShieldCheck,
  Wallet,
  X,
} from 'lucide-vue-next'

const route = useRoute()
const user = useSupabaseUser()
const { openQuickAdd } = useFinanceState()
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
  },
  { immediate: true },
)

onMounted(() => {
  initPinState()
  document.addEventListener('visibilitychange', handleVisibilityChange)
})

onBeforeUnmount(() => {
  document.removeEventListener('visibilitychange', handleVisibilityChange)
})
</script>

<template>
  <div class="min-h-dvh bg-[#FAF8F5] text-[#18181B]">
    <div class="mx-auto flex min-h-dvh w-full max-w-md flex-col bg-[#FAF8F5]">
      <!-- Compact Top Header -->
      <header class="sticky top-0 z-20 flex items-center justify-between bg-[#FAF8F5]/95 px-3.5 pb-2 pt-3 backdrop-blur">
        <NuxtLink to="/" class="flex items-center gap-2">
          <div class="flex h-9 w-9 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#A88BF5] font-display text-sm font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B]">
            F
          </div>
          <span class="font-display text-base font-extrabold tracking-tight text-[#18181B]">Fintracko</span>
        </NuxtLink>

        <div class="flex items-center gap-1.5">
          <button
            v-if="isPinEnabled"
            type="button"
            aria-label="Kunci aplikasi sekarang"
            class="nb-icon-btn h-8 w-8 bg-[#FFF07C] text-[#18181B]"
            @click="lockNow"
          >
            <Lock class="h-3.5 w-3.5" :stroke-width="2.5" />
          </button>
          <span class="nb-pill bg-[#FFCB77] px-2.5 py-0.5 text-[10px] font-bold text-[#18181B]">
            v1.0
          </span>
        </div>
      </header>

      <!-- Dismissible Quick PIN Setup Suggestion Banner -->
      <div
        v-if="isInitialized && !isPinEnabled && !pinBannerDismissed && route.path !== '/settings'"
        class="px-3.5 pt-1"
      >
        <div class="flex items-center justify-between gap-2 rounded-2xl border-2 border-[#18181B] bg-[#FFF07C] px-3 py-2">
          <div class="flex min-w-0 items-center gap-2">
            <ShieldCheck class="h-4 w-4 shrink-0 text-[#18181B]" :stroke-width="2.5" />
            <p class="truncate text-[11px] font-bold text-[#18181B]">
              Pasang PIN 6 angka biar buka aplikasi lebih cepat &amp; aman!
            </p>
          </div>
          <div class="flex shrink-0 items-center gap-1">
            <button
              type="button"
              class="nb-pill bg-white px-2.5 py-0.5 text-[10px] font-bold text-[#18181B] hover:bg-[#A6F48C]"
              @click="showQuickPinSetup = true"
            >
              Pasang
            </button>
            <button
              type="button"
              aria-label="Tutup saran PIN"
              class="rounded-full p-0.5 text-[#18181B]/70 hover:bg-black/10"
              @click="dismissPinBanner"
            >
              <X class="h-3.5 w-3.5" />
            </button>
          </div>
        </div>
      </div>

      <!-- Main Content -->
      <main class="flex-1 px-3.5 pb-32 pt-2.5">
        <slot />
      </main>
    </div>

    <!-- Full-Screen PIN Lock Overlay -->
    <PinLockScreen />

    <!-- Quick PIN Setup Modal (from banner) -->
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
    <div class="pointer-events-none fixed inset-x-0 bottom-20 z-30 mx-auto flex max-w-md justify-end px-4 pb-1">
      <button
        type="button"
        aria-label="Catat transaksi baru"
        class="pointer-events-auto flex h-13 w-13 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#A6F48C] p-3 text-[#18181B] shadow-[3px_3px_0px_#18181B] transition hover:brightness-95 active:translate-x-[2px] active:translate-y-[2px] active:shadow-none focus:outline-none focus:ring-2 focus:ring-[#18181B] focus:ring-offset-2"
        @click="openQuickAdd()"
      >
        <Plus class="h-6 w-6" :stroke-width="2.75" />
      </button>
    </div>

    <!-- Floating Pill Bottom Navigation -->
    <div class="pointer-events-none fixed inset-x-0 bottom-0 z-30 mx-auto max-w-md px-3.5 pb-3.5">
      <nav
        aria-label="Navigasi utama"
        class="pointer-events-auto flex items-center justify-between gap-1 rounded-full border-2 border-[#18181B] bg-[#18181B] p-1.5 shadow-[0_6px_20px_rgba(24,24,27,0.18)]"
      >
        <NuxtLink
          v-for="item in navItems"
          :key="item.to"
          :to="item.to"
          :aria-label="item.label"
          class="flex items-center justify-center rounded-full transition-all duration-200"
          :class="
            isActive(item.to)
              ? 'gap-1.5 bg-white px-3.5 py-2 text-xs font-bold text-[#18181B]'
              : 'h-10 w-10 bg-[#323236] text-white/80 hover:bg-[#3f3f46] hover:text-white'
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
