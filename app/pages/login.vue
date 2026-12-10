<script setup lang="ts">
import { AlertCircle, Loader2, Lock, Mail } from 'lucide-vue-next'
import type { Database } from '~/types/database.types'

definePageMeta({
  layout: 'auth',
})

const supabase = useSupabaseClient<Database>()
const user = useSupabaseUser()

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
    const { error } = await supabase.auth.signInWithPassword({
      email: trimmedEmail,
      password: password.value,
    })

    if (error) {
      errorMessage.value =
        error.message === 'Invalid login credentials'
          ? 'Email atau kata sandi salah. Coba cek lagi ya.'
          : 'Gagal masuk. Periksa koneksi internet atau coba lagi sebentar.'
      return
    }

    await navigateTo('/', { replace: true })
  }
  catch {
    errorMessage.value = 'Terjadi kesalahan saat masuk. Coba lagi ya.'
  }
  finally {
    isLoading.value = false
  }
}
</script>

<template>
  <div class="nb-card bg-white p-6 shadow-[4px_4px_0px_#18181B]">
    <div class="mb-6 text-center">
      <div class="mx-auto mb-3 flex h-14 w-14 items-center justify-center rounded-full border-2 border-[#18181B] bg-[#A88BF5] font-display text-xl font-extrabold text-[#18181B] shadow-[2px_2px_0px_#18181B]">
        F
      </div>
      <h1 class="font-display text-2xl font-bold tracking-tight text-[#18181B]">
        Masuk ke Fintracko
      </h1>
      <p class="mt-1 text-sm text-zinc-600">
        Catat uang masuk, keluar, dan tabunganmu dengan rapi.
      </p>
    </div>

    <div
      v-if="errorMessage"
      role="alert"
      class="mb-4 flex items-start gap-2.5 rounded-2xl border-2 border-[#18181B] bg-[#FF7A59] p-3 text-xs font-semibold text-[#18181B]"
    >
      <AlertCircle class="mt-0.5 h-4 w-4 shrink-0" :stroke-width="2.5" />
      <span>{{ errorMessage }}</span>
    </div>

    <form class="space-y-4" @submit.prevent="handleLogin">
      <div>
        <label for="email" class="mb-1.5 block text-xs font-bold uppercase tracking-wide text-[#18181B]">
          Email
        </label>
        <div class="relative">
          <Mail class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-zinc-500" />
          <input
            id="email"
            v-model="email"
            type="email"
            autocomplete="email"
            required
            placeholder="nama@email.com"
            :disabled="isLoading"
            class="nb-input pl-10"
          >
        </div>
      </div>

      <div>
        <label for="password" class="mb-1.5 block text-xs font-bold uppercase tracking-wide text-[#18181B]">
          Kata Sandi
        </label>
        <div class="relative">
          <Lock class="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-zinc-500" />
          <input
            id="password"
            v-model="password"
            type="password"
            autocomplete="current-password"
            required
            placeholder="Masukkan kata sandi"
            :disabled="isLoading"
            class="nb-input pl-10"
          >
        </div>
      </div>

      <button
        type="submit"
        :disabled="isLoading"
        class="nb-btn-primary mt-2 w-full py-3.5 text-sm"
      >
        <Loader2 v-if="isLoading" class="h-4 w-4 animate-spin" />
        <span>{{ isLoading ? 'Sedang masuk...' : 'Masuk' }}</span>
      </button>
    </form>
  </div>
</template>
