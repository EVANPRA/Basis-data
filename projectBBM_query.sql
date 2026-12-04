-- =====================================================================
--  TAHAP 5 - IMPLEMENTASI SQL : SmartBBM
--  Jalankan SETELAH projectBBM_database.sql.
--
--  Isi:
--   A. SELECT, WHERE, ORDER BY, DISTINCT
--   B. INSERT, UPDATE, DELETE (data percobaan, dihapus lagi di akhir)
--   C. COUNT, SUM, AVG, MIN, MAX
--   D. GROUP BY dan HAVING
--   E. INNER JOIN dan LEFT OUTER JOIN
--   F. Query analitis (menjawab kebutuhan informasi K1 - K8)
--
--  Cara pakai di HeidiSQL:
--   - Semua query : F9
--   - Satu query  : letakkan kursor di query itu, tekan Ctrl+Shift+F9
--   Bagian B membersihkan datanya sendiri, jadi file ini aman dijalankan
--   berulang kali.
--
--  KEBUTUHAN INFORMASI (tambahkan juga ke Laporan I):
--   K1. Berapa total liter dan pendapatan tiap SPBU?
--   K2. Jenis bensin apa yang paling laku dan berapa porsinya?
--   K3. Kendaraan mana yang sudah mendekati / mencapai kuota harian?
--   K4. SPBU dan jenis bensin mana yang stoknya Menipis atau Kritis?
--   K5. Siapa pelanggan dengan total pembelian terbesar?
--   K6. Bagaimana kinerja tiap staff (jumlah & nilai transaksi)?
--   K7. Transaksi mana yang masih berstatus Process?
--   K8. Bagaimana riwayat perubahan harga tiap jenis bensin?
-- =====================================================================

USE smartbbm;

-- =====================================================================
-- A. SELECT, WHERE, ORDER BY, DISTINCT
-- =====================================================================

-- A1. Kendaraan jenis Mobil, diurutkan dari kapasitas mesin terbesar.
SELECT No_Plat, Jenis_Kendaraan, Kapasitas_CC, ID_Pelanggan
  FROM kendaraan
 WHERE Jenis_Kendaraan = 'Mobil'
 ORDER BY Kapasitas_CC DESC;

-- A2. Detail pembelian di atas 10 liter, dari subtotal terbesar.
SELECT ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter, Harga_Satuan, Subtotal
  FROM detail_transaksi
 WHERE Qty_Liter > 10
 ORDER BY Subtotal DESC;

-- A3. Transaksi antara pukul 08:00 dan 09:00 pada 27 Oktober 2026.
SELECT ID_Transaksi, No_Nota, Tgl_Transaksi, Total_Harga
  FROM transaksi
 WHERE Tgl_Transaksi BETWEEN '2026-10-27 08:00:00' AND '2026-10-27 09:00:00'
 ORDER BY Tgl_Transaksi;

-- A4. DISTINCT: kabupaten asal pelanggan (tanpa pengulangan).
SELECT DISTINCT Alamat_Kabupaten
  FROM pelanggan
 ORDER BY Alamat_Kabupaten;

-- A5. DISTINCT: SPBU mana saja yang pernah melayani transaksi.
SELECT DISTINCT ID_SPBU
  FROM transaksi
 ORDER BY ID_SPBU;

-- =====================================================================
-- B. INSERT, UPDATE, DELETE
--    Memakai data percobaan (pelanggan P99 dan nota NTA-TEST-001) yang
--    dihapus lagi di akhir bagian ini, sehingga data contoh tidak berubah.
-- =====================================================================

-- B1. INSERT pelanggan baru.
INSERT INTO pelanggan (ID_Pelanggan, NIK, Nama_Lengkap, No_Telepon, Alamat_Kabupaten)
VALUES ('P99', '5171019999990099', 'Pelanggan Percobaan', '081200000099', 'Denpasar');

SELECT * FROM pelanggan WHERE ID_Pelanggan = 'P99';

