"""SmartBBM - aplikasi web Python (Flask) untuk database smartbbm.

Jalankan:  python app.py   lalu buka http://localhost:5000
"""
from datetime import datetime

import pymysql
from flask import Flask, flash, redirect, render_template, request, session, url_for

import config
from db import close_db, one, pesan_error, rows, run, db

app = Flask(__name__)
app.secret_key = config.SECRET_KEY
app.teardown_appcontext(close_db)


class Gagal(Exception):
    """Kesalahan validasi aplikasi (bukan dari database)."""


# ---------------------------------------------------------------- helper ---
@app.template_filter("rp")
def rp(v):
    return "Rp" + f"{float(v or 0):,.0f}".replace(",", ".")


@app.template_filter("liter")
def liter(v):
    return f"{float(v or 0):,.2f}".replace(",", "X").replace(".", ",").replace("X", ".")


def staff_aktif():
    """Staff yang sedang bertugas, dipakai untuk kolom audit Create_by/Upd_by."""
    if not session.get("staff"):
        s = one("SELECT ID_Staff FROM staff ORDER BY ID_Staff LIMIT 1")
        session["staff"] = s["ID_Staff"] if s else ""
    return session["staff"]


@app.context_processor
def data_layout():
    """Data yang dipakai semua halaman: status koneksi dan daftar staff."""
    try:
        staff = rows("SELECT ID_Staff, Nama_Staff FROM staff ORDER BY ID_Staff")
        return {"koneksi_ok": True, "koneksi": "Terhubung ke database smartbbm",
                "daftar_staff": staff, "staff_aktif": staff_aktif()}
    except pymysql.MySQLError as e:
        return {"koneksi_ok": False, "koneksi": f"Gagal terhubung: {e}",
                "daftar_staff": [], "staff_aktif": ""}


@app.route("/ganti-staff")
def ganti_staff():
    session["staff"] = request.args.get("id", "")
    return redirect(request.referrer or url_for("dasbor"))


def angka(teks):
    return float(str(teks).strip().replace(",", "."))


def kerjakan(fungsi, sukses):
    """Menjalankan aksi database; pesan sukses atau error ditampilkan sebagai flash."""
    try:
        hasil = fungsi()
        flash(sukses if isinstance(sukses, str) else sukses(hasil), "ok")
        return hasil
    except pymysql.MySQLError as e:
        flash(pesan_error(e), "err")
    except (Gagal, ValueError) as e:
        flash(str(e) if isinstance(e, Gagal) else "Isian angka tidak valid.", "err")
    return None


# ----------------------------------------------------------------- dasbor ---
@app.route("/")
def dasbor():
    try:
        r = one("""SELECT
            (SELECT COUNT(*) FROM transaksi)                           AS jml_transaksi,
            (SELECT COALESCE(SUM(Total_Harga),0) FROM transaksi)       AS pendapatan,
            (SELECT COALESCE(SUM(Qty_Liter),0) FROM detail_transaksi)  AS liter,
            (SELECT COUNT(*) FROM pelanggan)                           AS pelanggan,
            (SELECT COUNT(*) FROM transaksi WHERE ID_Status='STS-1')   AS process,
            (SELECT COUNT(*) FROM v_status_stok WHERE Stok_Tersedia_Liter < 300) AS kritis""")
        stok = rows("""SELECT ID_SPBU, Nama_SPBU, Nama_Bensin, Stok_Tersedia_Liter, Status_Stok
                         FROM v_status_stok WHERE Stok_Tersedia_Liter < 1000
                        ORDER BY Stok_Tersedia_Liter""")
        proses = rows("""SELECT t.ID_Transaksi, t.No_Nota, t.Tgl_Transaksi, p.Nama_Lengkap, s.Nama_SPBU, t.Total_Harga
                           FROM transaksi t
                           JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
                           JOIN spbu s ON s.ID_SPBU = t.ID_SPBU
                          WHERE t.ID_Status = 'STS-1' ORDER BY t.Tgl_Transaksi""")
    except pymysql.MySQLError as e:
        flash(pesan_error(e), "err")
        r, stok, proses = None, [], []
    return render_template("dasbor.html", r=r, stok=stok, proses=proses)


