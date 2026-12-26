# EcoHome

Aplikasi marketplace Flutter untuk produk olahan sampah organik (kompos) dengan sisi pembeli dan penjual. Terhubung ke backend **`ecohome-backend`** (NestJS + PostgreSQL + Midtrans Snap + FastAPI model deteksi kompos). Proyek capstone.

## Fitur

**Pembeli**
- Katalog, pencarian, filter harga, urut harga/rating, detail produk
- Keranjang (lokal) dan checkout (alamat, kurir, metode bayar, catatan penjual)
- Pembayaran online via Midtrans Snap (transfer bank, e-wallet, QRIS) dan COD
- Riwayat transaksi dan status pesanan dari server
- Ulasan dan rating produk setelah pesanan selesai
- Panduan mengolah sampah (progres tersinkron ke server), catatan produksi, EcoBot (rule-based), feedback aplikasi

**Penjual / mitra**
- Pendaftaran mudah, verifikasi lewat panel admin web (`/admin`)
- Tambah/ubah produk dengan unggah foto dan deteksi kompos (`POST /photo-check`), kelola stok
- Pesanan masuk, ubah status, laporan penjualan
- Saldo & riwayat pencairan dana (pesanan pembayaran online/non-COD yang sudah selesai & melewati masa tahan)
- Rekening bank pencairan dan hapus akun

## Struktur folder

```
lib/
├── core/        klien API, tema, widget bersama, utilitas
├── data/        data panduan/kategori dan ProductRepository
├── models/      model data (produk, pesanan, ulasan, dll.)
├── features/    satu folder per fitur (account, cart, seller, reviews, ...)
└── navigation/  navigasi utama
test/            unit test
```

State memakai `ChangeNotifier` singleton (misalnya `OrderController.instance`).

## Menjalankan

1. Jalankan backend `ecohome-backend` (default di port **`3100`**).
2. Jalankan aplikasi Flutter:

```bash
flutter pub get
flutter run          # Chrome/Windows: localhost:3100, Emulator Android: 10.0.2.2:3100
flutter analyze
flutter test
```

Untuk perangkat HP asli dalam satu jaringan Wi-Fi:

```bash
flutter run --dart-define=API_BASE=http://<IP_LAPTOP>:3100/api/v1
```

Android/iOS memerlukan izin kamera dan galeri (sudah diatur untuk `image_picker`).

## Catatan

- Server Key Midtrans disimpan di backend (`ecohome-backend`), bukan di aplikasi.
- EcoBot saat ini masih berbasis aturan kata kunci lokal (bukan LLM).
- Panel admin web tersedia di `http://localhost:3100/admin`.
