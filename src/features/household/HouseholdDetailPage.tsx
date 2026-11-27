import { useMemo, useState } from 'react'
import { Link, useNavigate, useParams } from 'react-router'
import {
  AlertTriangle,
  ArrowLeft,
  CalendarClock,
  Check,
  CreditCard,
  Crown,
  Home,
  LogOut,
  Pencil,
  Plus,
  Shield,
  Trash2,
  UserMinus,
  Users,
  Wallet,
  X,
} from 'lucide-react'
import { Button } from '@/components/ui/button'
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { useAuth } from '@/features/auth/authContext'
import {
  DonutChartCard,
  type DonutSliceInput,
} from '@/features/dashboard/DonutChartCard'
import {
  CATEGORY_LABELS,
  formatDateTR,
  FREQUENCY_LABELS,
} from '@/features/payments/constants'
import { useWorkspacePayments } from '@/features/payments/usePayments'
import { formatTRY, isZeroAmount } from '@/lib/money'
import { useWorkspaceStore } from '@/stores/workspaceStore'
import type { HouseholdMemberItem } from './api'
import { JoinCodeCard } from './JoinCodeCard'
import { MemberResponsibilityCard } from './MemberResponsibilityCard'
import { ROLE_LABELS } from './schemas'
import {
  useCloseHousehold,
  useHouseholdDetail,
  useLeaveHousehold,
  useRemoveMember,
  useRenameHousehold,
  useSetMemberRole,
  useTransferOwnership,
} from './useHouseholds'

type PendingMemberAction =
  | { type: 'remove'; member: HouseholdMemberItem }
  | { type: 'transfer'; member: HouseholdMemberItem }
  | null

