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
        enter-active-class="transition duration-100 ease-out"
        enter-from-class="-translate-y-2 opacity-0"
        enter-to-class="translate-y-0 opacity-100"
        leave-active-class="transition duration-100 ease-in"
        leave-from-class="translate-y-0 opacity-100"
        leave-to-class="-translate-y-2 opacity-0"
      >
        <div
          v-for="item in toasts"
          :key="item.id"
          role="status"
          class="pointer-events-auto flex items-center gap-2.5 rounded-xl border-4 border-black px-4 py-3 font-body text-sm font-medium text-black shadow-[4px_4px_0_0_#000]"
          :class="{
            'bg-emerald-300': item.variant === 'success',
            'bg-rose-300': item.variant === 'error',
            'bg-yellow-300': item.variant === 'info',
          }"
        >
          <CheckCircle2
            v-if="item.variant === 'success'"
            class="h-4 w-4 shrink-0 text-black"
            :stroke-width="2.5"
          />
          <AlertCircle
            v-else-if="item.variant === 'error'"
            class="h-4 w-4 shrink-0 text-black"
            :stroke-width="2.5"
          />
          <Info
            v-else
            class="h-4 w-4 shrink-0 text-black"
            :stroke-width="2.5"
          />

          <span class="flex-1 leading-snug">{{ item.message }}</span>

          <button
            type="button"
            aria-label="Tutup notifikasi"
            class="shrink-0 rounded-lg px-1.5 py-0.5 font-semibold text-black hover:bg-black/10"
            @click="dismiss(item.id)"
          >
            <X class="h-4 w-4" :stroke-width="2.5" />
          </button>
        </div>
      </TransitionGroup>
    </div>
  </Teleport>
</template>
