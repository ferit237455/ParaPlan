# ParaPlan

![React](https://img.shields.io/badge/React-19-14532d?style=flat-square&logo=react&logoColor=white)
![TypeScript](https://img.shields.io/badge/TypeScript-5-14532d?style=flat-square&logo=typescript&logoColor=white)
![Tailwind CSS](https://img.shields.io/badge/Tailwind_CSS-v4-14532d?style=flat-square&logo=tailwindcss&logoColor=white)
![Supabase](https://img.shields.io/badge/Supabase-PostgreSQL_%26_RLS-14532d?style=flat-square&logo=supabase&logoColor=white)
![PWA](https://img.shields.io/badge/PWA-Ready-14532d?style=flat-square)

**Yinelenen ödemelerinizi sade, net ve tek yerden planlayın.**

ParaPlan; abonelik, fatura ve kira gibi düzenli ödemelerinizi kişisel veya ortak hane alanlarında takip etmenizi sağlayan modern, mobil öncelikli bir web uygulamasıdır.

---

## Proje Hakkında

Abonelikler, faturalar ve dönemsel ödemeler farklı tarihlerde yenilendiğinde aylık ve yıllık toplam yükü öngörmek zorlaşır. ParaPlan, banka entegrasyonu veya karmaşık muhasebe ekranları gerektirmeden bu dağınıklığı tek bir sade görünümde toplamak için tasarlanmıştır.

Hem kendi düzenli giderlerini takip etmek isteyen bireyler hem de ev arkadaşları, çiftler ve aileler gibi ortak ödemeleri birlikte yöneten gruplar için uygundur. Her kullanıcı kayıtla birlikte otomatik bir **kişisel çalışma alanına** sahip olur; dilerse bir veya birden fazla **hane** oluşturabilir ya da katılım koduyla mevcut bir haneye katılabilir. Kişisel ve hane ödemeleri birbirinden tamamen ayrı tutulur.

---

## Özellikler

- **Tekrarlayan Ödeme Yönetimi:** Aylık, 3 aylık, 6 aylık ve yıllık ödemeleri ekleme, düzenleme, pasife alma ve silme; `0 ₺` ücretsiz deneme ve isteğe bağlı bitiş tarihi desteği.
- **Kişisel Çalışma Alanı:** Her kullanıcıya özel, diğer alanlardan tamamen izole kişisel ödeme takibi.
- **İsteğe Bağlı Hane Sistemi:** Katılım koduyla hanelere kolayca katılma, birden fazla haneyi yönetme ve çalışma alanları arasında geçiş yapma.
- **Dashboard ve Maliyet Analizleri:** *Bu Ay Planlanan Ödemeler*, *12 Aylık Tahmini Maliyet* (aylık ortalama maliyet ile birlikte), *Aktif Ödeme* sayısı, kategori ve ödeme bazlı dağılım grafikleri ile yaklaşan ödemeler listesi.
- **Ödeme Takvimi:** Aktif çalışma alanındaki yinelenen ödemelerin aylık takvim ızgarasında gün bazlı görüntülenmesi ve aylar arasında gezinme.
- **Yaklaşan Ödeme Bildirimleri:** Yaklaşan yenileme ve abonelik bitiş tarihi hatırlatmaları için uygulama içi bildirim merkezi, okunmamış rozeti ve toplu okundu işaretleme.
- **Hane Üyeleri ve Rol Yönetimi:** `Sahip`, `Yönetici` ve `Üye` rolleri; ödemelere sorumlu üye atama, rol güncelleme, üye çıkarma, sahiplik devri ve hane kapatma.
- **Açık, Koyu ve Lila Tema:** Ayarlar üzerinden anında geçiş yapılabilen, kalıcı olarak saklanan üç farklı tema seçeneği.
- **PWA ve Mobil Uyumluluk:** Mobil öncelikli duyarlı arayüz, alt gezinme çubuğu ve ana ekrana eklenebilir `standalone` PWA desteği.

---

## Kullanılan Teknolojiler

- **Frontend:** React, TypeScript, Vite, Tailwind CSS v4
- **Veri ve Durum Yönetimi:** TanStack Query, React Router, Zustand, React Hook Form, Zod
- **Backend ve Güvenlik:** Supabase (Auth, PostgreSQL, Row Level Security)
- **PWA ve Yayın:** `vite-plugin-pwa`, Vercel

---

## Canlı Uygulama

Uygulamaya tarayıcı veya mobil cihaz üzerinden doğrudan erişebilirsiniz:

**[https://paraplan-a.vercel.app](https://paraplan-a.vercel.app)**

---

## Proje Durumu

ParaPlan, temel kişisel ve hane ödeme yönetimi özelliklerini içeren, aktif olarak geliştirilen bir prototiptir.
