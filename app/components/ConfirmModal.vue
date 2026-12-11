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
      enter-active-class="transition duration-100 ease-out"
      enter-from-class="opacity-0"
      enter-to-class="opacity-100"
      leave-active-class="transition duration-100 ease-in"
      leave-from-class="opacity-100"
      leave-to-class="opacity-0"
    >
      <div
        v-if="open"
        class="fixed inset-0 z-50 flex items-center justify-center bg-black/70 p-4"
        role="dialog"
        aria-modal="true"
        @click.self="!loading && emit('cancel')"
      >
        <div class="w-full max-w-sm rounded-2xl border-4 border-black dark:border-white bg-[#FFFBEB] dark:bg-gray-900 p-5 font-body shadow-[10px_10px_0_0_#000] dark:shadow-[10px_10px_0_0_#fff]">
          <div class="flex items-start gap-3">
            <div
              class="flex h-11 w-11 shrink-0 items-center justify-center rounded-xl border-3 border-black text-black shadow-[3px_3px_0_0_#000]"
              :class="variant === 'danger' ? 'bg-rose-300' : 'bg-yellow-300'"
            >
              <AlertTriangle class="h-5 w-5" :stroke-width="2.25" />
            </div>
            <div class="min-w-0 flex-1">
              <h2 class="font-body text-base font-semibold tracking-tight text-black dark:text-white">
                {{ title }}
              </h2>
              <p class="mt-1 font-body text-sm font-normal leading-relaxed text-gray-600 dark:text-gray-400">
                {{ description }}
              </p>
            </div>
          </div>

          <div class="mt-5 flex items-center justify-end gap-2.5">
            <button
              type="button"
              :disabled="loading"
              class="btn-brutal-sm bg-white dark:bg-gray-700 px-4 py-2.5 text-black dark:text-white"
              @click="emit('cancel')"
            >
              {{ cancelText }}
            </button>
            <button
              type="button"
              :disabled="loading"
              class="btn-brutal-sm border-black px-4 py-2.5 text-black"
              :class="
                variant === 'danger'
                  ? 'bg-rose-400 hover:bg-rose-500'
                  : 'bg-amber-400 hover:bg-amber-500'
              "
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
