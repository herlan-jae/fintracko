<script setup lang="ts">
import { AlertCircle, CheckCircle2, Info, X } from 'lucide-vue-next'

const { toasts, dismiss } = useToast()
</script>

<template>
  <Teleport to="body">
    <div
      aria-live="polite"
      class="pointer-events-none fixed inset-x-0 top-4 z-50 mx-auto flex w-full max-w-md flex-col gap-2 px-4"
    >
      <TransitionGroup
        enter-active-class="transition duration-200 ease-out"
        enter-from-class="-translate-y-2 opacity-0 scale-95"
        enter-to-class="translate-y-0 opacity-100 scale-100"
        leave-active-class="transition duration-150 ease-in"
        leave-from-class="translate-y-0 opacity-100 scale-100"
        leave-to-class="-translate-y-2 opacity-0 scale-95"
      >
        <div
          v-for="item in toasts"
          :key="item.id"
          role="status"
          class="pointer-events-auto flex items-start gap-2.5 rounded-3xl border-2 border-[#18181B] px-4 py-3 text-sm font-semibold text-[#18181B] shadow-[3px_3px_0px_#18181B]"
          :class="{
            'bg-[#A6F48C]': item.variant === 'success',
            'bg-[#FF7A59]': item.variant === 'error',
            'bg-[#FFCB77]': item.variant === 'info',
          }"
        >
          <CheckCircle2
            v-if="item.variant === 'success'"
            class="mt-0.5 h-4 w-4 shrink-0 text-[#18181B]"
            :stroke-width="2.5"
          />
          <AlertCircle
            v-else-if="item.variant === 'error'"
            class="mt-0.5 h-4 w-4 shrink-0 text-[#18181B]"
            :stroke-width="2.5"
          />
          <Info
            v-else
            class="mt-0.5 h-4 w-4 shrink-0 text-[#18181B]"
            :stroke-width="2.5"
          />

          <span class="flex-1 leading-snug">{{ item.message }}</span>

          <button
            type="button"
            aria-label="Tutup notifikasi"
            class="shrink-0 rounded-full p-0.5 text-[#18181B]/75 transition hover:bg-black/10 hover:text-[#18181B]"
            @click="dismiss(item.id)"
          >
            <X class="h-4 w-4" :stroke-width="2.5" />
          </button>
        </div>
      </TransitionGroup>
    </div>
  </Teleport>
</template>
