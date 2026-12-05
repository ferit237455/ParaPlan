import { Suspense, useMemo, useState, type ComponentType } from 'react'
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router'
import {
  Bell,
  Calendar,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  CreditCard,
  Home,
  LogOut,
  MoreHorizontal,
  Settings,
  Users,
  Wallet,
  X,
} from 'lucide-react'
import { useQueryClient } from '@tanstack/react-query'
import {
  PageLoadingFallback,
  RouteErrorBoundary,
} from '@/components/layout/RouteBoundary'
import { Button } from '@/components/ui/button'
import { useAuth } from '@/features/auth/authContext'
import { useWorkspaceBootstrap } from '@/features/auth/useWorkspaceBootstrap'
import { useNotificationSync } from '@/features/notifications/useNotifications'
import { cn } from '@/lib/utils'
import { useWorkspaceStore } from '@/stores/workspaceStore'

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
  { to: '/settings', label: 'Ayarlar', icon: Settings },
]

const desktopNavItems: NavItem[] = [...primaryNavItems, ...secondaryNavItems]

export function AppShell() {
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false)
  const [moreOpen, setMoreOpen] = useState(false)
  const [signingOut, setSigningOut] = useState(false)
  const location = useLocation()
  const navigate = useNavigate()
  const queryClient = useQueryClient()
  const { user, signOut } = useAuth()
  const { workspaces, activeWorkspace } = useWorkspaceBootstrap()
  const setActiveWorkspace = useWorkspaceStore((s) => s.setActiveWorkspace)
  const { data: unreadCount = 0 } = useNotificationSync(Boolean(user))

  const personalWorkspace = useMemo(
    () => workspaces.find((w) => w.type === 'personal') ?? null,
    [workspaces],
  )
  const householdWorkspaces = useMemo(
    () => workspaces.filter((w) => w.type === 'household'),
    [workspaces],
  )

  const isSecondaryActive = secondaryNavItems.some((item) =>
    location.pathname.startsWith(item.to),
  )

  const handleSignOut = async () => {
    setSigningOut(true)
    setMoreOpen(false)
    setActiveWorkspace(null)
    queryClient.clear()
    await signOut()
    navigate('/auth/login', { replace: true })
  }

  return (
    <div className="flex min-h-dvh w-full flex-col bg-background text-foreground lg:flex-row">
      {/* Masaüstü & geniş tablet (1024px+): Solda sabit, daraltılabilir sidebar */}
      <aside
        aria-label="Ana menü"
        className={cn(
          'hidden lg:sticky lg:top-0 lg:flex lg:h-dvh lg:shrink-0 lg:flex-col border-r border-border bg-card transition-[width] duration-200',
          sidebarCollapsed ? 'lg:w-18' : 'lg:w-64',
        )}
      >
        <div className="flex h-16 items-center justify-between gap-2 border-b border-border px-3">
          <Link
            to="/dashboard"
            className="flex min-w-0 items-center gap-2.5 font-semibold tracking-tight"
          >
            <span className="flex size-9 shrink-0 items-center justify-center rounded-xl bg-primary text-primary-foreground">
              <Wallet className="size-5" />
            </span>
            {!sidebarCollapsed && (
              <span className="truncate text-base">ParaPlan</span>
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

        <nav className="flex-1 space-y-1 overflow-y-auto p-2.5">
          {desktopNavItems.map((item) => {
            const Icon = item.icon
            return (
              <NavLink
                key={item.to}
                to={item.to}
                title={sidebarCollapsed ? item.label : undefined}
                className={({ isActive }) =>
                  cn(
                    'flex min-h-11 items-center gap-3 rounded-xl px-3 py-2 text-sm font-medium transition-colors',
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

        <div className="border-t border-border p-2.5">
          <button
            type="button"
            disabled={signingOut}
            onClick={handleSignOut}
            title={sidebarCollapsed ? 'Çıkış Yap' : undefined}
            className={cn(
              'flex min-h-11 w-full items-center gap-3 rounded-xl px-3 py-2 text-sm font-medium text-muted-foreground transition-colors hover:bg-secondary hover:text-foreground disabled:opacity-50 cursor-pointer',
              sidebarCollapsed && 'justify-center px-2',
            )}
          >
            <LogOut className="size-5 shrink-0" />
            {!sidebarCollapsed && (
              <span className="truncate">
                {signingOut ? 'Çıkış yapılıyor…' : 'Çıkış Yap'}
              </span>
            )}
          </button>
        </div>
      </aside>

      {/* Sağ ana sütun: Üst bar + İçerik */}
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="safe-pt sticky top-0 z-30 border-b border-border bg-background/95 backdrop-blur">
          <div className="mx-auto flex h-14 max-w-6xl items-center justify-between gap-3 px-4 sm:px-6 lg:h-16">
            <div className="flex min-w-0 items-center gap-2.5">
              <Link
                to="/dashboard"
                className="flex shrink-0 items-center gap-2 font-semibold lg:hidden"
              >
                <span className="flex size-8 items-center justify-center rounded-xl bg-primary text-primary-foreground">
                  <Wallet className="size-4" />
                </span>
                <span className="text-base">ParaPlan</span>
              </Link>
              {workspaces.length > 1 && activeWorkspace ? (
                <div className="relative flex min-w-0 items-center">
                  <select
                    aria-label="Aktif çalışma alanı"
                    data-testid="workspace-switcher"
                    value={activeWorkspace.id}
                    onChange={(e) => setActiveWorkspace(e.target.value)}
                    className="h-9 max-w-[175px] appearance-none truncate rounded-full border border-border bg-secondary pl-3 pr-7 text-xs font-medium text-secondary-foreground transition-colors hover:border-primary/40 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring/40 cursor-pointer sm:max-w-[260px]"
                  >
                    {personalWorkspace && (
                      <option value={personalWorkspace.id}>
                        Kişisel Alan
                      </option>
                    )}
                    {householdWorkspaces.length > 0 && (
                      <optgroup label="Hanelerim">
                        {householdWorkspaces.map((ws) => (
                          <option key={ws.id} value={ws.id}>
                            Hane: {ws.name}
                          </option>
                        ))}
                      </optgroup>
                    )}
                  </select>
                  <ChevronDown
                    aria-hidden="true"
                    className="pointer-events-none absolute right-2.5 size-3.5 text-muted-foreground"
                  />
                </div>
              ) : (
                <span className="truncate rounded-full border border-border bg-secondary px-3 py-1 text-xs font-medium text-secondary-foreground">
                  {activeWorkspace?.type === 'personal'
                    ? 'Kişisel Alan'
                    : (activeWorkspace?.name ?? 'Kişisel Alan')}
                </span>
              )}
            </div>

            <div className="flex shrink-0 items-center gap-1.5">
              <Link
                to="/notifications"
                aria-label={
                  unreadCount > 0
                    ? `Bildirimler (${unreadCount} okunmamış)`
                    : 'Bildirimler'
                }
                className={cn(
                  'relative inline-flex size-11 items-center justify-center rounded-xl transition-colors hover:bg-accent hover:text-accent-foreground',
                  location.pathname === '/notifications' &&
                    'bg-accent text-accent-foreground',
                )}
              >
                <Bell className="size-5" />
                {unreadCount > 0 && (
                  <span className="absolute right-1.5 top-1.5 flex h-5 min-w-5 items-center justify-center rounded-full bg-primary px-1 text-[10px] font-semibold leading-none text-primary-foreground">
                    {unreadCount > 99 ? '99+' : unreadCount}
                  </span>
                )}
              </Link>
            </div>
          </div>
        </header>

        <main className="min-w-0 flex-1 pb-24 lg:pb-10">
          <div className="mx-auto w-full max-w-6xl px-4 py-6 sm:px-6 lg:px-8">
            <RouteErrorBoundary resetKey={location.pathname}>
              <Suspense fallback={<PageLoadingFallback />}>
                <Outlet />
              </Suspense>
            </RouteErrorBoundary>
          </div>
        </main>
      </div>

      {/* Mobil & dar tablet (< 1024px): Altta 5 sekmeli sabit navigasyon */}
      <nav
        aria-label="Alt navigasyon"
        className="safe-pb fixed inset-x-0 bottom-0 z-40 border-t border-border bg-card/95 backdrop-blur lg:hidden"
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

      {/* Mobil "Daha Fazla" menüsü: Ayarlar ve Çıkış Yap */}
      {moreOpen && (
        <div
          className="fixed inset-0 z-50 flex items-end bg-black/35 dark:bg-black/60 lg:hidden"
          onClick={() => setMoreOpen(false)}
        >
          <div
            id="mobile-more-menu"
            role="dialog"
            aria-modal="true"
            aria-label="Daha Fazla menüsü"
            className="safe-pb w-full rounded-t-2xl border-t border-border bg-card p-4 shadow-lg"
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
                        'flex min-h-12 items-center gap-3 rounded-xl px-3 py-2 text-sm font-medium transition-colors',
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

              <div className="my-2 border-t border-border" />

              <button
                type="button"
                disabled={signingOut}
                onClick={handleSignOut}
                className="flex min-h-12 w-full items-center gap-3 rounded-xl px-3 py-2 text-sm font-medium text-destructive transition-colors hover:bg-destructive/8 disabled:opacity-50 cursor-pointer"
              >
                <LogOut className="size-5 shrink-0" />
                <span>{signingOut ? 'Çıkış yapılıyor…' : 'Çıkış Yap'}</span>
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  )
}
