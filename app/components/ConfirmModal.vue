<script setup lang="ts">
import { AlertTriangle, Loader2 } from 'lucide-vue-next'

const props = withDefaults(
  defineProps<{
    open: boolean
    title: string
    description: string
    confirmText?: string
    cancelText?: string
    variant?: 'danger' | 'warning'
    loading?: boolean
  }>(),
  {
    confirmText: 'Ya, Lanjutkan',
    cancelText: 'Batal',
    variant: 'danger',
    loading: false,
  },
)

const emit = defineEmits<{
  confirm: []
  cancel: []
}>()

function onKeydown(event: KeyboardEvent) {
  if (event.key === 'Escape' && props.open && !props.loading) {
    emit('cancel')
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
        class="fixed inset-0 z-50 flex items-center justify-center bg-[#18181B]/60 p-4 backdrop-blur-[2px]"
        role="dialog"
        aria-modal="true"
        @click.self="!loading && emit('cancel')"
      >
        <div class="w-full max-w-sm rounded-3xl border-2 border-[#18181B] bg-white p-5 shadow-[4px_4px_0px_#18181B]">
          <div class="flex items-start gap-3">
            <div
              class="flex h-11 w-11 shrink-0 items-center justify-center rounded-full border-2 border-[#18181B]"
              :class="variant === 'danger' ? 'bg-[#FF7A59] text-[#18181B]' : 'bg-[#FFCB77] text-[#18181B]'"
            >
              <AlertTriangle class="h-5 w-5" :stroke-width="2.25" />
            </div>
            <div class="min-w-0 flex-1">
              <h2 class="font-display text-base font-bold text-[#18181B]">
                {{ title }}
              </h2>
              <p class="mt-1 text-sm leading-relaxed text-zinc-600">
                {{ description }}
              </p>
            </div>
          </div>

          <div class="mt-5 flex items-center justify-end gap-2.5">
            <button
              type="button"
              :disabled="loading"
              class="nb-btn bg-white px-4 py-2 text-xs text-[#18181B] hover:bg-zinc-50"
              @click="emit('cancel')"
            >
              {{ cancelText }}
            </button>
            <button
              type="button"
              :disabled="loading"
              class="nb-btn px-4 py-2 text-xs text-[#18181B]"
              :class="variant === 'danger' ? 'bg-[#FF7A59]' : 'bg-[#FFCB77]'"
              @click="emit('confirm')"
            >
              <Loader2 v-if="loading" class="h-4 w-4 animate-spin" />
              <span>{{ confirmText }}</span>
            </button>
          </div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>
