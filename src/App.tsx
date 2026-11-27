import { lazy, Suspense } from 'react'
import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { BrowserRouter, Navigate, Route, Routes, useLocation } from 'react-router'
import { AppShell } from '@/components/layout/AppShell'
import {
  FullScreenLoadingFallback,
  RouteErrorBoundary,
} from '@/components/layout/RouteBoundary'
import { AuthProvider } from '@/features/auth/AuthProvider'
import { ProtectedRoute, PublicOnlyRoute } from '@/features/auth/RouteGuards'

const LoginPage = lazy(() =>
  import('@/features/auth/LoginPage').then((m) => ({ default: m.LoginPage })),
)
const RegisterPage = lazy(() =>
  import('@/features/auth/RegisterPage').then((m) => ({
    default: m.RegisterPage,
  })),
)
const DashboardPage = lazy(() =>
  import('@/features/dashboard/DashboardPage').then((m) => ({
    default: m.DashboardPage,
  })),
)
const PaymentsPage = lazy(() =>
  import('@/features/payments/PaymentsPage').then((m) => ({
    default: m.PaymentsPage,
  })),
)
const NewPaymentPage = lazy(() =>
  import('@/features/payments/NewPaymentPage').then((m) => ({
    default: m.NewPaymentPage,
  })),
)
const EditPaymentPage = lazy(() =>
  import('@/features/payments/EditPaymentPage').then((m) => ({
    default: m.EditPaymentPage,
  })),
)
const CalendarPage = lazy(() =>
  import('@/features/calendar/CalendarPage').then((m) => ({
    default: m.CalendarPage,
  })),
)
const HouseholdsPage = lazy(() =>
  import('@/features/household/HouseholdsPage').then((m) => ({
    default: m.HouseholdsPage,
  })),
)
const HouseholdDetailPage = lazy(() =>
  import('@/features/household/HouseholdDetailPage').then((m) => ({
    default: m.HouseholdDetailPage,
  })),
)
const NotificationsPage = lazy(() =>
  import('@/features/notifications/NotificationsPage').then((m) => ({
    default: m.NotificationsPage,
  })),
)
const SettingsPage = lazy(() =>
  import('@/features/settings/SettingsPage').then((m) => ({
    default: m.SettingsPage,
  })),
)

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 60_000,
      refetchOnWindowFocus: true,
    },
  },
})

function AppRoutes() {
  const location = useLocation()

  return (
    <RouteErrorBoundary resetKey={location.pathname} fullScreen>
      <Suspense fallback={<FullScreenLoadingFallback />}>
        <Routes>
          <Route element={<PublicOnlyRoute />}>
            <Route path="/auth/login" element={<LoginPage />} />
            <Route path="/auth/register" element={<RegisterPage />} />
          </Route>

          <Route element={<ProtectedRoute />}>
            <Route element={<AppShell />}>
              <Route index element={<Navigate to="/dashboard" replace />} />
              <Route path="/dashboard" element={<DashboardPage />} />
              <Route path="/payments" element={<PaymentsPage />} />
              <Route path="/payments/new" element={<NewPaymentPage />} />
              <Route path="/payments/:id/edit" element={<EditPaymentPage />} />
              <Route path="/calendar" element={<CalendarPage />} />
              <Route path="/household" element={<HouseholdsPage />} />
              <Route path="/household/:id" element={<HouseholdDetailPage />} />
              <Route path="/notifications" element={<NotificationsPage />} />
              <Route path="/settings" element={<SettingsPage />} />
            </Route>
          </Route>

          <Route path="*" element={<Navigate to="/dashboard" replace />} />
        </Routes>
      </Suspense>
    </RouteErrorBoundary>
  )
}

export default function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <BrowserRouter>
          <AppRoutes />
        </BrowserRouter>
      </AuthProvider>
    </QueryClientProvider>
  )
}
