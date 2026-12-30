# EcoHome

Aplikasi mobile Flutter untuk marketplace produk olahan sampah organik (kompos). Project ini terhubung dengan backend [`ecohome-backend`](../ecohome-backend), yang menggunakan NestJS, PostgreSQL, Midtrans Snap, dan FastAPI untuk deteksi gambar kompos.

## Fitur

**Pembeli**

- Katalog produk, pencarian, filter kategori dan harga, serta detail produk
- Keranjang lokal dan checkout dengan alamat, kurir, metode pembayaran, dan catatan
- Pembayaran transfer bank/e-wallet/QRIS melalui Midtrans Snap atau COD
- Riwayat pesanan beserta sinkronisasi status dari backend
- Ulasan dan rating setelah pesanan selesai
- Panduan produksi, riwayat catatan produksi, EcoBot berbasis aturan, dan feedback
- Registrasi, login, refresh sesi, lupa kata sandi, edit profil, dan hapus akun
- Notifikasi in-app untuk pesanan, pembayaran, refund, pengajuan penjual, dan pencairan

**Penjual / mitra**

- Pengajuan sebagai penjual yang disetujui melalui panel admin
- Tambah dan ubah produk beserta unggah foto dan deteksi kompos
- Kelola stok, pesanan, laporan penjualan, rekening bank, saldo, dan riwayat pencairan
- Pesanan masuk, ubah status, laporan penjualan

## Struktur folder

```
lib/
├── core/        klien API, tema, utilitas, dan widget bersama
├── data/        data kategori/panduan dan ProductRepository
├── models/      model produk, pesanan, ulasan, produksi, dan pengguna
├── features/    implementasi fitur per modul
└── navigation/  navigasi utama
test/            unit test dan test logika
```

State memakai `ChangeNotifier` singleton, misalnya `AuthController.instance`, `OrderController.instance`, dan `ProductRepository.instance`.

## Menjalankan aplikasi

1. Jalankan backend. Untuk Docker:

```bash
cd ../ecohome-backend
cp .env.example .env
# Isi DB_PASSWORD, JWT_SECRET, JWT_REFRESH_SECRET, dan ADMIN_PASSWORD
docker compose up -d --build
```

2. Pasang dependency dan jalankan aplikasi Flutter:

```bash
flutter pub get
flutter run
flutter analyze
flutter test
```

Alamat API yang dipilih otomatis:

- Chrome/Windows: `http://localhost:3100/api/v1`
- Emulator Android: `http://10.0.2.2:3100/api/v1`

Untuk perangkat fisik dalam jaringan Wi-Fi yang sama:

```bash
flutter run --dart-define=API_BASE=http://<IP_LAPTOP>:3100/api/v1
```

Android/iOS memerlukan izin kamera dan galeri untuk fitur unggah foto.

## Panel admin

Panel admin bukan halaman Flutter. Saat dijalankan lewat Docker Compose, buka:

- `http://localhost:5173`

Login memakai `ADMIN_EMAIL` dan `ADMIN_PASSWORD` yang dikonfigurasi di file `.env` backend.

## Catatan konfigurasi

- Server Key Midtrans disimpan di backend, bukan aplikasi Flutter.
- EcoBot saat ini berbasis aturan kata kunci lokal, bukan LLM.
- Eksekusi pembayaran harus selalu disinkronkan dengan status pesanan dari server.
- Untuk perangkat fisik dan deployment rilis, gunakan HTTPS; konfigurasi HTTP localhost/`10.0.2.2` hanya untuk pengembangan.