# -------------------------------------------------------------- pelanggan ---
@app.route("/pelanggan", methods=["GET", "POST"])
def pelanggan():
    if request.method == "POST":
        f = request.form
        aksi = f.get("aksi")
        data = (f.get("NIK", "").strip(), f.get("Nama_Lengkap", "").strip(),
                f.get("No_Telepon", "").strip() or None, f.get("Alamat_Kabupaten", "").strip())
        if aksi == "tambah":
            def tambah():
                n = one("""SELECT COALESCE(MAX(CAST(SUBSTRING(ID_Pelanggan, 2) AS UNSIGNED)), 0) + 1 AS n
                             FROM pelanggan WHERE ID_Pelanggan REGEXP '^P[0-9]+$'""")["n"]
                run("""INSERT INTO pelanggan (ID_Pelanggan, NIK, Nama_Lengkap, No_Telepon, Alamat_Kabupaten)
                       VALUES (%s,%s,%s,%s,%s)""", (f"P{n}", *data))
                return f"P{n}"
            kerjakan(tambah, lambda i: f"Pelanggan {i} berhasil ditambahkan.")
        elif aksi == "ubah":
            pid = f.get("ID_Pelanggan", "")
            def ubah():
                if not one("SELECT 1 FROM pelanggan WHERE ID_Pelanggan=%s", (pid,)):
                    raise Gagal("Pelanggan tidak ditemukan.")
                run("""UPDATE pelanggan SET NIK=%s, Nama_Lengkap=%s, No_Telepon=%s, Alamat_Kabupaten=%s
                        WHERE ID_Pelanggan=%s""", (*data, pid))
            kerjakan(ubah, f"Data pelanggan {pid} berhasil diubah.")
        elif aksi == "hapus":
            pid = f.get("ID_Pelanggan", "")
            def hapus():
                if not run("DELETE FROM pelanggan WHERE ID_Pelanggan=%s", (pid,)):
                    raise Gagal("Pelanggan tidak ditemukan.")
            kerjakan(hapus, f"Pelanggan {pid} berhasil dihapus.")
        return redirect(url_for("pelanggan"))

    edit = None
    if request.args.get("edit"):
        edit = one("SELECT * FROM pelanggan WHERE ID_Pelanggan=%s", (request.args["edit"],))
    data = rows("""SELECT p.*, COUNT(DISTINCT k.No_Plat) AS Kendaraan, COUNT(DISTINCT t.ID_Transaksi) AS Transaksi
                     FROM pelanggan p
                     LEFT JOIN kendaraan k ON k.ID_Pelanggan = p.ID_Pelanggan
                     LEFT JOIN transaksi t ON t.ID_Pelanggan = p.ID_Pelanggan
                    GROUP BY p.ID_Pelanggan
                    ORDER BY CAST(SUBSTRING(p.ID_Pelanggan, 2) AS UNSIGNED)""")
    return render_template("pelanggan.html", data=data, edit=edit)


