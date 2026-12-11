import type { Database } from '~/types/database.types'

function extractDisplayName(meta: unknown): string {
  if (!meta || typeof meta !== 'object') {
    return ''
  }
  const raw = (meta as Record<string, unknown>).display_name
  return typeof raw === 'string' ? raw.trim() : ''
}

export function useProfile() {
  const supabase = useSupabaseClient<Database>()
  const user = useSupabaseUser()

  const cachedDisplayName = useState<string>('fintracko-display-name', () => '')

  const displayName = computed<string>(() => {
    if (cachedDisplayName.value) {
      return cachedDisplayName.value
    }
    return extractDisplayName(user.value?.user_metadata)
  })

  const avatarInitial = computed<string>(() => {
    if (displayName.value.length > 0) {
      return displayName.value.charAt(0).toUpperCase()
    }
    const email = typeof user.value?.email === 'string' ? user.value.email.trim() : ''
    if (email.length > 0) {
      return email.charAt(0).toUpperCase()
    }
    return 'F'
  })

  function syncFromMetadata(meta: unknown) {
    cachedDisplayName.value = extractDisplayName(meta)
  }

  async function refreshProfile() {
    if (!user.value?.sub) {
      cachedDisplayName.value = ''
      return
    }
    try {
      const { data } = await supabase.auth.getUser()
      if (data.user) {
        cachedDisplayName.value = extractDisplayName(data.user.user_metadata)
      }
    }
    catch {
      // Fall back to JWT user_metadata
      cachedDisplayName.value = extractDisplayName(user.value?.user_metadata)
    }
  }

  async function updateDisplayName(name: string): Promise<{ ok: boolean; error?: string }> {
    const trimmed = name.trim()
    if (!trimmed) {
      return { ok: false, error: 'Nama tidak boleh kosong.' }
    }
    if (trimmed.length > 40) {
      return { ok: false, error: 'Nama maksimal 40 karakter.' }
    }

    const { data, error } = await supabase.auth.updateUser({
      data: { display_name: trimmed },
    })

    if (error) {
      return { ok: false, error: 'Gagal menyimpan nama. Coba lagi ya.' }
    }

    cachedDisplayName.value = extractDisplayName(data.user?.user_metadata) || trimmed
    await supabase.auth.refreshSession()
    return { ok: true }
  }

  function clearProfileCache() {
    cachedDisplayName.value = ''
  }

  return {
    displayName,
    avatarInitial,
    syncFromMetadata,
    refreshProfile,
    updateDisplayName,
    clearProfileCache,
  }
}