export function HouseholdDetailPage() {
  const { id } = useParams<{ id: string }>()
  const navigate = useNavigate()
  const { user } = useAuth()
  const activeWorkspaceId = useWorkspaceStore((s) => s.activeWorkspaceId)
  const setActiveWorkspace = useWorkspaceStore((s) => s.setActiveWorkspace)

  const { data: detail, isLoading, error } = useHouseholdDetail(id)
  const { data: payments = [], isLoading: paymentsLoading } =
    useWorkspacePayments(detail?.id ?? null)

  const renameMutation = useRenameHousehold(id)
  const setRoleMutation = useSetMemberRole(id)
  const removeMutation = useRemoveMember(id)
  const transferMutation = useTransferOwnership(id)
  const leaveMutation = useLeaveHousehold()
  const closeMutation = useCloseHousehold()

  // Hane adı düzenleme durumu
  const [editingName, setEditingName] = useState(false)
  const [draftName, setDraftName] = useState('')
  const [renameError, setRenameError] = useState<string | null>(null)

  // Üye aksiyon onay ve geri bildirim durumu
  const [pendingAction, setPendingAction] = useState<PendingMemberAction>(null)
  const [memberFeedback, setMemberFeedback] = useState<{
    type: 'success' | 'error'
    message: string
  } | null>(null)

  // Haneden ayrılma ve kapatma onayları
  const [confirmLeave, setConfirmLeave] = useState(false)
  const [leaveError, setLeaveError] = useState<string | null>(null)
  const [showCloseBox, setShowCloseBox] = useState(false)
  const [confirmCloseName, setConfirmCloseName] = useState('')
  const [closeError, setCloseError] = useState<string | null>(null)

  const isOwner = detail?.my_role === 'owner'
  const canRename = detail?.my_role === 'owner' || detail?.my_role === 'admin'

  const memberNameMap = useMemo(() => {
    const map = new Map<string, string>()
    for (const m of detail?.members ?? []) {
      map.set(m.user_id, m.full_name)
    }
    return map
  }, [detail?.members])

  const categorySlices: DonutSliceInput[] = useMemo(
    () =>
      (detail?.category_breakdown ?? []).map((item) => ({
        key: item.category,
        label: CATEGORY_LABELS[item.category] ?? item.category,
        amount: item.monthly_total,
      })),
    [detail?.category_breakdown],
  )

  const activePayments = useMemo(
    () => payments.filter((p) => p.is_active),
    [payments],
  )

  const startRename = () => {
    if (!detail) return
    setRenameError(null)
    setDraftName(detail.name)
    setEditingName(true)
  }

  const handleSaveRename = async () => {
    const trimmed = draftName.trim()
    if (trimmed.length < 1 || trimmed.length > 60) {
      setRenameError('Hane adı 1 ile 60 karakter arasında olmalıdır.')
      return
    }
    setRenameError(null)
    try {
      await renameMutation.mutateAsync(trimmed)
      setEditingName(false)
    } catch {
      setRenameError('Hane adı güncellenemedi. Lütfen tekrar deneyin.')
    }
  }

  const handleToggleRole = async (member: HouseholdMemberItem) => {
    setMemberFeedback(null)
    const nextRole = member.role === 'admin' ? 'member' : 'admin'
    try {
      await setRoleMutation.mutateAsync({
        targetUserId: member.user_id,
        role: nextRole,
      })
      setMemberFeedback({
        type: 'success',
        message: `${member.full_name} için rol "${ROLE_LABELS[nextRole]}" olarak güncellendi.`,
      })
    } catch {
      setMemberFeedback({
        type: 'error',
        message: 'Üye rolü güncellenemedi. Lütfen tekrar deneyin.',
      })
    }
  }

  const handleConfirmMemberAction = async () => {
    if (!pendingAction) return
    setMemberFeedback(null)

    if (pendingAction.type === 'remove') {
      try {
        await removeMutation.mutateAsync(pendingAction.member.user_id)
        setPendingAction(null)
        setMemberFeedback({
          type: 'success',
          message: `${pendingAction.member.full_name} haneden çıkarıldı.`,
        })
      } catch {
        setMemberFeedback({
          type: 'error',
          message: 'Üye çıkarılırken bir hata oluştu.',
        })
      }
      return
    }

    if (pendingAction.type === 'transfer') {
      try {
        await transferMutation.mutateAsync(pendingAction.member.user_id)
        setPendingAction(null)
        setMemberFeedback({
          type: 'success',
          message: `Hane sahipliği ${pendingAction.member.full_name} kullanıcısına devredildi. Artık yönetici rolündesiniz.`,
        })
      } catch (err) {
        const msg =
          err instanceof Error && err.message.includes('10')
            ? 'Hedef kullanıcı zaten en fazla 10 hanenin sahibi olduğu için sahiplik devredilemedi.'
            : 'Sahiplik devri sırasında bir hata oluştu.'
        setMemberFeedback({
          type: 'error',
          message: msg,
        })
      }
    }
  }

  const handleLeave = async () => {
    if (!id) return
    setLeaveError(null)
    try {
      await leaveMutation.mutateAsync(id)
      if (activeWorkspaceId === id) {
        setActiveWorkspace(null)
      }
      navigate('/household', { replace: true })
    } catch {
      setLeaveError('Haneden ayrılırken bir hata oluştu. Lütfen tekrar deneyin.')
    }
  }

  const handleCloseHousehold = async () => {
    if (!id || !detail) return
    if (confirmCloseName.trim() !== detail.name) return
    setCloseError(null)
    try {
      await closeMutation.mutateAsync(id)
      if (activeWorkspaceId === id) {
        setActiveWorkspace(null)
      }
      navigate('/household', { replace: true })
    } catch {
      setCloseError('Hane kapatılırken bir hata oluştu. Lütfen tekrar deneyin.')
    }
  }

  const isMemberActionBusy =
    setRoleMutation.isPending ||
    removeMutation.isPending ||
    transferMutation.isPending

  return (
    <section className="space-y-6">
      <div>
        <Button
          type="button"
          variant="ghost"
          onClick={() => navigate('/household')}
          className="-ml-2 text-muted-foreground hover:text-foreground"
        >
          <ArrowLeft className="size-4" />
          Hanelerime Dön
        </Button>
      </div>

      {isLoading && (
        <Card>
          <CardContent className="py-12 text-center text-sm text-muted-foreground">
            Hane bilgileri yükleniyor…
          </CardContent>
        </Card>
      )}

      {!isLoading && (error || !detail) && (
        <Card>
          <CardContent className="space-y-3 py-12 text-center">
            <p className="text-sm text-destructive">
              Hane bulunamadı veya bu haneye erişim yetkiniz yok.
            </p>
            <Button
              type="button"
              variant="outline"
              onClick={() => navigate('/household')}
            >
              Hanelerime Dön
            </Button>
          </CardContent>
        </Card>
      )}

      {!isLoading && detail && (
        <>
          {/* Hane başlığı ve ad düzenleme */}
          <div className="space-y-3">
            <div className="flex flex-wrap items-center gap-2">
              <span className="inline-flex items-center gap-1 rounded-full bg-accent px-2.5 py-0.5 text-xs font-medium text-accent-foreground">
                <Home className="size-3.5" />
                Ortak Hane
              </span>
              <span className="rounded-full bg-secondary px-2.5 py-0.5 text-xs font-medium text-secondary-foreground">
                Rolünüz: {ROLE_LABELS[detail.my_role]}
              </span>
            </div>

            {!editingName ? (
              <div className="flex flex-wrap items-center justify-between gap-3">
                <div className="min-w-0 space-y-1">
                  <h1 className="truncate text-2xl font-semibold tracking-tight text-foreground">
                    {detail.name}
                  </h1>
                  <p className="text-sm text-muted-foreground">
                    Bu hanedeki giderler kişisel çalışma alanınızdan ayrı
                    hesaplanır.
                  </p>
                </div>

                {canRename && (
                  <Button
                    type="button"
                    variant="outline"
                    size="sm"
                    onClick={startRename}
                    className="w-full sm:w-auto"
                  >
                    <Pencil className="size-4" />
                    Hane Adını Değiştir
                  </Button>
                )}
              </div>
            ) : (
              <Card className="border-primary/30">
                <CardContent className="space-y-3 p-4">
                  <Label htmlFor="rename-household-input">Yeni Hane Adı</Label>
                  <div className="flex flex-col gap-2 sm:flex-row">
                    <Input
                      id="rename-household-input"
                      value={draftName}
                      onChange={(e) => setDraftName(e.target.value)}
                      maxLength={60}
                      disabled={renameMutation.isPending}
                      className="sm:max-w-sm"
                    />
                    <div className="flex gap-2">
                      <Button
                        type="button"
                        disabled={renameMutation.isPending}
                        onClick={handleSaveRename}
                      >
                        <Check className="size-4" />
                        {renameMutation.isPending ? 'Kaydediliyor…' : 'Kaydet'}
                      </Button>
                      <Button
                        type="button"
                        variant="outline"
                        disabled={renameMutation.isPending}
                        onClick={() => {
                          setEditingName(false)
                          setRenameError(null)
                        }}
                      >
                        <X className="size-4" />
                        İptal
                      </Button>
                    </div>
                  </div>
                  {renameError && (
                    <p className="text-xs text-destructive">{renameError}</p>
                  )}
                </CardContent>
              </Card>
            )}
          </div>

          {/* 3 Sade Özet Kartı */}
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
            <Card>
              <CardContent className="flex items-start justify-between gap-3 p-5">
                <div className="space-y-1">
                  <p className="text-xs font-medium text-muted-foreground">
                    Aylık Eşdeğer Toplam
                  </p>
                  <p className="text-2xl font-semibold tabular-nums text-foreground">
                    {formatTRY(detail.monthly_total)}
                  </p>
                  <p className="text-xs text-muted-foreground">
                    Yıllık ~{formatTRY(detail.yearly_total)}
                  </p>
                </div>
                <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-accent text-primary">
                  <Wallet className="size-5" />
                </span>
              </CardContent>
            </Card>

            <Card>
              <CardContent className="flex items-start justify-between gap-3 p-5">
                <div className="space-y-1">
                  <p className="text-xs font-medium text-muted-foreground">
                    Üye Sayısı
                  </p>
                  <p className="text-2xl font-semibold tabular-nums text-foreground">
                    {detail.member_count}
                    <span className="text-sm font-normal text-muted-foreground">
                      {' '}
                      / 20
                    </span>
                  </p>
                  <p className="text-xs text-muted-foreground">
                    Mevcut hane üyeleri
                  </p>
                </div>
                <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-secondary text-primary">
                  <Users className="size-5" />
                </span>
              </CardContent>
            </Card>

            <Card>
              <CardContent className="flex items-start justify-between gap-3 p-5">
                <div className="space-y-1">
                  <p className="text-xs font-medium text-muted-foreground">
                    Aktif Hane Ödemesi
                  </p>
                  <p className="text-2xl font-semibold tabular-nums text-foreground">
                    {detail.active_payment_count}
                  </p>
                  <p className="text-xs text-muted-foreground">
                    Kayıtlı düzenli gider
                  </p>
                </div>
                <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-secondary text-primary">
                  <CreditCard className="size-5" />
                </span>
              </CardContent>
            </Card>
          </div>

          {/* 2 Sade Analiz: Kategori Dağılımı + Üye Sorumluluk Özeti */}
          <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
            <DonutChartCard
              title="Kategori Dağılımı"
              description="Aktif hane giderlerinin kategori bazlı aylık eşdeğer dağılımı."
              slices={categorySlices}
              emptyMessage="Ücretli aktif hane ödemesi eklendiğinde kategori dağılımı burada görünür."
            />

            <MemberResponsibilityCard items={detail.assignee_breakdown} />
          </div>

          {/* Aktif Hane Ödemeleri */}
          <Card>
            <CardHeader className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
              <div className="space-y-1">
                <CardTitle className="text-base sm:text-lg">
                  Aktif Hane Ödemeleri
                </CardTitle>
                <CardDescription>
                  Bu hanede kayıtlı aktif düzenli giderler.
                </CardDescription>
              </div>
              <Link
                to={`/payments/new?workspaceId=${detail.id}`}
                className="w-full sm:w-auto"
              >
                <Button size="sm" className="w-full sm:w-auto">
                  <Plus className="size-4" />
                  Ödeme Ekle
                </Button>
              </Link>
            </CardHeader>
            <CardContent>
              {paymentsLoading ? (
                <p className="py-6 text-center text-sm text-muted-foreground">
                  Ödemeler yükleniyor…
                </p>
              ) : activePayments.length === 0 ? (
                <div className="rounded-xl border border-dashed border-border bg-secondary/35 p-6 text-center text-sm text-muted-foreground">
                  Bu hanede henüz aktif ödeme bulunmuyor.
                </div>
              ) : (
                <ul className="divide-y divide-border">
                  {activePayments.map((payment) => {
                    const isFree = isZeroAmount(payment.amount)
                    const assigneeName = payment.assigned_to
                      ? (memberNameMap.get(payment.assigned_to) ?? 'Hane Üyesi')
                      : 'Ortak'

                    return (
                      <li
                        key={payment.id}
                        className="flex flex-col gap-2 py-3.5 first:pt-0 last:pb-0 sm:flex-row sm:items-center sm:justify-between"
                      >
                        <div className="min-w-0 space-y-1">
                          <div className="flex flex-wrap items-center gap-2">
                            <span className="truncate font-medium text-foreground">
                              {payment.name}
                            </span>
                            <span className="rounded-full bg-secondary px-2 py-0.5 text-[11px] font-medium text-secondary-foreground">
                              {CATEGORY_LABELS[payment.category] ??
                                payment.category}
                            </span>
                            <span className="rounded-full bg-accent/60 px-2 py-0.5 text-[11px] font-medium text-accent-foreground">
                              Sorumlu: {assigneeName}
                            </span>
                          </div>
                          <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-muted-foreground">
                            <span>
                              {FREQUENCY_LABELS[payment.frequency] ??
                                payment.frequency}
                            </span>
                            {payment.effective_next_due_date && (
                              <span className="inline-flex items-center gap-1">
                                <CalendarClock className="size-3.5 shrink-0" />
                                Sonraki:{' '}
                                {formatDateTR(payment.effective_next_due_date)}
                              </span>
                            )}
                          </div>
                        </div>

                        <div className="text-left sm:text-right">
                          <p className="font-semibold tabular-nums text-foreground">
                            {formatTRY(payment.amount)}
                          </p>
                          {payment.frequency !== 'monthly' && !isFree && (
                            <p className="text-xs tabular-nums text-muted-foreground">
                              Aylık ~{formatTRY(payment.monthly_equivalent)}
                            </p>
                          )}
                        </div>
                      </li>
                    )
                  })}
                </ul>
              )}
            </CardContent>
          </Card>

          {/* Üyeler ve Roller */}
          <Card>
            <CardHeader>
              <CardTitle className="text-base sm:text-lg">
                Üyeler ve Roller
              </CardTitle>
              <CardDescription>
                Hane üyeleri ve rol bazlı yönetim işlemleri.
              </CardDescription>
            </CardHeader>
            <CardContent className="space-y-4">
              {memberFeedback && (
                <div
                  role={memberFeedback.type === 'error' ? 'alert' : 'status'}
                  className={
                    memberFeedback.type === 'error'
                      ? 'rounded-xl border border-destructive/25 bg-destructive/8 px-3.5 py-2.5 text-sm text-destructive'
                      : 'rounded-xl border border-primary/25 bg-accent/40 px-3.5 py-2.5 text-sm text-foreground'
                  }
                >
                  {memberFeedback.message}
                </div>
              )}

              {pendingAction && (
                <div className="space-y-3 rounded-xl border border-border bg-secondary/50 p-4">
                  <p className="text-sm font-medium text-foreground">
                    {pendingAction.type === 'remove'
                      ? `${pendingAction.member.full_name} kullanıcısını haneden çıkarmak istediğinize emin misiniz? Bu kişiye atanmış ödemeler ortak (atanmamış) durumuna döner.`
                      : `Hane sahipliğini ${pendingAction.member.full_name} kullanıcısına devretmek istediğinize emin misiniz? Devir sonrası rolünüz "Yönetici" olur ve katılım kodu yönetimi yeni sahibe geçer.`}
                  </p>
                  <div className="flex flex-col-reverse gap-2 sm:flex-row">
                    <Button
                      type="button"
                      variant="outline"
                      disabled={isMemberActionBusy}
                      onClick={() => setPendingAction(null)}
                      className="w-full sm:w-auto"
                    >
                      Vazgeç
                    </Button>
                    <Button
                      type="button"
                      variant={
                        pendingAction.type === 'remove'
                          ? 'destructive'
                          : 'default'
                      }
                      disabled={isMemberActionBusy}
                      onClick={handleConfirmMemberAction}
                      className="w-full sm:w-auto"
                    >
                      {isMemberActionBusy
                        ? 'İşleniyor…'
                        : pendingAction.type === 'remove'
                          ? 'Evet, Üyeyi Çıkar'
                          : 'Evet, Sahipliği Devret'}
                    </Button>
                  </div>
                </div>
              )}

              <ul className="divide-y divide-border">
                {detail.members.map((member) => {
                  const isSelf = member.user_id === user?.id
                  const canOwnerManage = isOwner && !isSelf && member.role !== 'owner'
                  const canAdminRemove =
                    detail.my_role === 'admin' &&
                    !isSelf &&
                    member.role === 'member'

                  return (
                    <li
                      key={member.user_id}
                      className="flex flex-col gap-3 py-3.5 first:pt-0 last:pb-0 sm:flex-row sm:items-center sm:justify-between"
                    >
                      <div className="min-w-0 space-y-0.5">
                        <div className="flex flex-wrap items-center gap-2">
                          <span className="truncate font-medium text-foreground">
                            {member.full_name}
                            {isSelf && (
                              <span className="ml-1.5 text-xs font-normal text-muted-foreground">
                                (Siz)
                              </span>
                            )}
                          </span>
                          <span className="rounded-full bg-secondary px-2.5 py-0.5 text-xs font-medium text-secondary-foreground">
                            {ROLE_LABELS[member.role]}
                          </span>
                        </div>
                        <p className="text-xs text-muted-foreground">
                          Katılım: {formatDateTR(member.joined_at.slice(0, 10))}
                        </p>
                      </div>

                      {(canOwnerManage || canAdminRemove) && (
                        <div className="flex flex-wrap items-center gap-2">
                          {canOwnerManage && (
                            <>
                              <Button
                                type="button"
                                variant="outline"
                                size="sm"
                                disabled={isMemberActionBusy}
                                onClick={() => handleToggleRole(member)}
                              >
                                <Shield className="size-3.5" />
                                {member.role === 'admin'
                                  ? 'Üye Yap'
                                  : 'Yönetici Yap'}
                              </Button>

                              <Button
                                type="button"
                                variant="outline"
                                size="sm"
                                disabled={isMemberActionBusy}
                                onClick={() => {
                                  setMemberFeedback(null)
                                  setPendingAction({
                                    type: 'transfer',
                                    member,
                                  })
                                }}
                              >
                                <Crown className="size-3.5" />
                                Sahipliği Devret
                              </Button>
                            </>
                          )}

                          <Button
                            type="button"
                            variant="outline"
                            size="sm"
                            disabled={isMemberActionBusy}
                            onClick={() => {
                              setMemberFeedback(null)
                              setPendingAction({ type: 'remove', member })
                            }}
                            className="text-destructive hover:text-destructive"
                          >
                            <UserMinus className="size-3.5" />
                            Çıkar
                          </Button>
                        </div>
                      )}
                    </li>
                  )
                })}
              </ul>

              {/* Haneden Ayrıl bölümü */}
              <div className="border-t border-border pt-4">
                {isOwner ? (
                  <p className="text-xs leading-relaxed text-muted-foreground">
                    Hane sahibi olarak haneden ayrılmak için önce sahipliği
                    yukarıdan başka bir üyeye devretmeli veya aşağıdan haneyi
                    kapatmalısınız.
                  </p>
                ) : !confirmLeave ? (
                  <Button
                    type="button"
                    variant="outline"
                    onClick={() => {
                      setLeaveError(null)
                      setConfirmLeave(true)
                    }}
                    className="w-full text-destructive hover:text-destructive sm:w-auto"
                  >
                    <LogOut className="size-4" />
                    Haneden Ayrıl
                  </Button>
                ) : (
                  <div className="space-y-3 rounded-xl border border-destructive/25 bg-destructive/8 p-4">
                    <p className="text-sm font-medium text-destructive">
                      &ldquo;{detail.name}&rdquo; hanesinden ayrılmak istediğinize
                      emin misiniz? Ayrıldıktan sonra bu hanenin ödemelerine ve
                      bildirimlerine erişemezsiniz.
                    </p>
                    {leaveError && (
                      <p className="text-xs text-destructive">{leaveError}</p>
                    )}
                    <div className="flex flex-col-reverse gap-2 sm:flex-row">
                      <Button
                        type="button"
                        variant="outline"
                        disabled={leaveMutation.isPending}
                        onClick={() => setConfirmLeave(false)}
                        className="w-full sm:w-auto"
                      >
                        Vazgeç
                      </Button>
                      <Button
                        type="button"
                        variant="destructive"
                        disabled={leaveMutation.isPending}
                        onClick={handleLeave}
                        className="w-full sm:w-auto"
                      >
                        {leaveMutation.isPending
                          ? 'Ayrılınıyor…'
                          : 'Evet, Haneden Ayrıl'}
                      </Button>
                    </div>
                  </div>
                )}
              </div>
            </CardContent>
          </Card>

          {/* Yalnızca Owner: Katılım Kodu Yönetimi */}
          {isOwner && <JoinCodeCard workspaceId={detail.id} />}

          {/* Yalnızca Owner: Haneyi Kapat (Geri Alınamaz + Hane Adı Onaylı) */}
          {isOwner && (
            <Card className="border-destructive/30">
              <CardHeader>
                <div className="flex items-center gap-2 text-destructive">
                  <AlertTriangle className="size-4" />
                  <CardTitle className="text-base text-destructive sm:text-lg">
                    Haneyi Kapat
                  </CardTitle>
                </div>
                <CardDescription>
                  Bu işlem geri alınamaz. Hane kapatıldığında tüm üyelikler,
                  katılım kodları, hane ödemeleri ve ilgili bildirimler kalıcı
                  olarak silinir. Kişisel çalışma alanınız etkilenmez.
                </CardDescription>
              </CardHeader>
              <CardContent>
                {!showCloseBox ? (
                  <Button
                    type="button"
                    variant="destructive"
                    onClick={() => {
                      setCloseError(null)
                      setConfirmCloseName('')
                      setShowCloseBox(true)
                    }}
                    className="w-full sm:w-auto"
                  >
                    <Trash2 className="size-4" />
                    Haneyi Kapat
                  </Button>
                ) : (
                  <div className="space-y-4 rounded-xl border border-destructive/25 bg-destructive/8 p-4">
                    <p className="text-sm font-medium text-destructive">
                      Onaylamak için lütfen hane adını tam olarak yazın:{' '}
                      <span className="font-semibold underline">
                        {detail.name}
                      </span>
                    </p>

                    <div className="space-y-1.5">
                      <Label htmlFor="confirm-close-household-name">
                        Hane Adı Onayı
                      </Label>
                      <Input
                        id="confirm-close-household-name"
                        value={confirmCloseName}
                        onChange={(e) => setConfirmCloseName(e.target.value)}
                        placeholder={detail.name}
                        disabled={closeMutation.isPending}
                      />
                    </div>

                    {closeError && (
                      <p className="text-xs text-destructive">{closeError}</p>
                    )}

                    <div className="flex flex-col-reverse gap-2 sm:flex-row">
                      <Button
                        type="button"
                        variant="outline"
                        disabled={closeMutation.isPending}
                        onClick={() => {
                          setShowCloseBox(false)
                          setConfirmCloseName('')
                          setCloseError(null)
                        }}
                        className="w-full sm:w-auto"
                      >
                        Vazgeç
                      </Button>
                      <Button
                        type="button"
                        variant="destructive"
                        disabled={
                          closeMutation.isPending ||
                          confirmCloseName.trim() !== detail.name
                        }
                        onClick={handleCloseHousehold}
                        className="w-full sm:w-auto"
                      >
                        {closeMutation.isPending
                          ? 'Kapatılıyor…'
                          : 'Haneyi Kalıcı Olarak Kapat'}
                      </Button>
                    </div>
                  </div>
                )}
              </CardContent>
            </Card>
          )}
        </>
      )}
    </section>
  )
}
