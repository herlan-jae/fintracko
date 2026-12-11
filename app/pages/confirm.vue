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
  <div class="card-brutal p-6 text-center">
    <Loader2 class="mx-auto h-7 w-7 animate-spin text-black dark:text-white" />
    <p class="mt-3 font-body text-sm font-medium text-black dark:text-white">
      Menyiapkan sesi kamu...
    </p>
  </div>
</template>
