<script setup lang="ts">
import { Loader2 } from 'lucide-vue-next'

definePageMeta({
  layout: 'auth',
})

const user = useSupabaseUser()

watch(
  user,
  (currentUser) => {
    if (currentUser) {
      navigateTo('/', { replace: true })
    }
  },
  { immediate: true },
)
</script>

<template>
  <div class="nb-card bg-white p-6 text-center shadow-[4px_4px_0px_#18181B]">
    <Loader2 class="mx-auto h-7 w-7 animate-spin text-[#18181B]" />
    <p class="mt-3 text-sm font-semibold text-[#18181B]">
      Menyiapkan sesi kamu...
    </p>
  </div>
</template>