# -------------------------------------------------------------- kendaraan ---
@app.route("/kendaraan", methods=["GET", "POST"])
def kendaraan():
    if request.method == "POST":
        f = request.form
        aksi = f.get("aksi")
        plat = " ".join(f.get("No_Plat", "").upper().split())
        if aksi == "tambah":
            kerjakan(lambda: run("""INSERT INTO kendaraan (No_Plat, Jenis_Kendaraan, Kapasitas_CC, ID_Pelanggan)
                                    VALUES (%s,%s,%s,%s)""",
                                 (plat, f.get("Jenis_Kendaraan"), int(f.get("Kapasitas_CC") or 0), f.get("ID_Pelanggan"))),
                     f"Kendaraan {plat} berhasil ditambahkan.")
        elif aksi == "ubah":
            def ubah():
                if not one("SELECT 1 FROM kendaraan WHERE No_Plat=%s", (plat,)):
                    raise Gagal("Kendaraan tidak ditemukan.")
                run("UPDATE kendaraan SET Jenis_Kendaraan=%s, Kapasitas_CC=%s, ID_Pelanggan=%s WHERE No_Plat=%s",
                    (f.get("Jenis_Kendaraan"), int(f.get("Kapasitas_CC") or 0), f.get("ID_Pelanggan"), plat))
            kerjakan(ubah, f"Data kendaraan {plat} berhasil diubah.")
        elif aksi == "hapus":
            def hapus():
                if not run("DELETE FROM kendaraan WHERE No_Plat=%s", (plat,)):
                    raise Gagal("Kendaraan tidak ditemukan.")
            kerjakan(hapus, f"Kendaraan {plat} berhasil dihapus.")
        return redirect(url_for("kendaraan"))

    edit = None
    if request.args.get("edit"):
        edit = one("SELECT * FROM kendaraan WHERE No_Plat=%s", (request.args["edit"],))
    pel = rows("SELECT ID_Pelanggan, Nama_Lengkap FROM pelanggan ORDER BY CAST(SUBSTRING(ID_Pelanggan, 2) AS UNSIGNED)")
    data = rows("""SELECT k.No_Plat, k.Jenis_Kendaraan, k.Kapasitas_CC, k.ID_Pelanggan, p.Nama_Lengkap AS Pemilik
                     FROM kendaraan k JOIN pelanggan p ON p.ID_Pelanggan = k.ID_Pelanggan
                    ORDER BY k.ID_Pelanggan, k.No_Plat""")
    return render_template("kendaraan.html", data=data, edit=edit, pelanggan=pel)