-- B2. UPDATE nomor telepon dan kabupaten pelanggan.
UPDATE pelanggan
   SET No_Telepon = '081299999999', Alamat_Kabupaten = 'Badung'
 WHERE ID_Pelanggan = 'P99';

SELECT * FROM pelanggan WHERE ID_Pelanggan = 'P99';

-- B3. DELETE pelanggan yang belum punya kendaraan maupun transaksi.
DELETE FROM pelanggan WHERE ID_Pelanggan = 'P99';

SELECT COUNT(*) AS Sisa_P99 FROM pelanggan WHERE ID_Pelanggan = 'P99';

-- B4. INSERT transaksi baru beserta detailnya.
--     Harga_Satuan, Subtotal, Total_Harga, dan pengurangan stok
--     dikerjakan otomatis oleh trigger.
INSERT INTO transaksi (Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff,
                       ID_Status, Create_dt, Create_by)
VALUES ('2026-11-02 08:00:00', 'NTA-TEST-001', 'P2', 'SPBU-51802', 'S2',
        'STS-1', '2026-11-02 08:01:00', 'S2');
SET @id_test = LAST_INSERT_ID();

INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@id_test, 'DK 5678 CD', 'B1', 10);

SELECT t.No_Nota, d.Qty_Liter, d.Harga_Satuan, d.Subtotal, t.Total_Harga,
       s.Stok_Tersedia_Liter AS Stok_Pertalite_Renon
  FROM transaksi t
  JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
  JOIN stok_spbu s ON s.ID_SPBU = t.ID_SPBU AND s.ID_Bensin = d.ID_Bensin
 WHERE t.ID_Transaksi = @id_test;

-- B5. UPDATE jumlah liter lalu selesaikan transaksi (status Finished + audit).
UPDATE detail_transaksi
   SET Qty_Liter = 12
 WHERE ID_Transaksi = @id_test AND No_Plat = 'DK 5678 CD' AND ID_Bensin = 'B1';

UPDATE transaksi
   SET ID_Status = 'STS-2', Upd_dt = '2026-11-02 08:03:00', Upd_by = 'S2'
 WHERE ID_Transaksi = @id_test;

SELECT t.No_Nota, ss.Nama_Status, d.Qty_Liter, d.Subtotal, t.Total_Harga,
       t.Upd_dt, t.Upd_by
  FROM transaksi t
  JOIN `status` ss        ON ss.ID_Status    = t.ID_Status
  JOIN detail_transaksi d ON d.ID_Transaksi  = t.ID_Transaksi
 WHERE t.ID_Transaksi = @id_test;

-- B6. DELETE transaksi percobaan. Detail dihapus dulu (FK RESTRICT),
--     trigger mengembalikan stok yang tadi terpakai.
DELETE FROM detail_transaksi WHERE ID_Transaksi = @id_test;
DELETE FROM transaksi        WHERE ID_Transaksi = @id_test;

SELECT COUNT(*) AS Sisa_Nota_Test,
       (SELECT Stok_Tersedia_Liter FROM stok_spbu WHERE ID_Stok = 'STK-3') AS Stok_Pertalite_Renon
  FROM transaksi
 WHERE No_Nota = 'NTA-TEST-001';

-- =====================================================================
-- C. COUNT, SUM, AVG, MIN, MAX
-- =====================================================================

-- C1. Ringkasan seluruh transaksi.
SELECT COUNT(*)                 AS Jumlah_Transaksi,
       SUM(Total_Harga)         AS Total_Pendapatan,
       ROUND(AVG(Total_Harga))  AS Rata_Rata_Transaksi,
       MIN(Total_Harga)         AS Transaksi_Terkecil,
       MAX(Total_Harga)         AS Transaksi_Terbesar
  FROM transaksi;

