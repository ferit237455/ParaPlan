import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { BrowserRouter, Navigate, Route, Routes } from 'react-router'
import { AppShell } from '@/components/layout/AppShell'
import { AuthProvider } from '@/features/auth/AuthProvider'
import { LoginPage } from '@/features/auth/LoginPage'
import { RegisterPage } from '@/features/auth/RegisterPage'
import { ProtectedRoute, PublicOnlyRoute } from '@/features/auth/RouteGuards'
import { DashboardPage } from '@/features/dashboard/DashboardPage'
import { NotificationsPage } from '@/features/notifications/NotificationsPage'
import { EditPaymentPage } from '@/features/payments/EditPaymentPage'
import { NewPaymentPage } from '@/features/payments/NewPaymentPage'
import { PaymentsPage } from '@/features/payments/PaymentsPage'
import { PlaceholderPage } from '@/pages/PlaceholderPage'

const queryClient = new QueryClient({
  defaultOptions: {
    queries: {
      staleTime: 60_000,
      refetchOnWindowFocus: true,
    },
  },
})

export default function App() {
  return (
    <QueryClientProvider client={queryClient}>
      <AuthProvider>
        <BrowserRouter>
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
                <Route
                  path="/calendar"
                  element={
                    <PlaceholderPage
                      title="Takvim"
                      description="Yaklaşan ödeme tarihlerinin takvim görünümü."
                    />
                  }
                />
                <Route
                  path="/household"
                  element={
                    <PlaceholderPage
                      title="Haneler"
                      description="İsteğe bağlı ortak hane oluşturma, katılım ve yönetim."
                    />
                  }
                />
                <Route path="/notifications" element={<NotificationsPage />} />
                <Route
                  path="/savings"
                  element={
                    <PlaceholderPage
                      title="Tasarruf"
                      description="Kural tabanlı tasarruf önerileri."
                    />
                  }
                />
                <Route
                  path="/settings"
                  element={
                    <PlaceholderPage
                      title="Ayarlar"
                      description="Profil ve uygulama ayarları."
                    />
                  }
                />
              </Route>
            </Route>

            <Route path="*" element={<Navigate to="/dashboard" replace />} />
          </Routes>
        </BrowserRouter>
      </AuthProvider>
    </QueryClientProvider>
  )
}
