import { useState } from 'react'
import { Check, Copy, KeyRound, RefreshCw, ShieldOff } from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { formatJoinCode } from '@/lib/joinCode'
import {
  useDisableJoinCode,
  useJoinCode,
  useRegenerateJoinCode,
} from './useHouseholds'

interface JoinCodeCardProps {
  workspaceId: string
}

export function JoinCodeCard({ workspaceId }: JoinCodeCardProps) {
  const { data: code, isLoading, error } = useJoinCode(workspaceId, true)
  const regenerate = useRegenerateJoinCode(workspaceId)
  const disable = useDisableJoinCode(workspaceId)

  const [copied, setCopied] = useState(false)
  const [confirmAction, setConfirmAction] = useState<
    'regenerate' | 'disable' | null
  >(null)
  const [feedback, setFeedback] = useState<{
    type: 'success' | 'error'
    message: string
  } | null>(null)

  const formattedCode = code ? formatJoinCode(code) : null
  const isBusy = regenerate.isPending || disable.isPending

  const handleCopy = async () => {
    if (!formattedCode) return
    try {
      await navigator.clipboard.writeText(formattedCode)
      setCopied(true)
      window.setTimeout(() => setCopied(false), 2000)
    } catch {
      setFeedback({
        type: 'error',
        message: 'Kod panoya kopyalanamadı. Manuel olarak seçip kopyalayabilirsiniz.',
      })
    }
  }

  const handleRegenerate = async () => {
    setFeedback(null)
    try {
      await regenerate.mutateAsync()
      setConfirmAction(null)
      setFeedback({
        type: 'success',
        message: 'Yeni katılım kodu oluşturuldu. Eski kod devre dışı bırakıldı.',
      })
    } catch {
      setFeedback({
        type: 'error',
        message: 'Katılım kodu yenilenemedi. Lütfen tekrar deneyin.',
      })
    }
  }

  const handleDisable = async () => {
    setFeedback(null)
    try {
      await disable.mutateAsync()
      setConfirmAction(null)
      setFeedback({
        type: 'success',
        message: 'Katılım kodu devre dışı bırakıldı.',
      })
    } catch {
      setFeedback({
        type: 'error',
        message: 'Katılım kodu devre dışı bırakılamadı. Lütfen tekrar deneyin.',
      })
    }
  }

  return (
    <Card>
      <CardHeader>
        <div className="flex items-center gap-2">
          <KeyRound className="size-4 text-primary" />
          <CardTitle className="text-base sm:text-lg">Katılım Kodu</CardTitle>
        </div>
        <CardDescription>
          Katılım kodunu yalnızca hane sahibi görebilir, yenileyebilir ve devre
          dışı bırakabilir.
        </CardDescription>
      </CardHeader>

      <CardContent className="space-y-4">
        {isLoading && (
          <p className="text-sm text-muted-foreground">Kod yükleniyor…</p>
        )}

        {error && (
          <div
            role="alert"
            className="rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive"
          >
            Katılım kodu yüklenemedi.
          </div>
        )}

        {feedback && (
          <div
            role={feedback.type === 'error' ? 'alert' : 'status'}
            className={
              feedback.type === 'error'
                ? 'rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive'
                : 'rounded-xl border border-primary/25 bg-accent/40 px-3.5 py-2.5 text-sm text-foreground'
            }
          >
            {feedback.message}
          </div>
        )}

        {!isLoading && !error && (
          <>
            {formattedCode ? (
              <div className="flex flex-col gap-3 rounded-xl border border-border bg-secondary/45 p-4 sm:flex-row sm:items-center sm:justify-between">
                <div className="space-y-0.5">
                  <p className="text-xs font-medium text-muted-foreground">
                    Aktif Katılım Kodu
                  </p>
                  <p
                    data-testid="household-join-code"
                    className="font-mono text-lg font-semibold tracking-wider text-foreground sm:text-xl"
                  >
                    {formattedCode}
                  </p>
                </div>

                <Button
                  type="button"
                  variant="outline"
                  onClick={handleCopy}
                  className="w-full sm:w-auto"
                >
                  {copied ? (
                    <>
                      <Check className="size-4 text-primary" />
                      Kopyalandı
                    </>
                  ) : (
                    <>
                      <Copy className="size-4" />
                      Kopyala
                    </>
                  )}
                </Button>
              </div>
            ) : (
              <div className="rounded-xl border border-dashed border-border bg-secondary/35 p-4 text-sm text-muted-foreground">
                Şu an aktif bir katılım kodu yok. Yeni üye davet etmek için
                aşağıdan yeni bir kod oluşturabilirsiniz.
              </div>
            )}

            {confirmAction === null ? (
              <div className="flex flex-col gap-2.5 sm:flex-row sm:flex-wrap">
                <Button
                  type="button"
                  variant="outline"
                  disabled={isBusy}
                  onClick={() => {
                    setFeedback(null)
                    if (formattedCode) {
                      setConfirmAction('regenerate')
                    } else {
                      void handleRegenerate()
                    }
                  }}
                  className="w-full sm:w-auto"
                >
                  <RefreshCw className="size-4" />
                  {formattedCode ? 'Kodu Yenile' : 'Yeni Kod Oluştur'}
                </Button>

                {formattedCode && (
                  <Button
                    type="button"
                    variant="outline"
                    disabled={isBusy}
                    onClick={() => {
                      setFeedback(null)
                      setConfirmAction('disable')
                    }}
                    className="w-full text-destructive hover:text-destructive sm:w-auto"
                  >
                    <ShieldOff className="size-4" />
                    Kodu Devre Dışı Bırak
                  </Button>
                )}
              </div>
            ) : (
              <div className="space-y-3 rounded-xl border border-border bg-secondary/50 p-4">
                <p className="text-sm text-foreground">
                  {confirmAction === 'regenerate'
                    ? 'Yeni bir kod üretildiğinde mevcut kod hemen geçersiz olur. Devam etmek istiyor musunuz?'
                    : 'Aktif katılım kodu devre dışı bırakılacak ve yeni kod oluşturana kadar kimse kodla katılamayacak. Devam etmek istiyor musunuz?'}
                </p>
                <div className="flex flex-col-reverse gap-2 sm:flex-row">
                  <Button
                    type="button"
                    variant="outline"
                    disabled={isBusy}
                    onClick={() => setConfirmAction(null)}
                    className="w-full sm:w-auto"
                  >
                    Vazgeç
                  </Button>
                  <Button
                    type="button"
                    variant={
                      confirmAction === 'disable' ? 'destructive' : 'default'
                    }
                    disabled={isBusy}
                    onClick={
                      confirmAction === 'regenerate'
                        ? handleRegenerate
                        : handleDisable
                    }
                    className="w-full sm:w-auto"
                  >
                    {isBusy
                      ? 'İşleniyor…'
                      : confirmAction === 'regenerate'
                        ? 'Evet, Kodu Yenile'
                        : 'Evet, Devre Dışı Bırak'}
                  </Button>
                </div>
              </div>
            )}
          </>
        )}
      </CardContent>
    </Card>
  )
}
