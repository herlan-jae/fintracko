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
    lavender: 'bg-[#A88BF5]',
    mint: 'bg-[#A6F48C]',
    coral: 'bg-[#FF7A59]',
    peach: 'bg-[#FFCB77]',
    pink: 'bg-[#FFB0F2]',
    sky: 'bg-[#83CEE8]',
    lemon: 'bg-[#FFF07C]',
    white: 'bg-white',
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
      enter-active-class="transition duration-150 ease-out"
      enter-from-class="opacity-0"
      enter-to-class="opacity-100"
      leave-active-class="transition duration-100 ease-in"
      leave-from-class="opacity-100"
      leave-to-class="opacity-0"
    >
      <div
        v-if="open"
        class="fixed inset-0 z-50 flex items-end justify-center bg-[#18181B]/60 backdrop-blur-[2px] sm:items-center sm:p-4"
        role="dialog"
        aria-modal="true"
        @click.self="handleClose"
      >
        <div
          class="flex max-h-[92dvh] w-full flex-col overflow-hidden rounded-t-3xl border-2 border-[#18181B] bg-[#FAF8F5] shadow-[4px_4px_0px_#18181B] sm:rounded-3xl"
          :class="maxWidth === 'sm' ? 'max-w-sm' : 'max-w-md'"
        >
          <!-- Colorful Header Strip -->
          <div
            class="flex items-center justify-between gap-3 border-b-2 border-[#18181B] px-4 py-3.5"
            :class="accentBgClass"
          >
            <div class="min-w-0">
              <h2 class="truncate font-display text-base font-extrabold text-[#18181B]">
                {{ title }}
              </h2>
              <p v-if="subtitle" class="truncate text-xs font-medium text-[#18181B]/75">
                {{ subtitle }}
              </p>
            </div>
            <button
              type="button"
              aria-label="Tutup modal"
              :disabled="loading"
              class="nb-icon-btn h-8 w-8 shrink-0 bg-white text-[#18181B]"
              @click="handleClose"
            >
              <X class="h-4 w-4" :stroke-width="2.5" />
            </button>
          </div>

          <!-- Scrollable Body -->
          <div class="flex-1 overflow-y-auto px-4 py-3.5">
            <slot />
          </div>

          <!-- Optional Footer -->
          <div
            v-if="$slots.footer"
            class="border-t-2 border-[#18181B] bg-white px-4 py-3"
          >
            <slot name="footer" />
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>
