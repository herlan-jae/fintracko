<script setup lang="ts">
import { Delete, Loader2 } from 'lucide-vue-next'

export type PinModalMode = 'setup' | 'change' | 'disable'

const props = defineProps<{
  open: boolean
  mode: PinModalMode
}>()

const emit = defineEmits<{
  close: []
  done: []
}>()

const toast = useToast()
const { setupPin, changePin, disablePin } = usePinLock()

type Step = 'verify_old' | 'enter_new' | 'confirm_new' | 'verify_disable'

const step = ref<Step>('enter_new')
const digits = ref('')
const oldPin = ref('')
const newPin = ref('')
const isWrong = ref(false)
const isSaving = ref(false)
const errorMessage = ref<string | null>(null)

const keypadRows = [
  ['1', '2', '3'],
  ['4', '5', '6'],
  ['7', '8', '9'],
]

const modalTitle = computed(() => {
  if (props.mode === 'setup') {
    return 'Pasang PIN 6 Angka'
  }
  if (props.mode === 'change') {
    return 'Ubah PIN'
  }
  return 'Matikan PIN'
})

const modalAccent = computed(() => {
  if (props.mode === 'setup') {
    return 'mint' as const
  }
  if (props.mode === 'change') {
    return 'lemon' as const
  }
  return 'coral' as const
})

const stepInstruction = computed(() => {
  switch (step.value) {
    case 'verify_old':
      return 'Masukkan PIN lama kamu saat ini'
    case 'enter_new':
      return 'Buat 6 angka PIN baru'
    case 'confirm_new':
      return 'Ulangi 6 angka PIN baru untuk konfirmasi'
    case 'verify_disable':
      return 'Masukkan PIN saat ini untuk mematikan kunci'
  }
})

function resetModal() {
  digits.value = ''
  oldPin.value = ''
  newPin.value = ''
  isWrong.value = false
  isSaving.value = false
  errorMessage.value = null

  if (props.mode === 'setup') {
    step.value = 'enter_new'
  }
  else if (props.mode === 'change') {
    step.value = 'verify_old'
  }
  else {
    step.value = 'verify_disable'
  }
}

watch(
  () => [props.open, props.mode],
  ([isOpen]) => {
    if (isOpen) {
      resetModal()
    }
  },
)

function triggerError(msg: string) {
  errorMessage.value = msg
  isWrong.value = true
  setTimeout(() => {
    digits.value = ''
    isWrong.value = false
  }, 400)
}

async function handleSixDigits(code: string) {
  if (step.value === 'verify_old') {
    oldPin.value = code
    digits.value = ''
    step.value = 'enter_new'
    return
  }

  if (step.value === 'enter_new') {
    newPin.value = code
    digits.value = ''
    step.value = 'confirm_new'
    return
  }

  if (step.value === 'confirm_new') {
    if (code !== newPin.value) {
      triggerError('PIN konfirmasi tidak cocok. Coba ulangi lagi.')
      return
    }

    isSaving.value = true
    const res = props.mode === 'change'
      ? await changePin(oldPin.value, newPin.value)
      : await setupPin(newPin.value)
    isSaving.value = false

    if (!res.ok) {
      if (props.mode === 'change' && res.error?.includes('PIN lama')) {
        step.value = 'verify_old'
        oldPin.value = ''
        newPin.value = ''
      }
      triggerError(res.error || 'Gagal menyimpan PIN.')
      return
    }

    toast.success(props.mode === 'change' ? 'PIN berhasil diubah!' : 'PIN 6 angka aktif!')
    emit('done')
    emit('close')
    return
  }

  if (step.value === 'verify_disable') {
    isSaving.value = true
    const res = await disablePin(code)
    isSaving.value = false

    if (!res.ok) {
      triggerError(res.error || 'PIN salah.')
      return
    }

    toast.success('Kunci PIN dimatikan.')
    emit('done')
    emit('close')
  }
}

async function appendDigit(d: string) {
  if (isSaving.value || digits.value.length >= 6) {
    return
  }
  errorMessage.value = null
  isWrong.value = false
  digits.value += d

  if (digits.value.length === 6) {
    await handleSixDigits(digits.value)
  }
}

function removeDigit() {
  if (isSaving.value || digits.value.length === 0) {
    return
  }
  digits.value = digits.value.slice(0, -1)
}
</script>

<template>
  <BaseModal
    :open="open"
    :title="modalTitle"
    :subtitle="stepInstruction"
    :accent="modalAccent"
    :loading="isSaving"
    max-width="sm"
    @close="emit('close')"
  >
    <div class="flex flex-col items-center py-2">
      <!-- 6 Dot Indicators -->
      <div
        class="flex items-center gap-3"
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
                ? 'bg-[#A88BF5] scale-110'
                : 'bg-white'
          "
        />
      </div>

      <!-- Status / Error -->
      <div class="mt-3 min-h-[26px] text-center">
        <span
          v-if="isSaving"
          class="inline-flex items-center gap-1.5 text-xs font-bold text-[#18181B]"
        >
          <Loader2 class="h-3.5 w-3.5 animate-spin" />
          Menyimpan...
        </span>
        <span
          v-else-if="errorMessage"
          class="nb-pill bg-[#FF7A59] px-3 py-0.5 text-[11px] font-bold text-[#18181B]"
        >
          {{ errorMessage }}
        </span>
      </div>

      <!-- Compact Tactile Keypad -->
      <div class="mt-3 w-full max-w-[244px] space-y-2.5">
        <div
          v-for="(row, rIdx) in keypadRows"
          :key="rIdx"
          class="grid grid-cols-3 place-items-center gap-2.5"
        >
          <button
            v-for="num in row"
            :key="num"
            type="button"
            :disabled="isSaving"
            class="flex h-14 w-14 items-center justify-center rounded-full border-2 border-[#18181B] bg-white font-display text-xl font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:bg-[#FFF07C] active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
            @click="appendDigit(num)"
          >
            {{ num }}
          </button>
        </div>

        <div class="grid grid-cols-3 place-items-center gap-2.5">
          <div />
          <button
            type="button"
            :disabled="isSaving"
            class="flex h-14 w-14 items-center justify-center rounded-full border-2 border-[#18181B] bg-white font-display text-xl font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:bg-[#FFF07C] active:translate-x-[1px] active:translate-y-[1px] active:shadow-none"
            @click="appendDigit('0')"
          >
            0
          </button>
          <button
            type="button"
            aria-label="Hapus angka"
            :disabled="isSaving || digits.length === 0"
            class="flex h-14 w-14 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#FFCB77] text-[#18181B] shadow-[2px_2px_0px_#18181B] transition hover:brightness-95 active:translate-x-[1px] active:translate-y-[1px] active:shadow-none disabled:opacity-40"
            @click="removeDigit"
          >
            <Delete class="h-5 w-5" :stroke-width="2.25" />
          </button>
        </div>
      </div>
    </div>
  </BaseModal>
</template>