# -------------------------------------------------------------- transaksi ---
@app.route("/transaksi", methods=["GET", "POST"])
def transaksi():
    if request.method == "POST":
        f = request.form
        aksi = f.get("aksi")
        staff = staff_aktif()
        conn = db()

        if aksi == "baru":
            def baru():
                detail = []
                for plat, bensin, qty in zip(f.getlist("No_Plat"), f.getlist("ID_Bensin"), f.getlist("Qty_Liter")):
                    if plat and qty.strip():
                        detail.append((plat, bensin, angka(qty)))
                if not detail:
                    raise Gagal("Transaksi harus memuat minimal satu kendaraan dan jumlah liter (R5).")
                # Header + detail disimpan dalam satu transaksi database: bila satu detail
                # ditolak trigger (kuota, stok, dll.), semuanya dibatalkan (rollback).
                conn.begin()
                try:
                    prefix = "NTA-" + datetime.now().strftime("%y%m%d") + "-"
                    n = one("SELECT COUNT(*) + 1 AS n FROM transaksi WHERE No_Nota LIKE %s", (prefix + "%",))["n"]
                    nota = f"{prefix}{n:03d}"
                    with conn.cursor() as cur:
                        cur.execute("""INSERT INTO transaksi (Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff,
                                                              ID_Status, Create_dt, Create_by)
                                       VALUES (NOW(), %s, %s, %s, %s, 'STS-1', NOW(), %s)""",
                                    (nota, f.get("ID_Pelanggan"), f.get("ID_SPBU"), staff, staff))
                        tid = cur.lastrowid
                        for plat, bensin, qty in detail:
                            cur.execute("""INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
                                           VALUES (%s,%s,%s,%s)""", (tid, plat, bensin, qty))
                    conn.commit()
                    return tid, nota
                except Exception:
                    conn.rollback()
                    raise
            hasil = kerjakan(baru, lambda h: f"Transaksi {h[1]} tersimpan. Harga, subtotal, total, dan stok dihitung otomatis oleh database.")
            if hasil:
                return redirect(url_for("nota", tid=hasil[0]))

        elif aksi == "selesai":
            def selesai():
                if not run("""UPDATE transaksi SET ID_Status='STS-2', Upd_dt=NOW(), Upd_by=%s
                               WHERE ID_Transaksi=%s AND ID_Status='STS-1'""", (staff, f.get("ID_Transaksi"))):
                    raise Gagal("Transaksi tidak ditemukan atau sudah Finished.")
            kerjakan(selesai, f"Transaksi ditandai Finished oleh {staff}.")

        elif aksi == "ubah_liter":
            tid = f.get("ID_Transaksi")
            def ubah_liter():
                key = (tid, f.get("No_Plat"), f.get("ID_Bensin"))
                if not one("SELECT 1 FROM detail_transaksi WHERE ID_Transaksi=%s AND No_Plat=%s AND ID_Bensin=%s", key):
                    raise Gagal("Baris detail tidak ditemukan.")
                run("UPDATE detail_transaksi SET Qty_Liter=%s WHERE ID_Transaksi=%s AND No_Plat=%s AND ID_Bensin=%s",
                    (angka(f.get("Qty_Liter")), *key))
                run("UPDATE transaksi SET Upd_dt=NOW(), Upd_by=%s WHERE ID_Transaksi=%s", (staff, tid))
            kerjakan(ubah_liter, "Jumlah liter diubah; subtotal, total, dan stok disesuaikan otomatis.")
            return redirect(url_for("nota", tid=tid))

        elif aksi == "hapus":
            def hapus():
                # Detail dihapus dulu (FK RESTRICT) agar trigger mengembalikan stok
                conn.begin()
                try:
                    with conn.cursor() as cur:
                        cur.execute("DELETE FROM detail_transaksi WHERE ID_Transaksi=%s", (f.get("ID_Transaksi"),))
                        if not cur.execute("DELETE FROM transaksi WHERE ID_Transaksi=%s", (f.get("ID_Transaksi"),)):
                            raise Gagal("Transaksi tidak ditemukan.")
                    conn.commit()
                except Exception:
                    conn.rollback()
                    raise
            kerjakan(hapus, "Transaksi dihapus dan stok dikembalikan.")
        return redirect(url_for("transaksi"))

    pel = rows("SELECT ID_Pelanggan, Nama_Lengkap FROM pelanggan ORDER BY CAST(SUBSTRING(ID_Pelanggan, 2) AS UNSIGNED)")
    kend = rows("SELECT No_Plat, Jenis_Kendaraan, ID_Pelanggan FROM kendaraan ORDER BY No_Plat")
    spbu = rows("SELECT ID_SPBU, Nama_SPBU FROM spbu ORDER BY ID_SPBU")
    bensin = rows("""SELECT b.ID_Bensin, b.Nama_Bensin, b.Kuota_Harian_Maks_Liter,
                            (SELECT h.Harga_Per_Liter FROM harga_bensin h WHERE h.ID_Bensin = b.ID_Bensin
                              AND h.Tgl_Berlaku <= CURDATE() ORDER BY h.Tgl_Berlaku DESC LIMIT 1) AS Harga
                       FROM bensin b ORDER BY b.ID_Bensin""")
    daftar = rows("""SELECT t.ID_Transaksi, t.No_Nota, t.Tgl_Transaksi, p.Nama_Lengkap AS Pelanggan,
                            s.Nama_SPBU AS SPBU, st.Nama_Staff AS Staff, ss.Nama_Status AS Status, t.Total_Harga
                       FROM transaksi t
                       JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
                       JOIN spbu s ON s.ID_SPBU = t.ID_SPBU
                       JOIN staff st ON st.ID_Staff = t.ID_Staff
                       JOIN `status` ss ON ss.ID_Status = t.ID_Status
                      ORDER BY t.Tgl_Transaksi DESC, t.ID_Transaksi DESC""")
    return render_template("transaksi.html", pelanggan=pel, kendaraan=kend, spbu=spbu, bensin=bensin, daftar=daftar)


@app.route("/transaksi/<int:tid>")
def nota(tid):
    t = one("""SELECT t.*, p.Nama_Lengkap, s.Nama_SPBU, s.Alamat_Lengkap, st.Nama_Staff, ss.Nama_Status
                 FROM transaksi t
                 JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
                 JOIN spbu s ON s.ID_SPBU = t.ID_SPBU
                 JOIN staff st ON st.ID_Staff = t.ID_Staff
                 JOIN `status` ss ON ss.ID_Status = t.ID_Status
                WHERE t.ID_Transaksi = %s""", (tid,))
    if not t:
        flash("Transaksi tidak ditemukan.", "err")
        return redirect(url_for("transaksi"))
    det = rows("""SELECT d.No_Plat, k.Jenis_Kendaraan, d.ID_Bensin, b.Nama_Bensin, d.Qty_Liter, d.Harga_Satuan, d.Subtotal
                    FROM detail_transaksi d
                    JOIN kendaraan k ON k.No_Plat = d.No_Plat
                    JOIN bensin b ON b.ID_Bensin = d.ID_Bensin
                   WHERE d.ID_Transaksi = %s""", (tid,))
    return render_template("nota.html", t=t, det=det)


