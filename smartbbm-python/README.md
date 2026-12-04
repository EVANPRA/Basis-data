# SmartBBM – Aplikasi Python (Flask)

Aplikasi web Python untuk mengakses database MySQL `smartbbm` (Tahap 6 Proyek Basis Data).

## Kebutuhan

- Python 3.10+ (dipakai: Python 3.13 dari Laragon)
- MySQL dengan database `smartbbm` (jalankan `projectBBM_database.sql`)
- Paket: Flask dan PyMySQL (`requirements.txt`)

## Menjalankan di VS Code

1. Nyalakan MySQL (Laragon → Start All).
2. Buka folder ini di VS Code (File → Open Folder).
3. Tekan **F5** (konfigurasi "Jalankan SmartBBM (Flask)").
4. Buka http://localhost:5000

Atau lewat terminal:

```
.venv\Scripts\python.exe app.py
```

### Menyiapkan ulang di komputer lain

```
python -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
```

Pengaturan koneksi database ada di `config.py`.

## Struktur

| File | Isi |
| --- | --- |
| `app.py` | Rute halaman: dasbor, transaksi, nota, pelanggan, kendaraan, stok, laporan |
| `db.py` | Koneksi PyMySQL, helper query, terjemahan pesan error MySQL |
| `config.py` | Host, port, user, password, nama database |
| `templates/` | Tampilan HTML (Jinja2) |
| `static/style.css` | Gaya tampilan |

## Pemetaan ketentuan Tahap 6

| Ketentuan | Fitur |
| --- | --- |
| Koneksi ke database | `db.py`; bilah hijau "Terhubung ke database smartbbm" di setiap halaman |
| Menampilkan data | Dasbor, daftar transaksi, nota, pelanggan, kendaraan, stok |
| Menambahkan data | Tambah pelanggan, kendaraan, transaksi baru (header + detail dalam satu transaksi database) |
| Mengubah data | Ubah pelanggan/kendaraan, ubah liter, selesaikan transaksi (Upd_dt/Upd_by), isi ulang stok |
| Menghapus data | Hapus pelanggan, kendaraan, transaksi (stok dikembalikan trigger) |
| Query penting | Halaman Laporan menjalankan query analitis F1–F8; dasbor memakai view v_status_stok |

Harga berlaku, subtotal, total, kuota harian, kepemilikan kendaraan, dan stok ditegakkan oleh trigger database; aplikasi menampilkan pesan penolakannya.
