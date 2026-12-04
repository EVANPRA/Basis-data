-- =====================================================================
--  TAHAP 7 - PENGUJIAN : SmartBBM
--  Jalankan SETELAH projectBBM_database.sql.
--
--  Cara pakai di HeidiSQL: jalankan SATU uji per kali
--  (blok teksnya, tekan Ctrl+F9), lalu screenshot hasil / pesan error.
--  Uji yang "diharapkan ditolak" memang harus memunculkan error.
--  Jalankan U00 dulu (persiapan) dan U99 terakhir (pembersihan).
-- =====================================================================

USE smartbbm;

-- U00. PERSIAPAN: dua transaksi uji tanpa detail.
--      NTA-UJI-001 : P5 di SPBU Kediri pada 27-10-2026
--      NTA-UJI-002 : P1 di SPBU Sunset Road pada 01-06-2026 (belum ada harga)
--      (sisa uji sebelumnya dihapus dulu agar file aman dijalankan ulang)
DELETE FROM transaksi WHERE No_Nota LIKE 'NTA-UJI-%';
INSERT INTO transaksi (Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff, Create_dt, Create_by)
VALUES ('2026-10-27 11:00:00', 'NTA-UJI-001', 'P5', 'SPBU-51803', 'S1', '2026-10-27 11:00:00', 'S1'),
       ('2026-06-01 08:00:00', 'NTA-UJI-002', 'P1', 'SPBU-51801', 'S1', '2026-06-01 08:00:00', 'S1');
SET @uji1 = (SELECT ID_Transaksi FROM transaksi WHERE No_Nota = 'NTA-UJI-001');
SET @uji2 = (SELECT ID_Transaksi FROM transaksi WHERE No_Nota = 'NTA-UJI-002');

-- ---------------------------------------------------------------------
-- PRIMARY KEY dan UNIQUE
-- ---------------------------------------------------------------------

-- U01. Duplicate PK: ID_Pelanggan P1 sudah ada  -> DITOLAK (1062)
INSERT INTO pelanggan VALUES ('P1', '5103011205900099', 'Uji Duplikat', NULL, 'Badung');

-- U02. Duplicate UNIQUE: NIK sudah dipakai P1    -> DITOLAK (1062)
INSERT INTO pelanggan VALUES ('P7', '5103011205900001', 'Uji NIK Ganda', NULL, 'Badung');

-- U03. Duplicate UNIQUE: No_Nota sudah ada       -> DITOLAK (1062)
INSERT INTO transaksi (Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff, Create_by)
VALUES ('2026-10-27 12:00:00', 'NTA-261027-001', 'P1', 'SPBU-51801', 'S1', 'S1');

-- ---------------------------------------------------------------------
-- FOREIGN KEY
-- ---------------------------------------------------------------------

-- U04. Invalid FK: pelanggan P99 tidak ada        -> DITOLAK (1452)
INSERT INTO kendaraan VALUES ('DK 9999 ZZ', 'Motor', 125, 'P99');

-- U05. Hapus induk yang masih dipakai: transaksi 1 punya detail -> DITOLAK (1451)
DELETE FROM transaksi WHERE ID_Transaksi = 1;

-- ---------------------------------------------------------------------
-- CHECK dan ENUM
-- ---------------------------------------------------------------------

-- U06. NIK bukan 16 digit                         -> DITOLAK (3819)
INSERT INTO pelanggan VALUES ('P7', '12345', 'Uji NIK Pendek', NULL, 'Badung');

-- U07. Jenis_Kendaraan di luar ENUM (Truk)        -> DITOLAK (1265)
INSERT INTO kendaraan VALUES ('DK 9999 ZZ', 'Truk', 4000, 'P1');

-- U08. Qty_Liter negatif                          -> DITOLAK (3819)
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji1, 'DK 7890 IJ', 'B1', -2);

-- ---------------------------------------------------------------------
-- TRIGGER (aturan bisnis)
-- ---------------------------------------------------------------------

-- U09. Kuota harian: DK 7890 IJ sudah 20 L Pertalite hari itu -> DITOLAK
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji1, 'DK 7890 IJ', 'B1', 1);

-- U10. Kendaraan bukan milik pelanggan (DK 1234 AB milik P1) -> DITOLAK
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji1, 'DK 1234 AB', 'B1', 5);

-- U11. SPBU Kediri tidak menjual Pertamax         -> DITOLAK
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji1, 'DK 7890 IJ', 'B3', 5);

-- U12. Belum ada harga berlaku pada 01-06-2026    -> DITOLAK
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji2, 'DK 1234 AB', 'B1', 5);

-- U13. ID_Transaksi tidak ada                     -> DITOLAK
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (9999, 'DK 1234 AB', 'B1', 5);

-- U14. Audit: Upd_dt diisi tanpa Upd_by           -> DITOLAK
UPDATE transaksi SET Upd_dt = '2026-10-27 12:00:00' WHERE ID_Transaksi = 5;

-- U15. Input valid: P2 mengisi 10 L Pertalite di transaksi baru -> BERHASIL
--      (harga, subtotal, total terisi otomatis dan stok berkurang)
INSERT INTO transaksi (Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff, Create_dt, Create_by)
VALUES ('2026-11-02 08:00:00', 'NTA-UJI-003', 'P2', 'SPBU-51802', 'S2', '2026-11-02 08:00:00', 'S2');
SET @uji3 = LAST_INSERT_ID();
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter)
VALUES (@uji3, 'DK 5678 CD', 'B1', 10);
SELECT t.No_Nota, d.Harga_Satuan, d.Subtotal, t.Total_Harga,
       (SELECT Stok_Tersedia_Liter FROM stok_spbu WHERE ID_Stok = 'STK-3') AS Stok_STK3
  FROM transaksi t JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 WHERE t.ID_Transaksi = @uji3;

-- U16. Update valid: liter diubah jadi 15         -> BERHASIL (total & stok ikut berubah)
UPDATE detail_transaksi SET Qty_Liter = 15 WHERE ID_Transaksi = @uji3;
SELECT d.Qty_Liter, d.Subtotal, t.Total_Harga,
       (SELECT Stok_Tersedia_Liter FROM stok_spbu WHERE ID_Stok = 'STK-3') AS Stok_STK3
  FROM transaksi t JOIN detail_transaksi d ON d.ID_Transaksi = t.ID_Transaksi
 WHERE t.ID_Transaksi = @uji3;

-- U17. Delete valid: detail lalu header dihapus   -> BERHASIL (stok kembali 4496)
DELETE FROM detail_transaksi WHERE ID_Transaksi = @uji3;
DELETE FROM transaksi        WHERE ID_Transaksi = @uji3;
SELECT Stok_Tersedia_Liter AS Stok_STK3 FROM stok_spbu WHERE ID_Stok = 'STK-3';

-- U99. PEMBERSIHAN: hapus transaksi uji
DELETE FROM transaksi WHERE No_Nota IN ('NTA-UJI-001', 'NTA-UJI-002', 'NTA-UJI-003');
SELECT COUNT(*) AS Sisa_Transaksi_Uji FROM transaksi WHERE No_Nota LIKE 'NTA-UJI-%';
