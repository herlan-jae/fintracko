<script setup lang="ts">
import { AlertCircle, Loader2, Lock, Mail } from 'lucide-vue-next'
import type { Database } from '~/types/database.types'

definePageMeta({
  layout: 'auth',
})

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()
const toast = useToast()
const { getFriendlyErrorMessage } = useFormatters()
const { syncFromMetadata } = useProfile()

const email = ref('')
const password = ref('')
const isLoading = ref(false)
const errorMessage = ref<string | null>(null)

watchEffect(() => {
  if (user.value) {
    navigateTo('/', { replace: true })
  }
})

async function handleLogin() {
  errorMessage.value = null

  const trimmedEmail = email.value.trim()
  if (!trimmedEmail || !password.value) {
    errorMessage.value = 'Email dan kata sandi wajib diisi.'
    return
  }

  isLoading.value = true
  try {
    const { data, error } = await supabase.auth.signInWithPassword({
      email: trimmedEmail,
      password: password.value,
    })

    if (error) {
      errorMessage.value = getFriendlyErrorMessage(error, 'Gagal masuk. Silakan coba lagi sebentar.')
      return
    }

    syncFromMetadata(data.user?.user_metadata)
    const metaName = typeof data.user?.user_metadata?.display_name === 'string'
      ? data.user.user_metadata.display_name.trim()
      : ''

    await navigateTo('/', { replace: true })
    toast.success(
      metaName
        ? `Selamat datang kembali, ${metaName}!`
        : 'Selamat datang kembali!',
    )
  }
  catch (err) {
    errorMessage.value = getFriendlyErrorMessage(err, 'Terjadi kesalahan saat masuk. Silakan coba lagi.')
  }
  finally {
    isLoading.value = false
  }
}
</script>

<template>
  <div class="rounded-2xl border-4 border-black dark:border-white bg-white dark:bg-gray-800 p-6 font-body shadow-[8px_8px_0_0_#000] dark:shadow-[8px_8px_0_0_#fff]">
    <div class="mb-6 text-center">
      <div class="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-2xl border-4 border-black bg-orange-300 font-heading font-black text-2xl text-black shadow-[4px_4px_0_0_#000]">
        F
      </div>
      <h1 class="font-heading text-2xl font-black uppercase tracking-tighter text-black dark:text-white">
        FINTRACKO
      </h1>
      <p class="mt-1 font-body text-sm font-normal text-gray-600 dark:text-gray-400">
        Catat uang masuk, keluar, dan tabunganmu dengan rapi.
      </p>
    </div>

    <div
      v-if="errorMessage"
      role="alert"
      class="mb-4 flex items-start gap-2.5 rounded-xl border-3 border-black bg-rose-300 p-3 font-body text-xs font-medium text-black shadow-[3px_3px_0_0_#000]"
    >
      <AlertCircle class="mt-0.5 h-4 w-4 shrink-0" :stroke-width="2.5" />
      <span>{{ errorMessage }}</span>
    </div>

    <form class="space-y-4" @submit.prevent="handleLogin">
      <div>
        <label for="email" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
          Email
        </label>
        <div class="relative">
          <Mail class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-gray-500" />
          <input
            id="email"
            v-model="email"
            type="email"
            autocomplete="email"
            required
            placeholder="nama@email.com"
            :disabled="isLoading"
            class="input-brutal-leading"
          >
        </div>
      </div>

      <div>
        <label for="password" class="mb-1 block font-body text-xs font-normal text-black dark:text-white">
          Kata Sandi
        </label>
        <div class="relative">
          <Lock class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-gray-500" />
          <input
            id="password"
            v-model="password"
            type="password"
            autocomplete="current-password"
            required
            placeholder="Masukkan kata sandi"
            :disabled="isLoading"
            class="input-brutal-leading"
          >
        </div>
      </div>

      <button
        type="submit"
        :disabled="isLoading"
        class="btn-brutal mt-2 w-full border-black bg-emerald-400 hover:bg-emerald-500 py-3 text-black"
      >
        <Loader2 v-if="isLoading" class="h-4 w-4 animate-spin" />
        <span>{{ isLoading ? 'Sedang masuk...' : 'Masuk' }}</span>
      </button>
    </form>
  </div>
</template>