# ------------------------------------------------------------------- stok ---
@app.route("/stok", methods=["GET", "POST"])
def stok():
    if request.method == "POST":
        sid = request.form.get("ID_Stok")
        def isi():
            liter_ = angka(request.form.get("tambah") or 0)
            if liter_ <= 0:
                raise Gagal("Jumlah isi ulang harus lebih dari 0 liter.")
            if not run("UPDATE stok_spbu SET Stok_Tersedia_Liter = Stok_Tersedia_Liter + %s WHERE ID_Stok = %s",
                       (liter_, sid)):
                raise Gagal("Data stok tidak ditemukan.")
            return liter_
        kerjakan(isi, lambda l: f"Stok {sid} ditambah {l:g} liter.")
        return redirect(url_for("stok"))
    data = rows("SELECT * FROM v_status_stok ORDER BY ID_SPBU, Nama_Bensin")
    return render_template("stok.html", data=data)


# ---------------------------------------------------------------- laporan ---
LAPORAN = {
    "F1": ("K1 – Pendapatan tiap SPBU", """
SELECT s.ID_SPBU, s.Nama_SPBU, s.Wilayah_Kabupaten,
       COUNT(DISTINCT t.ID_Transaksi) AS Jumlah_Transaksi,
       COALESCE(SUM(d.Qty_Liter), 0)  AS Total_Liter,
       COALESCE(SUM(d.Subtotal), 0)   AS Total_Pendapatan
  FROM spbu s
  LEFT JOIN transaksi t        ON t.ID_SPBU      = s.ID_SPBU
  LEFT JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 GROUP BY s.ID_SPBU, s.Nama_SPBU, s.Wilayah_Kabupaten
 ORDER BY Total_Pendapatan DESC"""),
    "F2": ("K2 – Penjualan per jenis bensin", """
SELECT b.Nama_Bensin, COUNT(d.ID_Transaksi) AS Jumlah_Pengisian,
       SUM(d.Qty_Liter) AS Total_Liter, SUM(d.Subtotal) AS Total_Pendapatan,
       ROUND(100 * SUM(d.Qty_Liter) / (SELECT SUM(Qty_Liter) FROM detail_transaksi), 1) AS Persen_Liter
  FROM bensin b
  JOIN detail_transaksi d ON d.ID_Bensin = b.ID_Bensin
 GROUP BY b.ID_Bensin, b.Nama_Bensin
 ORDER BY Total_Liter DESC"""),
    "F3": ("K3 – Kendaraan dengan pemakaian kuota ≥ 75% pada tanggal tertentu", """
SELECT d.No_Plat, k.Jenis_Kendaraan, b.Nama_Bensin,
       SUM(d.Qty_Liter) AS Liter_Hari_Itu, b.Kuota_Harian_Maks_Liter AS Kuota,
       b.Kuota_Harian_Maks_Liter - SUM(d.Qty_Liter) AS Sisa_Kuota,
       ROUND(100 * SUM(d.Qty_Liter) / b.Kuota_Harian_Maks_Liter) AS Persen_Terpakai
  FROM detail_transaksi d
  JOIN transaksi t ON t.ID_Transaksi = d.ID_Transaksi
  JOIN kendaraan k ON k.No_Plat      = d.No_Plat
  JOIN bensin b    ON b.ID_Bensin    = d.ID_Bensin
 WHERE DATE(t.Tgl_Transaksi) = %s
 GROUP BY d.No_Plat, k.Jenis_Kendaraan, b.ID_Bensin, b.Nama_Bensin, b.Kuota_Harian_Maks_Liter
HAVING Persen_Terpakai >= 75
 ORDER BY Persen_Terpakai DESC"""),
    "F4": ("K4 – Stok Menipis / Kritis", """
SELECT ID_SPBU, Nama_SPBU, Nama_Bensin, Stok_Tersedia_Liter, Status_Stok
  FROM v_status_stok
 WHERE Stok_Tersedia_Liter < 1000
 ORDER BY Stok_Tersedia_Liter"""),
    "F5": ("K5 – 3 pelanggan dengan pembelian terbesar", """
SELECT p.ID_Pelanggan, p.Nama_Lengkap, p.Alamat_Kabupaten,
       COUNT(DISTINCT t.ID_Transaksi) AS Jumlah_Transaksi,
       SUM(d.Qty_Liter) AS Total_Liter, SUM(d.Subtotal) AS Total_Belanja
  FROM pelanggan p
  JOIN transaksi t        ON t.ID_Pelanggan = p.ID_Pelanggan
  JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 GROUP BY p.ID_Pelanggan, p.Nama_Lengkap, p.Alamat_Kabupaten
 ORDER BY Total_Belanja DESC
 LIMIT 3"""),
    "F6": ("K6 – Kinerja staff", """
SELECT st.ID_Staff, st.Nama_Staff,
       COUNT(t.ID_Transaksi) AS Jumlah_Transaksi,
       COALESCE(SUM(t.Total_Harga), 0) AS Total_Nilai,
       COALESCE(SUM(t.ID_Status = 'STS-1'), 0) AS Masih_Process
  FROM staff st
  LEFT JOIN transaksi t ON t.ID_Staff = st.ID_Staff
 GROUP BY st.ID_Staff, st.Nama_Staff
 ORDER BY Total_Nilai DESC"""),
    "F7": ("K7 – Transaksi yang masih Process", """
SELECT t.No_Nota, t.Tgl_Transaksi, p.Nama_Lengkap, s.Nama_SPBU,
       st.Nama_Staff AS Dicatat_Oleh, t.Total_Harga
  FROM transaksi t
  JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
  JOIN spbu s      ON s.ID_SPBU      = t.ID_SPBU
  JOIN staff st    ON st.ID_Staff    = t.Create_by
 WHERE t.ID_Status = 'STS-1'
 ORDER BY t.Create_dt"""),
    "F8": ("K8 – Riwayat harga bensin", """
SELECT b.Nama_Bensin, h.Tgl_Berlaku, h.Harga_Per_Liter,
       LAG(h.Harga_Per_Liter) OVER w AS Harga_Sebelumnya,
       ROUND(100 * (h.Harga_Per_Liter - LAG(h.Harga_Per_Liter) OVER w)
                 / LAG(h.Harga_Per_Liter) OVER w, 2) AS Persen_Perubahan
  FROM harga_bensin h
  JOIN bensin b ON b.ID_Bensin = h.ID_Bensin
WINDOW w AS (PARTITION BY h.ID_Bensin ORDER BY h.Tgl_Berlaku)
 ORDER BY b.Nama_Bensin, h.Tgl_Berlaku"""),
}
KOLOM_RUPIAH = {"Total_Pendapatan", "Total_Belanja", "Total_Nilai", "Total_Harga", "Harga_Per_Liter"}


@app.route("/laporan")
def laporan():
    pilih = request.args.get("q", "F1")
    if pilih not in LAPORAN:
        pilih = "F1"
    tgl = request.args.get("tgl", "2026-10-27")
    judul, sql = LAPORAN[pilih]
    try:
        data = rows(sql, (tgl,) if pilih == "F3" else ())
    except pymysql.MySQLError as e:
        flash(pesan_error(e), "err")
        data = []
    return render_template("laporan.html", laporan=LAPORAN, pilih=pilih, judul=judul, sql=sql.strip(),
                           data=data, tgl=tgl, kolom_rupiah=KOLOM_RUPIAH)


if __name__ == "__main__":
    print("SmartBBM berjalan di http://localhost:5000  (tekan Ctrl+C untuk berhenti)")
    app.run(host="127.0.0.1", port=5000, debug=True)
