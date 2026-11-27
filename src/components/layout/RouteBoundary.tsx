import { Component, type ReactNode } from 'react'
import { AlertCircle, RefreshCw } from 'lucide-react'
import { Button } from '@/components/ui/button'

export function PageLoadingFallback() {
  return (
    <div
      role="status"
      aria-live="polite"
      className="flex min-h-[45vh] w-full items-center justify-center px-4 py-12"
    >
      <div className="flex flex-col items-center gap-3 text-center">
        <div className="size-8 animate-spin rounded-full border-2 border-primary/25 border-t-primary" />
        <p className="text-sm text-muted-foreground">Sayfa yükleniyor…</p>
      </div>
    </div>
  )
}

export function FullScreenLoadingFallback() {
  return (
    <div
      role="status"
      aria-live="polite"
      className="flex min-h-dvh w-full items-center justify-center bg-background px-4"
    >
      <div className="flex flex-col items-center gap-3 text-center">
        <div className="size-8 animate-spin rounded-full border-2 border-primary/25 border-t-primary" />
        <p className="text-sm text-muted-foreground">Sayfa yükleniyor…</p>
      </div>
    </div>
  )
}

interface RouteErrorBoundaryProps {
  children: ReactNode
  resetKey?: string
  fullScreen?: boolean
}

interface RouteErrorBoundaryState {
  hasError: boolean
  isChunkError: boolean
}

function isDynamicImportError(error: Error): boolean {
  const message = error.message.toLowerCase()
  return (
    error.name === 'ChunkLoadError' ||
    message.includes('failed to fetch dynamically imported module') ||
    message.includes('importing a module script failed') ||
    message.includes('loading chunk') ||
    message.includes('dynamically imported module')
  )
}

export class RouteErrorBoundary extends Component<
  RouteErrorBoundaryProps,
  RouteErrorBoundaryState
> {
  state: RouteErrorBoundaryState = {
    hasError: false,
    isChunkError: false,
  }

  static getDerivedStateFromError(error: Error): RouteErrorBoundaryState {
    return {
      hasError: true,
      isChunkError: isDynamicImportError(error),
    }
  }

  componentDidUpdate(prevProps: RouteErrorBoundaryProps) {
    if (this.state.hasError && prevProps.resetKey !== this.props.resetKey) {
      this.setState({ hasError: false, isChunkError: false })
    }
  }

  private handleRetry = () => {
    this.setState({ hasError: false, isChunkError: false })
  }

  private handleReload = () => {
    window.location.reload()
  }

  render() {
    if (!this.state.hasError) {
      return this.props.children
    }

    return (
      <div
        role="alert"
        className={
          this.props.fullScreen
            ? 'flex min-h-dvh w-full items-center justify-center bg-background px-4'
            : 'flex min-h-[45vh] w-full items-center justify-center px-4 py-12'
        }
      >
        <div className="w-full max-w-md rounded-2xl border border-border bg-card p-6 text-center shadow-xs">
          <div className="mx-auto mb-3 flex size-11 items-center justify-center rounded-xl bg-destructive/10 text-destructive">
            <AlertCircle className="size-5" />
          </div>
          <h2 className="text-base font-semibold text-foreground">
            {this.state.isChunkError
              ? 'Sayfa yüklenemedi'
              : 'Beklenmeyen bir hata oluştu'}
          </h2>
          <p className="mt-1.5 text-sm text-muted-foreground">
            {this.state.isChunkError
              ? 'Bağlantı kesilmiş veya uygulama güncellenmiş olabilir. Sayfayı yenileyerek tekrar deneyebilirsiniz.'
              : 'Bu görünüm şu anda açılamadı. Tekrar deneyebilir veya sayfayı yenileyebilirsiniz.'}
          </p>
          <div className="mt-5 flex flex-wrap items-center justify-center gap-2">
            <Button type="button" variant="outline" onClick={this.handleRetry}>
              Tekrar Dene
            </Button>
            <Button type="button" onClick={this.handleReload}>
              <RefreshCw className="size-4" />
              Sayfayı Yenile
            </Button>
          </div>
        </div>
      </div>
    )
  }
}
