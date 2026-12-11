<script setup lang="ts">
import { Moon, Sun } from 'lucide-vue-next'

const { isDark, initTheme, toggleTheme } = useTheme()

onMounted(() => {
  initTheme()
})
</script>

<template>
  <div class="min-h-dvh bg-[#FDFBF7] dark:bg-gray-950 text-black dark:text-white font-body flex flex-col items-center justify-center px-4 py-8 transition-colors duration-100">
    <button
      type="button"
      :aria-label="isDark ? 'Ganti ke mode terang' : 'Ganti ke mode gelap'"
      class="fixed right-4 top-4 btn-brutal-icon bg-yellow-300 text-black"
      @click="toggleTheme"
    >
      <Sun v-if="isDark" class="h-4 w-4" :stroke-width="2.5" />
      <Moon v-else class="h-4 w-4" :stroke-width="2.5" />
    </button>

    <div class="w-full max-w-sm">
      <slot />
    </div>
  </div>
</template>
