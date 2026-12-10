<script setup lang="ts">
import { Delete, Lock } from 'lucide-vue-next'
import type { Database } from '~/types/database.types'

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const { isLocked, verifyPin, clearLocalPinCache } = usePinLock()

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
    }
    else {
      isWrong.value = true
      errorText.value = 'PIN salah. Coba masukkan lagi ya.'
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
      class="fixed inset-0 z-[100] flex flex-col items-center justify-between bg-[#FAF8F5] px-5 py-8 text-[#18181B]"
    >
      <!-- Top Brand & Status -->
      <div class="flex flex-col items-center text-center">
        <div class="flex h-14 w-14 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#A88BF5] font-display text-xl font-extrabold text-[#18181B] shadow-[3px_3px_0px_#18181B]">
          F
        </div>
        <span class="nb-pill mt-3 bg-[#FFF07C] px-3 py-1 text-[11px] font-bold text-[#18181B]">
          <Lock class="h-3 w-3" :stroke-width="2.5" />
          Terkunci
        </span>
        <h1 class="mt-2.5 font-display text-xl font-extrabold text-[#18181B]">
          Masukkan PIN Fintracko
        </h1>
        <p class="mt-0.5 text-xs text-zinc-600">
          {{ user?.email ?? 'Masukkan 6 angka PIN kamu' }}
        </p>

        <!-- 6 Dot Indicators -->
        <div
          class="mt-6 flex items-center gap-3.5"
          :class="{ 'animate-nb-shake': isWrong }"
        >
          <span
            v-for="idx in 6"
            :key="idx"
            class="h-4 w-4 rounded-full border-2 border-[#18181B] transition-all duration-150"
            :class="
              isWrong
                ? 'bg-[#FF7A59] scale-110'
                : digits.length >= idx
                  ? 'bg-[#A6F48C] scale-110'
                  : 'bg-white'
            "
          />
        </div>

        <!-- Error Feedback -->
        <div class="mt-3 min-h-[28px]">
          <span
            v-if="errorText"
            class="nb-pill bg-[#FF7A59] px-3 py-1 text-xs font-bold text-[#18181B]"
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
            class="flex h-16 w-16 items-center justify-center rounded-full border-2 border-[#18181B] bg-white font-display text-2xl font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:bg-[#FFF07C] active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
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
            class="flex h-16 w-16 items-center justify-center rounded-full border-2 border-[#18181B] bg-white font-display text-2xl font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:bg-[#FFF07C] active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
            @click="appendDigit('0')"
          >
            0
          </button>
          <button
            type="button"
            aria-label="Hapus angka"
            :disabled="isVerifying || digits.length === 0"
            class="flex h-16 w-16 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FFCB77] text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:brightness-95 active:translate-x-[1px] active:translate-y-[1px] active:shadow-none disabled:opacity-40"
            @click="removeDigit"
          >
            <Delete class="h-6 w-6" :stroke-width="2.25" />
          </button>
        </div>
      </div>

      <!-- Forgot PIN Fallback -->
      <button
        type="button"
        class="text-xs font-bold text-zinc-600 underline decoration-2 underline-offset-4 hover:text-[#18181B]"
        @click="showForgotModal = true"
      >
        Lupa PIN? Masuk ulang dengan Email
      </button>

      <!-- Confirm Sign Out Modal -->
      <ConfirmModal
        :open="showForgotModal"
        title="Masuk Ulang dengan Email?"
        description="Kamu akan keluar dari sesi sekarang agar bisa masuk lagi dengan Email & Kata Sandi, lalu mengatur ulang PIN di Pengaturan."
        confirm-text="Ya, Keluar"
        variant="warning"
        :loading="isSigningOut"
        @confirm="confirmSignOutForForgotPin"
        @cancel="showForgotModal = false"
      />
    </div>
  </Teleport>
</template>
