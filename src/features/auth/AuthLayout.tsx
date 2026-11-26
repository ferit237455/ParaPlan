import type { ReactNode } from 'react'
import { Wallet } from 'lucide-react'

interface AuthLayoutProps {
  children: ReactNode
}

export function AuthLayout({ children }: AuthLayoutProps) {
  return (
    <div className="safe-pt safe-pb flex min-h-dvh w-full flex-col items-center justify-center bg-background px-4 py-8 sm:px-6">
      <div className="w-full max-w-md space-y-6">
        <div className="flex flex-col items-center gap-3 text-center">
          <div className="flex size-12 items-center justify-center rounded-2xl bg-primary text-primary-foreground shadow-sm">
            <Wallet className="size-6" />
          </div>
          <div className="space-y-0.5">
            <span className="text-lg font-semibold tracking-tight text-foreground">
              Cüzdanım
            </span>
            <p className="text-xs text-muted-foreground">
              Yinelenen ödemelerin sade yönetimi
            </p>
          </div>
        </div>

        {children}
      </div>
    </div>
  )
}
