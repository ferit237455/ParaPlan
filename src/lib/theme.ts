export type ThemeMode = 'light' | 'dark' | 'lilac'

export const THEME_STORAGE_KEY = 'cuzdanim-theme'

const THEME_META_COLORS: Record<ThemeMode, string> = {
  light: '#14532d',
  dark: '#0e1712',
  lilac: '#7653a6',
}

export function getStoredTheme(): ThemeMode {
  try {
    const saved = window.localStorage.getItem(THEME_STORAGE_KEY)
    if (saved === 'dark' || saved === 'lilac') {
      return saved
    }
    return 'light'
  } catch {
    return 'light'
  }
}

export function applyTheme(theme: ThemeMode): void {
  const root = document.documentElement
  root.classList.toggle('dark', theme === 'dark')
  root.classList.toggle('theme-lilac', theme === 'lilac')

  const themeColorMeta = document.querySelector('meta[name="theme-color"]')
  if (themeColorMeta) {
    themeColorMeta.setAttribute('content', THEME_META_COLORS[theme])
  }

  try {
    window.localStorage.setItem(THEME_STORAGE_KEY, theme)
  } catch {
    // Kısıtlı tarayıcı ortamlarında sessizce devam et
  }
}