-- C2. Ringkasan pengisian per baris detail (liter).
SELECT COUNT(*)                  AS Jumlah_Pengisian,
       SUM(Qty_Liter)            AS Total_Liter,
       ROUND(AVG(Qty_Liter), 2)  AS Rata_Rata_Liter,
       MIN(Qty_Liter)            AS Liter_Terkecil,
       MAX(Qty_Liter)            AS Liter_Terbesar
  FROM detail_transaksi;

-- =====================================================================
-- D. GROUP BY dan HAVING
-- =====================================================================

-- D1. Jumlah kendaraan tiap pelanggan.
SELECT ID_Pelanggan, COUNT(*) AS Jumlah_Kendaraan
  FROM kendaraan
 GROUP BY ID_Pelanggan
 ORDER BY Jumlah_Kendaraan DESC, ID_Pelanggan;

-- D2. HAVING: transaksi yang mengisi lebih dari satu kendaraan sekaligus.
SELECT ID_Transaksi,
       COUNT(DISTINCT No_Plat) AS Jumlah_Kendaraan,
       SUM(Subtotal)           AS Total
  FROM detail_transaksi
 GROUP BY ID_Transaksi
HAVING COUNT(DISTINCT No_Plat) > 1;

-- D3. HAVING: pelanggan dengan total belanja di atas Rp 100.000.
SELECT ID_Pelanggan,
       COUNT(*)         AS Jumlah_Transaksi,
       SUM(Total_Harga) AS Total_Belanja
  FROM transaksi
 GROUP BY ID_Pelanggan
HAVING SUM(Total_Harga) > 100000
 ORDER BY Total_Belanja DESC;

-- =====================================================================
-- E. JOIN
-- =====================================================================

-- E1. INNER JOIN: daftar transaksi dengan nama pelanggan, SPBU, staff, status.
SELECT t.No_Nota, t.Tgl_Transaksi, p.Nama_Lengkap, s.Nama_SPBU,
       st.Nama_Staff, ss.Nama_Status, t.Total_Harga
  FROM transaksi t
 INNER JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
 INNER JOIN spbu s      ON s.ID_SPBU      = t.ID_SPBU
 INNER JOIN staff st    ON st.ID_Staff    = t.ID_Staff
 INNER JOIN `status` ss ON ss.ID_Status   = t.ID_Status
 ORDER BY t.Tgl_Transaksi;

-- E2. INNER JOIN: rincian nota (kendaraan + bensin) untuk tiap transaksi.
SELECT t.No_Nota, d.No_Plat, k.Jenis_Kendaraan, b.Nama_Bensin,
       d.Qty_Liter, d.Harga_Satuan, d.Subtotal
  FROM detail_transaksi d
 INNER JOIN transaksi t ON t.ID_Transaksi = d.ID_Transaksi
 INNER JOIN kendaraan k ON k.No_Plat      = d.No_Plat
 INNER JOIN bensin b    ON b.ID_Bensin    = d.ID_Bensin
 ORDER BY t.No_Nota, d.No_Plat;

-- E3. LEFT OUTER JOIN: semua pelanggan beserta jumlah transaksinya,
--     termasuk pelanggan yang belum pernah bertransaksi (P6).
SELECT p.ID_Pelanggan, p.Nama_Lengkap,
       COUNT(t.ID_Transaksi)         AS Jumlah_Transaksi,
       COALESCE(SUM(t.Total_Harga),0) AS Total_Belanja
  FROM pelanggan p
  LEFT JOIN transaksi t ON t.ID_Pelanggan = p.ID_Pelanggan
 GROUP BY p.ID_Pelanggan, p.Nama_Lengkap
 ORDER BY p.ID_Pelanggan;

-- E4. LEFT OUTER JOIN + IS NULL: staff yang belum pernah melayani transaksi.
SELECT st.ID_Staff, st.Nama_Staff
  FROM staff st
  LEFT JOIN transaksi t ON t.ID_Staff = st.ID_Staff
 WHERE t.ID_Transaksi IS NULL;

