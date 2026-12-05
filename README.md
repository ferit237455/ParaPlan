# ParaPlan

**ParaPlan**, kişisel ve isteğe bağlı ortak hane bazlı yinelenen ödemelerin (abonelikler, faturalar, kira vb.) tek yerden, sade ve düzenli biçimde takip edilmesini sağlayan **mobile-first responsive web + PWA** uygulamasıdır.

## Temel Özellikler

- **Kişisel Çalışma Alanı ve İsteğe Bağlı Hane Sistemi:** Her kullanıcı kayıt sonrası otomatik olarak kişisel çalışma alanına sahip olur; dilerse katılım koduyla ortak hanelere katılabilir veya yeni hane oluşturabilir. Kişisel ve hane ödemeleri tamamen ayrı tutulur.
- **Özet Paneli (Dashboard):** Bu ay planlanan ödemeler, 12 aylık tahmini maliyet (ve aylık ortalama maliyet), aktif ödeme sayısı, kategori/ödeme dağılım grafikleri ve yaklaşan ödemeler.
- **Ödeme Takvimi:** Aktif çalışma alanındaki yinelenen ödemelerin aylık takvim görünümü.
- **Uygulama İçi Bildirim Merkezi:** Yaklaşan ödeme ve abonelik bitiş tarihi hatırlatmaları.
- **Ayarlar ve Tema:** Profil adı düzenleme, şifre değiştirme, açık ve koyu tema desteği.

## Teknoloji Yığını

- **Frontend:** React, TypeScript, Vite, Tailwind CSS v4, React Router, TanStack Query, Zustand, React Hook Form, Zod, `decimal.js-light`, `vite-plugin-pwa`
- **Backend / Veritabanı:** Supabase (Auth, PostgreSQL, RLS)

## Yerel Geliştirme

```bash
npm install
npm run dev
```

### Kontroller ve Derleme

```bash
npm run lint
npm run build
```

> Ortam değişkenleri için `.env.example` dosyasını referans alarak `.env.local` dosyanızı yapılandırın.
