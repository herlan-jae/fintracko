<script setup lang="ts">
import { Delete, Lock } from 'lucide-vue-next'
import type { Database } from '~/types/database.types'

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const toast = useToast()
const { isLocked, verifyPin, clearLocalPinCache } = usePinLock()
const { displayName, avatarInitial, clearProfileCache } = useProfile()

const digits = ref('')
const isVerifying = ref(false)
const isWrong = ref(false)
const errorText = ref<string | null>(null)

const showForgotModal = ref(false)
const isSigningOut = ref(false)

const keypadRows = [
  ['1', '2', '3'],
  ['4', '5', '6'],
  ['7', '8', '9'],
]

async function appendDigit(d: string) {
  if (isVerifying.value || digits.value.length >= 6) {
    return
  }
  errorText.value = null
  isWrong.value = false
  digits.value += d

  if (digits.value.length === 6) {
    isVerifying.value = true
    const ok = await verifyPin(digits.value)
    isVerifying.value = false

    if (ok) {
      digits.value = ''
      errorText.value = null
      toast.success(
        displayName.value
          ? `Selamat datang kembali, ${displayName.value}!`
          : 'Selamat datang kembali!',
      )
    }
    else {
      isWrong.value = true
      errorText.value = 'PIN salah. Silakan coba lagi.'
      setTimeout(() => {
        digits.value = ''
        isWrong.value = false
      }, 420)
    }
  }
}

function removeDigit() {
  if (isVerifying.value || digits.value.length === 0) {
    return
  }
  digits.value = digits.value.slice(0, -1)
}

async function confirmSignOutForForgotPin() {
  isSigningOut.value = true
  try {
    clearLocalPinCache()
    clearProfileCache()
    await supabase.auth.signOut()
    showForgotModal.value = false
    await navigateTo('/login', { replace: true })
  }
  finally {
    isSigningOut.value = false
  }
}

function onKeydown(event: KeyboardEvent) {
  if (!isLocked.value || showForgotModal.value) {
    return
  }
  if (/^\d$/.test(event.key)) {
    void appendDigit(event.key)
  }
  else if (event.key === 'Backspace') {
    removeDigit()
  }
}

onMounted(() => {
  window.addEventListener('keydown', onKeydown)
})

onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKeydown)
})
</script>

<template>
  <Teleport to="body">
    <div
      v-if="isLocked"
      class="fixed inset-0 z-[100] flex flex-col items-center justify-between bg-[#FDFBF7] dark:bg-gray-950 px-5 py-8 font-body text-black dark:text-white"
    >
      <!-- Top Brand & Status -->
      <div class="flex flex-col items-center text-center">
        <div class="flex h-16 w-16 items-center justify-center rounded-2xl border-4 border-black bg-purple-300 font-heading font-black text-2xl text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff]">
          {{ avatarInitial }}
        </div>
        <span class="pill-brutal mt-3 bg-yellow-300 px-3 py-1 text-black shadow-[2px_2px_0_0_#000]">
          <Lock class="h-3 w-3" :stroke-width="2.5" />
          Terkunci
        </span>
        <h1 class="mt-3 font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
          {{ displayName ? `Halo, ${displayName}` : 'Masukkan PIN' }}
        </h1>
        <p class="mt-1 font-body text-xs font-normal text-gray-600 dark:text-gray-400">
          {{ displayName ? 'Masukkan 6 angka PIN kamu' : (user?.email ?? 'Masukkan 6 angka PIN kamu') }}
        </p>

        <!-- 6 Dot Indicators -->
        <div
          class="mt-6 flex items-center gap-3.5"
          :class="{ 'animate-nb-shake': isWrong }"
        >
          <span
            v-for="idx in 6"
            :key="idx"
            class="h-4 w-4 rounded-full border-3 border-black dark:border-white transition-all duration-100"
            :class="
              isWrong
                ? 'bg-rose-400 scale-110'
                : digits.length >= idx
                  ? 'bg-emerald-400 scale-110'
                  : 'bg-white dark:bg-gray-800'
            "
          />
        </div>

        <!-- Error Feedback -->
        <div class="mt-3 min-h-[30px]">
          <span
            v-if="errorText"
            class="pill-brutal bg-rose-300 px-3 py-1 font-medium text-black shadow-[2px_2px_0_0_#000]"
          >
            {{ errorText }}
          </span>
        </div>
      </div>

      <!-- Tactile Numeric Keypad -->
      <div class="w-full max-w-[280px] space-y-3">
        <div
          v-for="(row, rIdx) in keypadRows"
          :key="rIdx"
          class="grid grid-cols-3 place-items-center gap-3"
        >
          <button
            v-for="num in row"
            :key="num"
            type="button"
            :disabled="isVerifying"
            class="flex h-16 w-16 items-center justify-center rounded-2xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 font-body text-2xl font-semibold text-black dark:text-white shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff] transition-all duration-100 hover:bg-yellow-300 hover:text-black active:translate-x-1 active:translate-y-1 active:shadow-none"
            @click="appendDigit(num)"
          >
            {{ num }}
          </button>
        </div>

        <div class="grid grid-cols-3 place-items-center gap-3">
          <div />
          <button
            type="button"
            :disabled="isVerifying"
            class="flex h-16 w-16 items-center justify-center rounded-2xl border-3 border-black dark:border-white bg-white dark:bg-gray-800 font-body text-2xl font-semibold text-black dark:text-white shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff] transition-all duration-100 hover:bg-yellow-300 hover:text-black active:translate-x-1 active:translate-y-1 active:shadow-none"
            @click="appendDigit('0')"
          >
            0
          </button>
          <button
            type="button"
            aria-label="Hapus angka"
            :disabled="isVerifying || digits.length === 0"
            class="flex h-16 w-16 items-center justify-center rounded-2xl border-3 border-black bg-orange-300 hover:bg-orange-400 text-black shadow-[4px_4px_0_0_#000] dark:shadow-[4px_4px_0_0_#fff] transition-all duration-100 active:translate-x-1 active:translate-y-1 active:shadow-none disabled:opacity-40"
            @click="removeDigit"
          >
            <Delete class="h-6 w-6" :stroke-width="2.25" />
          </button>
        </div>
      </div>

      <!-- Forgot PIN Fallback -->
      <button
        type="button"
        class="font-body text-xs font-medium text-gray-600 dark:text-gray-400 underline decoration-2 underline-offset-4 hover:text-black dark:hover:text-white"
        @click="showForgotModal = true"
      >
        Lupa PIN? Masuk ulang dengan Email
      </button>

      <!-- Confirm Sign Out Modal -->
      <ConfirmModal
        :open="showForgotModal"
        title="Masuk Ulang dengan Email?"
        description="Kamu akan keluar dari sesi sekarang agar bisa masuk lagi dengan Email dan Kata Sandi, lalu mengatur ulang PIN di Pengaturan."
        confirm-text="Ya, Keluar"
        variant="warning"
        :loading="isSigningOut"
        @confirm="confirmSignOutForForgotPin"
        @cancel="showForgotModal = false"
      />
    </div>
  </Teleport>
</template>