-- E5. RIGHT OUTER JOIN: semua jenis bensin dan jumlah baris penjualannya.
SELECT b.Nama_Bensin, COUNT(d.ID_Transaksi) AS Jumlah_Penjualan
  FROM detail_transaksi d
 RIGHT JOIN bensin b ON b.ID_Bensin = d.ID_Bensin
 GROUP BY b.ID_Bensin, b.Nama_Bensin
 ORDER BY b.ID_Bensin;

-- =====================================================================
-- F. QUERY ANALITIS
-- =====================================================================

-- F1. (K1) Total liter dan pendapatan tiap SPBU, peringkat dari terbesar.
--     SPBU yang belum ada transaksi tetap tampil dengan nilai 0.
SELECT s.ID_SPBU, s.Nama_SPBU, s.Wilayah_Kabupaten,
       COUNT(DISTINCT t.ID_Transaksi)   AS Jumlah_Transaksi,
       COALESCE(SUM(d.Qty_Liter), 0)    AS Total_Liter,
       COALESCE(SUM(d.Subtotal), 0)     AS Total_Pendapatan
  FROM spbu s
  LEFT JOIN transaksi t        ON t.ID_SPBU      = s.ID_SPBU
  LEFT JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 GROUP BY s.ID_SPBU, s.Nama_SPBU, s.Wilayah_Kabupaten
 ORDER BY Total_Pendapatan DESC;

-- F2. (K2) Penjualan per jenis bensin beserta persentase dari total liter.
SELECT b.Nama_Bensin,
       COUNT(d.ID_Transaksi)  AS Jumlah_Pengisian,
       SUM(d.Qty_Liter)       AS Total_Liter,
       SUM(d.Subtotal)        AS Total_Pendapatan,
       ROUND(100 * SUM(d.Qty_Liter) /
             (SELECT SUM(Qty_Liter) FROM detail_transaksi), 1) AS Persen_Liter
  FROM bensin b
 INNER JOIN detail_transaksi d ON d.ID_Bensin = b.ID_Bensin
 GROUP BY b.ID_Bensin, b.Nama_Bensin
 ORDER BY Total_Liter DESC;

-- F3. (K3) Pemakaian kuota harian per kendaraan per jenis bensin pada
--     tanggal tertentu. Ganti tanggal sesuai kebutuhan.
SELECT d.No_Plat, k.Jenis_Kendaraan, b.Nama_Bensin,
       SUM(d.Qty_Liter)                              AS Liter_Hari_Ini,
       b.Kuota_Harian_Maks_Liter                     AS Kuota,
       b.Kuota_Harian_Maks_Liter - SUM(d.Qty_Liter)  AS Sisa_Kuota,
       ROUND(100 * SUM(d.Qty_Liter) / b.Kuota_Harian_Maks_Liter) AS Persen_Terpakai
  FROM detail_transaksi d
  JOIN transaksi t ON t.ID_Transaksi = d.ID_Transaksi
  JOIN kendaraan k ON k.No_Plat      = d.No_Plat
  JOIN bensin b    ON b.ID_Bensin    = d.ID_Bensin
 WHERE DATE(t.Tgl_Transaksi) = '2026-10-27'
 GROUP BY d.No_Plat, k.Jenis_Kendaraan, b.ID_Bensin, b.Nama_Bensin,
          b.Kuota_Harian_Maks_Liter
HAVING Persen_Terpakai >= 75
 ORDER BY Persen_Terpakai DESC;

-- F4. (K4) Stok yang perlu segera diisi ulang (Menipis / Kritis, yaitu
--     di bawah 1000 L), dari stok paling sedikit (Kritis di atas).
SELECT ID_SPBU, Nama_SPBU, Nama_Bensin, Stok_Tersedia_Liter, Status_Stok
  FROM v_status_stok
 WHERE Stok_Tersedia_Liter < 1000
 ORDER BY Stok_Tersedia_Liter;

