<script setup lang="ts">
import { X } from 'lucide-vue-next'

export type ModalAccent =
  | 'lavender'
  | 'mint'
  | 'coral'
  | 'peach'
  | 'pink'
  | 'sky'
  | 'lemon'
  | 'white'

const props = withDefaults(
  defineProps<{
    open: boolean
    title: string
    subtitle?: string
    accent?: ModalAccent
    loading?: boolean
    maxWidth?: 'sm' | 'md'
  }>(),
  {
    subtitle: '',
    accent: 'white',
    loading: false,
    maxWidth: 'md',
  },
)

const emit = defineEmits<{
  close: []
}>()

const accentBgClass = computed(() => {
  const map: Record<ModalAccent, string> = {
    lavender: 'bg-purple-300 text-black',
    mint: 'bg-emerald-300 text-black',
    coral: 'bg-rose-300 text-black',
    peach: 'bg-orange-300 text-black',
    pink: 'bg-rose-300 text-black',
    sky: 'bg-blue-300 text-black',
    lemon: 'bg-yellow-300 text-black',
    white: 'bg-white dark:bg-gray-800 text-black dark:text-white',
  }
  return map[props.accent]
})

function handleClose() {
  if (!props.loading) {
    emit('close')
  }
}

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'Escape' && props.open && !props.loading) {
    emit('close')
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
    <Transition
      enter-active-class="transition duration-100 ease-out"
      enter-from-class="opacity-0"
      enter-to-class="opacity-100"
      leave-active-class="transition duration-100 ease-in"
      leave-from-class="opacity-100"
      leave-to-class="opacity-0"
    >
      <div
        v-if="open"
        class="fixed inset-0 z-50 flex items-end justify-center bg-black/70 p-0 sm:items-center sm:p-4"
        role="dialog"
        aria-modal="true"
        @click.self="handleClose"
      >
        <div
          class="flex max-h-[92dvh] w-full flex-col overflow-hidden rounded-t-2xl border-4 border-black dark:border-white bg-[#FFFBEB] dark:bg-gray-900 font-body shadow-[10px_10px_0_0_#000] dark:shadow-[10px_10px_0_0_#fff] sm:rounded-2xl"
          :class="maxWidth === 'sm' ? 'max-w-sm' : 'max-w-md'"
        >
          <!-- Deeper Pastel Header Strip -->
          <div
            class="flex items-center justify-between gap-3 border-b-4 border-black dark:border-white px-4 py-3.5"
            :class="accentBgClass"
          >
            <div class="min-w-0">
              <h2 class="truncate font-body text-base font-semibold tracking-tight">
                {{ title }}
              </h2>
              <p v-if="subtitle" class="truncate font-body text-xs font-normal opacity-80">
                {{ subtitle }}
              </p>
            </div>
            <button
              type="button"
              aria-label="Tutup jendela"
              :disabled="loading"
              class="flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border-2 border-black bg-white text-black shadow-[2px_2px_0_0_#000] transition-all duration-100 hover:-translate-y-0.5 active:translate-y-0.5 active:shadow-none disabled:opacity-50"
              @click="handleClose"
            >
              <X class="h-4 w-4" :stroke-width="2.5" />
            </button>
          </div>

          <!-- Scrollable Body -->
          <div class="flex-1 overflow-y-auto px-4 py-4">
            <slot />
          </div>

          <!-- Optional Footer -->
          <div
            v-if="$slots.footer"
            class="border-t-4 border-black dark:border-white bg-white dark:bg-gray-800 px-4 py-3"
          >
            <slot name="footer" />
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>
