export type ThemeMode = 'light' | 'dark'

export const THEME_STORAGE_KEY = 'cuzdanim-theme'

const LIGHT_THEME_COLOR = '#14532d'
const DARK_THEME_COLOR = '#0e1712'

export function getStoredTheme(): ThemeMode {
  try {
    const saved = window.localStorage.getItem(THEME_STORAGE_KEY)
    return saved === 'dark' ? 'dark' : 'light'
  } catch {
    return 'light'
  }
}

export function applyTheme(theme: ThemeMode): void {
  const isDark = theme === 'dark'
  document.documentElement.classList.toggle('dark', isDark)

  const themeColorMeta = document.querySelector('meta[name="theme-color"]')
  if (themeColorMeta) {
    themeColorMeta.setAttribute(
      'content',
      isDark ? DARK_THEME_COLOR : LIGHT_THEME_COLOR,
    )
  }

  try {
    window.localStorage.setItem(THEME_STORAGE_KEY, theme)
  } catch {
    // Kısıtlı tarayıcı ortamlarında sessizce devam et
  }
}