-- F5. (K5) 3 pelanggan dengan total pembelian terbesar.
SELECT p.ID_Pelanggan, p.Nama_Lengkap, p.Alamat_Kabupaten,
       COUNT(DISTINCT t.ID_Transaksi) AS Jumlah_Transaksi,
       SUM(d.Qty_Liter)               AS Total_Liter,
       SUM(d.Subtotal)                AS Total_Belanja
  FROM pelanggan p
  JOIN transaksi t        ON t.ID_Pelanggan = p.ID_Pelanggan
  JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 GROUP BY p.ID_Pelanggan, p.Nama_Lengkap, p.Alamat_Kabupaten
 ORDER BY Total_Belanja DESC
 LIMIT 3;

-- F6. (K6) Kinerja staff: jumlah transaksi, nilai yang dilayani, dan
--     transaksi yang masih Process. Staff tanpa transaksi tetap tampil.
SELECT st.ID_Staff, st.Nama_Staff,
       COUNT(t.ID_Transaksi)                        AS Jumlah_Transaksi,
       COALESCE(SUM(t.Total_Harga), 0)              AS Total_Nilai,
       COALESCE(SUM(t.ID_Status = 'STS-1'), 0)      AS Masih_Process
  FROM staff st
  LEFT JOIN transaksi t ON t.ID_Staff = st.ID_Staff
 GROUP BY st.ID_Staff, st.Nama_Staff
 ORDER BY Total_Nilai DESC;

-- F7. (K7) Transaksi yang masih berstatus Process beserta lamanya sejak
--     dibuat (menit) dan siapa yang mencatat.
SELECT t.No_Nota, t.Tgl_Transaksi, p.Nama_Lengkap, s.Nama_SPBU,
       st.Nama_Staff AS Dicatat_Oleh, t.Total_Harga,
       TIMESTAMPDIFF(MINUTE, t.Create_dt, NOW()) AS Menit_Sejak_Dibuat
  FROM transaksi t
  JOIN pelanggan p ON p.ID_Pelanggan = t.ID_Pelanggan
  JOIN spbu s      ON s.ID_SPBU      = t.ID_SPBU
  JOIN staff st    ON st.ID_Staff    = t.Create_by
  JOIN `status` ss ON ss.ID_Status   = t.ID_Status
 WHERE ss.Nama_Status = 'Process'
 ORDER BY t.Create_dt;

-- F8. (K8) Riwayat harga tiap bensin dan persentase kenaikannya dari
--     harga sebelumnya (window function LAG, MySQL 8).
SELECT b.Nama_Bensin, h.Tgl_Berlaku, h.Harga_Per_Liter,
       LAG(h.Harga_Per_Liter) OVER w                         AS Harga_Sebelumnya,
       ROUND(100 * (h.Harga_Per_Liter - LAG(h.Harga_Per_Liter) OVER w)
                 / LAG(h.Harga_Per_Liter) OVER w, 2)          AS Persen_Perubahan
  FROM harga_bensin h
  JOIN bensin b ON b.ID_Bensin = h.ID_Bensin
WINDOW w AS (PARTITION BY h.ID_Bensin ORDER BY h.Tgl_Berlaku)
 ORDER BY b.Nama_Bensin, h.Tgl_Berlaku;

-- F9. (tambahan) Rata-rata liter per pengisian: Mobil vs Motor per bensin.
SELECT k.Jenis_Kendaraan, b.Nama_Bensin,
       COUNT(*)                  AS Jumlah_Pengisian,
       ROUND(AVG(d.Qty_Liter),2) AS Rata_Rata_Liter
  FROM detail_transaksi d
  JOIN kendaraan k ON k.No_Plat   = d.No_Plat
  JOIN bensin b    ON b.ID_Bensin = d.ID_Bensin
 GROUP BY k.Jenis_Kendaraan, b.Nama_Bensin
 ORDER BY k.Jenis_Kendaraan, b.Nama_Bensin;
