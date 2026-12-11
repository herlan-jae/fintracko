export function useTheme() {
  const isDark = useState<boolean>('fintracko-dark-mode', () => false)

  function applyTheme(dark: boolean) {
    isDark.value = dark
    if (!import.meta.client) {
      return
    }
    document.documentElement.classList.toggle('dark', dark)
    localStorage.setItem('theme', dark ? 'dark' : 'light')
  }

  function initTheme() {
    if (!import.meta.client) {
      return
    }
    const saved = localStorage.getItem('theme')
    if (saved === 'dark') {
      applyTheme(true)
    }
    else if (saved === 'light') {
      applyTheme(false)
    }
    else {
      const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches
      applyTheme(prefersDark)
    }
  }

  function toggleTheme() {
    applyTheme(!isDark.value)
  }

  return {
    isDark,
    initTheme,
    toggleTheme,
    applyTheme,
  }
}
