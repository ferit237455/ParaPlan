import { useState, type ComponentType } from 'react'
import { Link, NavLink, Outlet, useLocation } from 'react-router'
import {
  Bell,
  Calendar,
  ChevronLeft,
  ChevronRight,
  CreditCard,
  Home,
  MoreHorizontal,
  PiggyBank,
  Settings,
  Users,
  Wallet,
  X,
} from 'lucide-react'
import { Button } from '@/components/ui/button'
import { cn } from '@/lib/utils'

interface NavItem {
  to: string
  label: string
  icon: ComponentType<{ className?: string }>
}

const primaryNavItems: NavItem[] = [
  { to: '/dashboard', label: 'Ana Sayfa', icon: Home },
  { to: '/payments', label: 'Ödemeler', icon: CreditCard },
  { to: '/calendar', label: 'Takvim', icon: Calendar },
  { to: '/household', label: 'Haneler', icon: Users },
]

const secondaryNavItems: NavItem[] = [
  { to: '/savings', label: 'Tasarruf', icon: PiggyBank },
  { to: '/settings', label: 'Ayarlar', icon: Settings },
]

const desktopNavItems: NavItem[] = [...primaryNavItems, ...secondaryNavItems]

export function AppShell() {
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false)
  const [moreOpen, setMoreOpen] = useState(false)
  const location = useLocation()

  const isSecondaryActive = secondaryNavItems.some((item) =>
    location.pathname.startsWith(item.to),
  )

  return (
    <div className="min-h-dvh w-full bg-background text-foreground flex flex-col lg:flex-row">
      {/* Masaüstü & geniş tablet (1024px+): Solda sabit, daraltılabilir sidebar */}
      <aside
        aria-label="Ana menü"
        className={cn(
          'hidden lg:flex lg:flex-col lg:shrink-0 lg:sticky lg:top-0 lg:h-dvh border-r border-border bg-card transition-[width] duration-200',
          sidebarCollapsed ? 'lg:w-18' : 'lg:w-64',
        )}
      >
        <div className="flex h-16 items-center justify-between gap-2 border-b border-border px-3">
          <Link
            to="/dashboard"
            className="flex min-w-0 items-center gap-2.5 font-semibold tracking-tight"
          >
            <span className="flex size-9 shrink-0 items-center justify-center rounded-lg bg-primary text-primary-foreground">
              <Wallet className="size-5" />
            </span>
            {!sidebarCollapsed && (
              <span className="truncate text-base">Cüzdanım</span>
            )}
          </Link>
          <Button
            type="button"
            variant="ghost"
            size="icon"
            onClick={() => setSidebarCollapsed((prev) => !prev)}
            aria-label={
              sidebarCollapsed ? 'Yan menüyü genişlet' : 'Yan menüyü daralt'
            }
            className="shrink-0"
          >
            {sidebarCollapsed ? (
              <ChevronRight className="size-4" />
            ) : (
              <ChevronLeft className="size-4" />
            )}
          </Button>
        </div>

        <nav className="flex-1 space-y-1 overflow-y-auto p-2">
          {desktopNavItems.map((item) => {
            const Icon = item.icon
            return (
              <NavLink
                key={item.to}
                to={item.to}
                title={sidebarCollapsed ? item.label : undefined}
                className={({ isActive }) =>
                  cn(
                    'flex min-h-11 items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium transition-colors',
                    sidebarCollapsed && 'justify-center px-2',
                    isActive
                      ? 'bg-primary text-primary-foreground'
                      : 'text-muted-foreground hover:bg-accent hover:text-accent-foreground',
                  )
                }
              >
                <Icon className="size-5 shrink-0" />
                {!sidebarCollapsed && (
                  <span className="truncate">{item.label}</span>
                )}
              </NavLink>
            )
          })}
        </nav>
      </aside>

      {/* Sağ ana sütun: Üst bar + İçerik */}
      <div className="flex min-w-0 flex-1 flex-col">
        {/* Üst bar: Marka (mobilde) + çalışma alanı yer tutucu + Bildirim zili */}
        <header className="safe-pt sticky top-0 z-30 border-b border-border bg-background/95 backdrop-blur">
          <div className="mx-auto flex h-14 max-w-7xl items-center justify-between gap-3 px-4 sm:px-6 lg:h-16">
            <div className="flex min-w-0 items-center gap-2.5">
              <Link
                to="/dashboard"
                className="flex items-center gap-2 font-semibold lg:hidden"
              >
                <span className="flex size-8 shrink-0 items-center justify-center rounded-lg bg-primary text-primary-foreground">
                  <Wallet className="size-4" />
                </span>
                <span className="truncate text-base">Cüzdanım</span>
              </Link>
              <span className="hidden rounded-full bg-secondary px-3 py-1 text-xs font-medium text-secondary-foreground sm:inline-flex">
                Kişisel Alan
              </span>
            </div>

            <div className="flex shrink-0 items-center gap-2">
              <Link
                to="/notifications"
                aria-label="Bildirimler"
                className={cn(
                  'relative inline-flex size-11 items-center justify-center rounded-lg transition-colors hover:bg-accent hover:text-accent-foreground',
                  location.pathname === '/notifications' &&
                    'bg-accent text-accent-foreground',
                )}
              >
                <Bell className="size-5" />
              </Link>
            </div>
          </div>
        </header>

        {/* Ana içerik: alt navigasyon için mobilde yeterli alt boşluk */}
        <main className="min-w-0 flex-1 pb-24 lg:pb-8">
          <div className="mx-auto w-full max-w-7xl px-4 py-5 sm:px-6 lg:px-8">
            <Outlet />
          </div>
        </main>
      </div>

      {/* Mobil & dar tablet (< 1024px): Altta 5 sekmeli sabit navigasyon */}
      <nav
        aria-label="Alt navigasyon"
        className="safe-pb fixed inset-x-0 bottom-0 z-40 border-t border-border bg-background/95 backdrop-blur lg:hidden"
      >
        <div className="mx-auto grid max-w-2xl grid-cols-5">
          {primaryNavItems.map((item) => {
            const Icon = item.icon
            return (
              <NavLink
                key={item.to}
                to={item.to}
                onClick={() => setMoreOpen(false)}
                className={({ isActive }) =>
                  cn(
                    'flex min-h-14 flex-col items-center justify-center gap-1 px-1 py-2 text-[11px] font-medium transition-colors',
                    isActive
                      ? 'text-primary'
                      : 'text-muted-foreground hover:text-foreground',
                  )
                }
              >
                <Icon className="size-5 shrink-0" />
                <span className="max-w-full truncate">{item.label}</span>
              </NavLink>
            )
          })}

          <button
            type="button"
            onClick={() => setMoreOpen((prev) => !prev)}
            aria-expanded={moreOpen}
            aria-controls="mobile-more-menu"
            className={cn(
              'flex min-h-14 flex-col items-center justify-center gap-1 px-1 py-2 text-[11px] font-medium transition-colors cursor-pointer',
              moreOpen || isSecondaryActive
                ? 'text-primary'
                : 'text-muted-foreground hover:text-foreground',
            )}
          >
            <MoreHorizontal className="size-5 shrink-0" />
            <span className="max-w-full truncate">Daha Fazla</span>
          </button>
        </div>
      </nav>

      {/* Mobil "Daha Fazla" menüsü: Tasarruf ve Ayarlar */}
      {moreOpen && (
        <div
          className="fixed inset-0 z-50 flex items-end bg-black/40 lg:hidden"
          onClick={() => setMoreOpen(false)}
        >
          <div
            id="mobile-more-menu"
            role="dialog"
            aria-modal="true"
            aria-label="Daha Fazla menüsü"
            className="safe-pb w-full rounded-t-2xl border-t border-border bg-background p-4 shadow-lg"
            onClick={(e) => e.stopPropagation()}
          >
            <div className="mb-3 flex items-center justify-between">
              <span className="text-sm font-semibold">Daha Fazla</span>
              <Button
                type="button"
                variant="ghost"
                size="icon"
                aria-label="Menüyü kapat"
                onClick={() => setMoreOpen(false)}
              >
                <X className="size-5" />
              </Button>
            </div>
            <div className="space-y-1">
              {secondaryNavItems.map((item) => {
                const Icon = item.icon
                return (
                  <NavLink
                    key={item.to}
                    to={item.to}
                    onClick={() => setMoreOpen(false)}
                    className={({ isActive }) =>
                      cn(
                        'flex min-h-12 items-center gap-3 rounded-lg px-3 py-2 text-sm font-medium transition-colors',
                        isActive
                          ? 'bg-primary text-primary-foreground'
                          : 'text-foreground hover:bg-accent',
                      )
                    }
                  >
                    <Icon className="size-5 shrink-0" />
                    <span>{item.label}</span>
                  </NavLink>
                )
              })}
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
