import { QueryClient, QueryClientProvider } from '@tanstack/react-query'
import { BrowserRouter, Navigate, Route, Routes } from 'react-router'
import { AppShell } from '@/components/layout/AppShell'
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
      <BrowserRouter>
        <Routes>
          <Route element={<AppShell />}>
            <Route index element={<Navigate to="/dashboard" replace />} />
            <Route
              path="/dashboard"
              element={
                <PlaceholderPage
                  title="Ana Sayfa"
                  description="Aktif çalışma alanı özeti ve yaklaşan ödemeler."
                />
              }
            />
            <Route
              path="/payments"
              element={
                <PlaceholderPage
                  title="Ödemeler"
                  description="Yinelenen ödemelerin listesi ve yönetimi."
                />
              }
            />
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
            <Route
              path="/notifications"
              element={
                <PlaceholderPage
                  title="Bildirimler"
                  description="Uygulama içi yaklaşan ödeme bildirim merkezi."
                />
              }
            />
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
            <Route path="*" element={<Navigate to="/dashboard" replace />} />
          </Route>
        </Routes>
      </BrowserRouter>
    </QueryClientProvider>
  )
}
