import type { Database } from '~/types/database.types'

export type PinTimeout = 'immediate' | '5m' | '15m'

const TIMEOUT_MS: Record<PinTimeout, number> = {
  immediate: 0,
  '5m': 5 * 60 * 1000,
  '15m': 15 * 60 * 1000,
}

function getHashKey(userId: string): string {
  return `fintracko_pin_hash_${userId}`
}

function getTimeoutKey(userId: string): string {
  return `fintracko_pin_timeout_${userId}`
}

function getLastActiveKey(userId: string): string {
  return `fintracko_pin_last_active_${userId}`
}

function getBannerDismissedKey(userId: string): string {
  return `fintracko_pin_banner_dismissed_${userId}`
}

async function hashPin(pin: string, userId: string): Promise<string> {
  const data = new TextEncoder().encode(`${userId}:${pin}`)
  const hashBuffer = await crypto.subtle.digest('SHA-256', data)
  const hashArray = Array.from(new Uint8Array(hashBuffer))
  return hashArray.map(b => b.toString(16).padStart(2, '0')).join('')
}

export function usePinLock() {
  const supabase = useSupabaseClient<Database>()
  const user = useSupabaseUser()

  const pinHash = useState<string | null>('fintracko-pin-hash', () => null)
  const isUnlocked = useState<boolean>('fintracko-pin-unlocked', () => false)
  const autoLockTimeout = useState<PinTimeout>('fintracko-pin-timeout', () => 'immediate')
  const isInitialized = useState<boolean>('fintracko-pin-initialized', () => false)
  const pinBannerDismissed = useState<boolean>('fintracko-pin-banner-dismissed', () => false)

  const currentUserId = computed(() => user.value?.sub ?? null)
  const isPinEnabled = computed(() => Boolean(pinHash.value))
  const isLocked = computed(() => Boolean(currentUserId.value && pinHash.value && !isUnlocked.value))

  function shouldLockFromLastActive(userId: string, timeout: PinTimeout): boolean {
    if (timeout === 'immediate') {
      return true
    }
    const raw = localStorage.getItem(getLastActiveKey(userId))
    if (!raw) {
      return true
    }
    const elapsed = Date.now() - Number(raw)
    return Number.isNaN(elapsed) || elapsed >= TIMEOUT_MS[timeout]
  }

  function recordActivity() {
    const uid = currentUserId.value
    if (!uid || !import.meta.client) {
      return
    }
    localStorage.setItem(getLastActiveKey(uid), String(Date.now()))
  }

  function loadFromLocalCache(uid: string) {
    if (!import.meta.client) {
      return
    }
    const cachedHash = localStorage.getItem(getHashKey(uid))
    const cachedTimeout = localStorage.getItem(getTimeoutKey(uid)) as PinTimeout | null
    const dismissed = localStorage.getItem(getBannerDismissedKey(uid)) === '1'

    pinBannerDismissed.value = dismissed
    if (cachedTimeout === 'immediate' || cachedTimeout === '5m' || cachedTimeout === '15m') {
      autoLockTimeout.value = cachedTimeout
    }
    else {
      autoLockTimeout.value = 'immediate'
    }

    if (cachedHash) {
      pinHash.value = cachedHash
      if (!isUnlocked.value) {
        isUnlocked.value = !shouldLockFromLastActive(uid, autoLockTimeout.value)
      }
    }
    else {
      pinHash.value = null
      isUnlocked.value = true
    }
  }

  async function syncFromSupabase(uid: string) {
    try {
      const { data } = await supabase.auth.getUser()
      const meta = data.user?.user_metadata as Record<string, unknown> | undefined
      const remoteHash = typeof meta?.pin_hash === 'string' && meta.pin_hash.length > 0
        ? meta.pin_hash
        : null
      const remoteTimeout = meta?.pin_timeout
      if (remoteTimeout === 'immediate' || remoteTimeout === '5m' || remoteTimeout === '15m') {
        autoLockTimeout.value = remoteTimeout
        if (import.meta.client) {
          localStorage.setItem(getTimeoutKey(uid), remoteTimeout)
        }
      }

      if (remoteHash) {
        const hadLocal = Boolean(pinHash.value)
        pinHash.value = remoteHash
        if (import.meta.client) {
          localStorage.setItem(getHashKey(uid), remoteHash)
        }
        if (!hadLocal) {
          isUnlocked.value = !shouldLockFromLastActive(uid, autoLockTimeout.value)
        }
      }
      else {
        pinHash.value = null
        isUnlocked.value = true
        if (import.meta.client) {
          localStorage.removeItem(getHashKey(uid))
        }
      }
    }
    catch {
      // Keep local cache state if offline
    }
  }

  function initPinState() {
    const uid = currentUserId.value
    if (!uid) {
      pinHash.value = null
      isUnlocked.value = false
      isInitialized.value = false
      return
    }
    loadFromLocalCache(uid)
    isInitialized.value = true
    void syncFromSupabase(uid)
  }

  function checkAutoLockOnResume() {
    const uid = currentUserId.value
    if (!uid || !pinHash.value || !import.meta.client) {
      return
    }
    if (shouldLockFromLastActive(uid, autoLockTimeout.value)) {
      isUnlocked.value = false
    }
  }

  async function verifyPin(pin: string): Promise<boolean> {
    const uid = currentUserId.value
    if (!uid || !pinHash.value || !/^\d{6}$/.test(pin)) {
      return false
    }
    const candidate = await hashPin(pin, uid)
    if (candidate === pinHash.value) {
      isUnlocked.value = true
      recordActivity()
      return true
    }
    return false
  }

  async function setupPin(pin: string): Promise<{ ok: boolean; error?: string }> {
    const uid = currentUserId.value
    if (!uid) {
      return { ok: false, error: 'Sesi tidak ditemukan.' }
    }
    if (!/^\d{6}$/.test(pin)) {
      return { ok: false, error: 'PIN harus terdiri dari 6 angka.' }
    }

    const hashed = await hashPin(pin, uid)
    const { error } = await supabase.auth.updateUser({
      data: {
        pin_hash: hashed,
        pin_timeout: autoLockTimeout.value,
      },
    })

    if (error) {
      return { ok: false, error: 'Gagal menyimpan PIN. Coba lagi ya.' }
    }

    pinHash.value = hashed
    isUnlocked.value = true
    if (import.meta.client) {
      localStorage.setItem(getHashKey(uid), hashed)
      localStorage.setItem(getTimeoutKey(uid), autoLockTimeout.value)
      recordActivity()
    }
    return { ok: true }
  }

  async function changePin(oldPin: string, newPin: string): Promise<{ ok: boolean; error?: string }> {
    const uid = currentUserId.value
    if (!uid || !pinHash.value) {
      return { ok: false, error: 'PIN belum aktif.' }
    }
    const oldHashed = await hashPin(oldPin, uid)
    if (oldHashed !== pinHash.value) {
      return { ok: false, error: 'PIN lama salah. Coba lagi ya.' }
    }
    return setupPin(newPin)
  }

  async function disablePin(currentPin: string): Promise<{ ok: boolean; error?: string }> {
    const uid = currentUserId.value
    if (!uid || !pinHash.value) {
      return { ok: false, error: 'PIN belum aktif.' }
    }
    const hashed = await hashPin(currentPin, uid)
    if (hashed !== pinHash.value) {
      return { ok: false, error: 'PIN saat ini salah. Coba lagi ya.' }
    }

    const { error } = await supabase.auth.updateUser({
      data: {
        pin_hash: null,
      },
    })

    if (error) {
      return { ok: false, error: 'Gagal mematikan PIN. Coba lagi ya.' }
    }

    pinHash.value = null
    isUnlocked.value = true
    if (import.meta.client) {
      localStorage.removeItem(getHashKey(uid))
      localStorage.removeItem(getLastActiveKey(uid))
    }
    return { ok: true }
  }

  async function setAutoLockTimeout(timeout: PinTimeout) {
    const uid = currentUserId.value
    autoLockTimeout.value = timeout
    if (!uid) {
      return
    }
    if (import.meta.client) {
      localStorage.setItem(getTimeoutKey(uid), timeout)
      recordActivity()
    }
    await supabase.auth.updateUser({
      data: { pin_timeout: timeout },
    })
  }

  function lockNow() {
    if (pinHash.value) {
      isUnlocked.value = false
    }
  }

  function clearLocalPinCache() {
    const uid = currentUserId.value
    if (uid && import.meta.client) {
      localStorage.removeItem(getHashKey(uid))
      localStorage.removeItem(getLastActiveKey(uid))
    }
    pinHash.value = null
    isUnlocked.value = false
    isInitialized.value = false
  }

  function dismissPinBanner() {
    const uid = currentUserId.value
    pinBannerDismissed.value = true
    if (uid && import.meta.client) {
      localStorage.setItem(getBannerDismissedKey(uid), '1')
    }
  }

  return {
    isPinEnabled,
    isLocked,
    isInitialized,
    autoLockTimeout,
    pinBannerDismissed,
    initPinState,
    checkAutoLockOnResume,
    recordActivity,
    verifyPin,
    setupPin,
    changePin,
    disablePin,
    setAutoLockTimeout,
    lockNow,
    clearLocalPinCache,
    dismissPinBanner,
  }
}
