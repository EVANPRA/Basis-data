-- =====================================================================
--  PROJECT DATABASE : SmartBBM
--  Pencatatan Transaksi Pembelian BBM di SPBU
--  DBMS             : MySQL 8.0.16+ (juga jalan di MariaDB 10.4+ / XAMPP)
--  Anggota          : Kadek Ogi Dwipayana (2515101092)
--                     I Kadek Evan Pradiptha (2515101080)
--
--  Script ini dapat dijalankan ulang: database lama di-DROP lalu dibuat
--  kembali dari awal. Cara menjalankan:
--     mysql -u root -p < project_database.sql
--  atau buka di MySQL Workbench / phpMyAdmin lalu Execute All.
--
--  Isi:
--   1. CREATE DATABASE
--   2. CREATE TABLE (10 tabel, sesuai 3NF & kamus data Laporan I)
--   3. TRIGGER (aturan bisnis R5-R8, R10 yang tidak bisa dengan CHECK)
--   4. VIEW (status stok & rincian nota)
--   5. INSERT data contoh
--   6. Query verifikasi singkat
-- =====================================================================

DROP DATABASE IF EXISTS smartbbm;
CREATE DATABASE smartbbm
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_general_ci;
USE smartbbm;

-- =====================================================================
-- 2. CREATE TABLE
--    Urutan: tabel induk dulu, baru tabel anak (yang punya FK).
-- =====================================================================

-- ---------------------------------------------------------------------
-- STAFF : petugas operator yang melayani & mencatat transaksi
-- ---------------------------------------------------------------------
CREATE TABLE staff (
    ID_Staff    VARCHAR(5)   NOT NULL,
    Nama_Staff  VARCHAR(100) NOT NULL,
    CONSTRAINT pk_staff PRIMARY KEY (ID_Staff),
    CONSTRAINT ck_staff_nama CHECK (CHAR_LENGTH(TRIM(Nama_Staff)) > 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- PELANGGAN : pelanggan terdaftar (R2: NIK unik, R12: nama tidak unik)
-- ---------------------------------------------------------------------
CREATE TABLE pelanggan (
    ID_Pelanggan     VARCHAR(5)   NOT NULL,
    NIK              CHAR(16)     NOT NULL,
    Nama_Lengkap     VARCHAR(100) NOT NULL,
    No_Telepon       VARCHAR(15)  NULL,
    Alamat_Kabupaten VARCHAR(50)  NOT NULL,
    CONSTRAINT pk_pelanggan PRIMARY KEY (ID_Pelanggan),
    CONSTRAINT uq_pelanggan_nik UNIQUE (NIK),
    CONSTRAINT ck_pelanggan_nik  CHECK (NIK REGEXP '^[0-9]{16}$'),
    CONSTRAINT ck_pelanggan_telp CHECK (No_Telepon IS NULL OR No_Telepon REGEXP '^0[0-9]{9,14}$'),
    CONSTRAINT ck_pelanggan_nama CHECK (CHAR_LENGTH(TRIM(Nama_Lengkap)) > 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- KENDARAAN : dimiliki tepat satu pelanggan, dibedakan No_Plat (R3)
-- ---------------------------------------------------------------------
CREATE TABLE kendaraan (
    No_Plat         VARCHAR(12)             NOT NULL,
    Jenis_Kendaraan ENUM('Mobil','Motor')   NOT NULL,
    Kapasitas_CC    INT                     NOT NULL,
    ID_Pelanggan    VARCHAR(5)              NOT NULL,
    CONSTRAINT pk_kendaraan PRIMARY KEY (No_Plat),
    CONSTRAINT fk_kendaraan_pelanggan FOREIGN KEY (ID_Pelanggan)
        REFERENCES pelanggan (ID_Pelanggan)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_kendaraan_cc CHECK (Kapasitas_CC > 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- SPBU : lokasi terjadinya transaksi
-- ---------------------------------------------------------------------
CREATE TABLE spbu (
    ID_SPBU           VARCHAR(12)  NOT NULL,
    Nama_SPBU         VARCHAR(100) NOT NULL,
    Wilayah_Kabupaten VARCHAR(50)  NOT NULL,
    Alamat_Lengkap    VARCHAR(200) NOT NULL,
    CONSTRAINT pk_spbu PRIMARY KEY (ID_SPBU)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- BENSIN : jenis BBM + kuota harian per kendaraan (R6)
-- ---------------------------------------------------------------------
CREATE TABLE bensin (
    ID_Bensin               VARCHAR(5)  NOT NULL,
    Nama_Bensin             VARCHAR(50) NOT NULL,
    Kuota_Harian_Maks_Liter INT         NOT NULL,
    CONSTRAINT pk_bensin PRIMARY KEY (ID_Bensin),
    CONSTRAINT uq_bensin_nama UNIQUE (Nama_Bensin),
    CONSTRAINT ck_bensin_kuota CHECK (Kuota_Harian_Maks_Liter > 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- HARGA_BENSIN : riwayat harga per liter menurut tanggal berlaku (R7)
-- ---------------------------------------------------------------------
CREATE TABLE harga_bensin (
    ID_Bensin       VARCHAR(5)    NOT NULL,
    Tgl_Berlaku     DATE          NOT NULL,
    Harga_Per_Liter DECIMAL(10,0) NOT NULL,
    CONSTRAINT pk_harga_bensin PRIMARY KEY (ID_Bensin, Tgl_Berlaku),
    CONSTRAINT fk_harga_bensin FOREIGN KEY (ID_Bensin)
        REFERENCES bensin (ID_Bensin)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_harga_nonneg CHECK (Harga_Per_Liter >= 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- STOK_SPBU : tabel associative SPBU <-> BENSIN (M:N), R10
--   Satu pasangan SPBU + bensin hanya boleh satu baris (UNIQUE).
--   Stok bertipe DECIMAL karena dikurangi Qty_Liter yang desimal.
-- ---------------------------------------------------------------------
CREATE TABLE stok_spbu (
    ID_Stok             VARCHAR(8)    NOT NULL,
    ID_SPBU             VARCHAR(12)   NOT NULL,
    ID_Bensin           VARCHAR(5)    NOT NULL,
    Stok_Tersedia_Liter DECIMAL(10,2) NOT NULL DEFAULT 0,
    CONSTRAINT pk_stok_spbu PRIMARY KEY (ID_Stok),
    CONSTRAINT uq_stok_spbu_bensin UNIQUE (ID_SPBU, ID_Bensin),
    CONSTRAINT fk_stok_spbu FOREIGN KEY (ID_SPBU)
        REFERENCES spbu (ID_SPBU)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_stok_bensin FOREIGN KEY (ID_Bensin)
        REFERENCES bensin (ID_Bensin)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_stok_nonneg CHECK (Stok_Tersedia_Liter >= 0)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- STATUS : tabel referensi status transaksi (R9)
-- ---------------------------------------------------------------------
CREATE TABLE `status` (
    ID_Status   VARCHAR(8)  NOT NULL,
    Nama_Status VARCHAR(20) NOT NULL,
    CONSTRAINT pk_status PRIMARY KEY (ID_Status),
    CONSTRAINT uq_status_nama UNIQUE (Nama_Status)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- TRANSAKSI : header nota (R1, R4, R9, R11)
--   Total_Harga diisi otomatis oleh trigger dari DETAIL_TRANSAKSI (R8).
-- ---------------------------------------------------------------------
CREATE TABLE transaksi (
    ID_Transaksi  INT           NOT NULL AUTO_INCREMENT,
    Tgl_Transaksi DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    No_Nota       VARCHAR(20)   NOT NULL,
    ID_Pelanggan  VARCHAR(5)    NOT NULL,
    ID_SPBU       VARCHAR(12)   NOT NULL,
    ID_Staff      VARCHAR(5)    NOT NULL,
    Total_Harga   DECIMAL(12,0) NOT NULL DEFAULT 0,
    ID_Status     VARCHAR(8)    NOT NULL DEFAULT 'STS-1',
    Create_dt     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    Create_by     VARCHAR(5)    NOT NULL,
    Upd_dt        DATETIME      NULL,
    Upd_by        VARCHAR(5)    NULL,
    CONSTRAINT pk_transaksi PRIMARY KEY (ID_Transaksi),
    CONSTRAINT uq_transaksi_nota UNIQUE (No_Nota),
    CONSTRAINT fk_transaksi_pelanggan FOREIGN KEY (ID_Pelanggan)
        REFERENCES pelanggan (ID_Pelanggan)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transaksi_spbu FOREIGN KEY (ID_SPBU)
        REFERENCES spbu (ID_SPBU)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transaksi_staff FOREIGN KEY (ID_Staff)
        REFERENCES staff (ID_Staff)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transaksi_status FOREIGN KEY (ID_Status)
        REFERENCES `status` (ID_Status)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transaksi_create_by FOREIGN KEY (Create_by)
        REFERENCES staff (ID_Staff)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_transaksi_upd_by FOREIGN KEY (Upd_by)
        REFERENCES staff (ID_Staff)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_transaksi_total CHECK (Total_Harga >= 0),
    CONSTRAINT ck_transaksi_upd_dt CHECK (Upd_dt IS NULL OR Upd_dt >= Create_dt)
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- DETAIL_TRANSAKSI : rincian per kendaraan per jenis bensin (R5-R8)
--   PK komposit menjamin kombinasi transaksi+kendaraan+bensin tidak
--   berulang. Harga_Satuan & Subtotal diisi otomatis oleh trigger.
--   FK ke TRANSAKSI memakai RESTRICT (bukan CASCADE) karena MySQL tidak
--   menjalankan trigger pada cascade delete, sehingga stok tidak akan
--   dikembalikan. Hapus detail dulu, baru header transaksi.
-- ---------------------------------------------------------------------
CREATE TABLE detail_transaksi (
    ID_Transaksi INT           NOT NULL,
    No_Plat      VARCHAR(12)   NOT NULL,
    ID_Bensin    VARCHAR(5)    NOT NULL,
    Qty_Liter    DECIMAL(6,2)  NOT NULL,
    Harga_Satuan DECIMAL(10,0) NOT NULL DEFAULT 0,
    Subtotal     DECIMAL(12,0) NOT NULL DEFAULT 0,
    CONSTRAINT pk_detail_transaksi PRIMARY KEY (ID_Transaksi, No_Plat, ID_Bensin),
    CONSTRAINT fk_detail_transaksi FOREIGN KEY (ID_Transaksi)
        REFERENCES transaksi (ID_Transaksi)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_detail_kendaraan FOREIGN KEY (No_Plat)
        REFERENCES kendaraan (No_Plat)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_detail_bensin FOREIGN KEY (ID_Bensin)
        REFERENCES bensin (ID_Bensin)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT ck_detail_qty   CHECK (Qty_Liter > 0),
    CONSTRAINT ck_detail_harga CHECK (Harga_Satuan >= 0),
    CONSTRAINT ck_detail_sub   CHECK (Subtotal >= 0)
) ENGINE = InnoDB;

-- Index pendukung query (FK pertama di PK komposit sudah ter-index)
CREATE INDEX idx_transaksi_tgl ON transaksi (Tgl_Transaksi);

-- =====================================================================
-- 3. TRIGGER
--    Aturan bisnis yang melibatkan lebih dari satu tabel tidak bisa
--    ditulis sebagai CHECK, sehingga ditegakkan dengan trigger.
-- =====================================================================
DELIMITER $$

-- ---------------------------------------------------------------------
-- Sebelum detail disimpan:
--   a. kendaraan harus milik pelanggan pada transaksi (R1, R3)
--   b. Harga_Satuan diambil dari HARGA_BENSIN yang berlaku pada tanggal
--      transaksi (snapshot, R7)
--   c. Subtotal = Qty_Liter x Harga_Satuan (R8)
--   d. total liter per kendaraan per bensin per hari <= kuota (R6)
--   e. stok SPBU harus ada dan cukup, lalu dikurangi (R10)
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_detail_bi
BEFORE INSERT ON detail_transaksi
FOR EACH ROW
BEGIN
    DECLARE v_pelanggan_trx VARCHAR(5);
    DECLARE v_pemilik       VARCHAR(5);
    DECLARE v_spbu          VARCHAR(12);
    DECLARE v_tgl           DATETIME;
    DECLARE v_harga         DECIMAL(10,0);
    DECLARE v_kuota         INT;
    DECLARE v_terpakai      DECIMAL(10,2);
    DECLARE v_stok          DECIMAL(10,2);

    SELECT ID_Pelanggan, ID_SPBU, Tgl_Transaksi
      INTO v_pelanggan_trx, v_spbu, v_tgl
      FROM transaksi WHERE ID_Transaksi = NEW.ID_Transaksi;
    -- FK baru dicek MySQL setelah trigger BEFORE, jadi dicek di sini
    -- agar pesan error jelas.
    IF v_tgl IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'ID_Transaksi tidak ditemukan';
    END IF;

    -- a. kepemilikan kendaraan
    SELECT ID_Pelanggan INTO v_pemilik
      FROM kendaraan WHERE No_Plat = NEW.No_Plat;
    IF v_pemilik IS NOT NULL AND v_pelanggan_trx IS NOT NULL
       AND v_pemilik <> v_pelanggan_trx THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Kendaraan bukan milik pelanggan pada transaksi ini';
    END IF;

    -- b. harga berlaku pada tanggal transaksi
    SELECT Harga_Per_Liter INTO v_harga
      FROM harga_bensin
     WHERE ID_Bensin = NEW.ID_Bensin
       AND Tgl_Berlaku <= DATE(v_tgl)
     ORDER BY Tgl_Berlaku DESC
     LIMIT 1;
    IF v_harga IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Belum ada harga berlaku untuk bensin ini pada tanggal transaksi';
    END IF;

    -- c. snapshot harga & subtotal
    SET NEW.Harga_Satuan = v_harga;
    SET NEW.Subtotal     = ROUND(NEW.Qty_Liter * v_harga, 0);

    -- d. kuota harian per kendaraan per jenis bensin
    SELECT Kuota_Harian_Maks_Liter INTO v_kuota
      FROM bensin WHERE ID_Bensin = NEW.ID_Bensin;
    SELECT COALESCE(SUM(d.Qty_Liter), 0) INTO v_terpakai
      FROM detail_transaksi d
      JOIN transaksi t ON t.ID_Transaksi = d.ID_Transaksi
     WHERE d.No_Plat   = NEW.No_Plat
       AND d.ID_Bensin = NEW.ID_Bensin
       AND DATE(t.Tgl_Transaksi) = DATE(v_tgl);
    IF v_terpakai + NEW.Qty_Liter > v_kuota THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Melebihi kuota harian kendaraan untuk jenis bensin ini';
    END IF;

    -- e. stok SPBU
    SELECT Stok_Tersedia_Liter INTO v_stok
      FROM stok_spbu
     WHERE ID_SPBU = v_spbu AND ID_Bensin = NEW.ID_Bensin
       FOR UPDATE;
    IF v_stok IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'SPBU tidak menyediakan jenis bensin ini';
    END IF;
    IF v_stok < NEW.Qty_Liter THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stok bensin di SPBU tidak mencukupi';
    END IF;

    UPDATE stok_spbu
       SET Stok_Tersedia_Liter = Stok_Tersedia_Liter - NEW.Qty_Liter
     WHERE ID_SPBU = v_spbu AND ID_Bensin = NEW.ID_Bensin;
END$$

-- ---------------------------------------------------------------------
-- Sebelum detail diubah: hanya Qty_Liter yang boleh diubah.
-- Kuota dicek ulang (tanpa menghitung baris lama), Subtotal dihitung
-- ulang dengan Harga_Satuan lama (snapshot), stok disesuaikan selisihnya.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_detail_bu
BEFORE UPDATE ON detail_transaksi
FOR EACH ROW
BEGIN
    DECLARE v_spbu     VARCHAR(12);
    DECLARE v_tgl      DATETIME;
    DECLARE v_kuota    INT;
    DECLARE v_terpakai DECIMAL(10,2);
    DECLARE v_stok     DECIMAL(10,2);
    DECLARE v_selisih  DECIMAL(10,2);

    IF NEW.ID_Transaksi <> OLD.ID_Transaksi
       OR NEW.No_Plat   <> OLD.No_Plat
       OR NEW.ID_Bensin <> OLD.ID_Bensin THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Kunci detail tidak boleh diubah; hapus lalu tambah baris baru';
    END IF;

    SET NEW.Harga_Satuan = OLD.Harga_Satuan;
    SET NEW.Subtotal     = ROUND(NEW.Qty_Liter * OLD.Harga_Satuan, 0);

    SELECT ID_SPBU, Tgl_Transaksi INTO v_spbu, v_tgl
      FROM transaksi WHERE ID_Transaksi = NEW.ID_Transaksi;

    SELECT Kuota_Harian_Maks_Liter INTO v_kuota
      FROM bensin WHERE ID_Bensin = NEW.ID_Bensin;
    SELECT COALESCE(SUM(d.Qty_Liter), 0) INTO v_terpakai
      FROM detail_transaksi d
      JOIN transaksi t ON t.ID_Transaksi = d.ID_Transaksi
     WHERE d.No_Plat   = NEW.No_Plat
       AND d.ID_Bensin = NEW.ID_Bensin
       AND DATE(t.Tgl_Transaksi) = DATE(v_tgl)
       AND d.ID_Transaksi <> OLD.ID_Transaksi;
    IF v_terpakai + NEW.Qty_Liter > v_kuota THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Melebihi kuota harian kendaraan untuk jenis bensin ini';
    END IF;

    SET v_selisih = NEW.Qty_Liter - OLD.Qty_Liter;
    SELECT Stok_Tersedia_Liter INTO v_stok
      FROM stok_spbu
     WHERE ID_SPBU = v_spbu AND ID_Bensin = NEW.ID_Bensin
       FOR UPDATE;
    IF v_selisih > 0 AND v_stok < v_selisih THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stok bensin di SPBU tidak mencukupi';
    END IF;

    UPDATE stok_spbu
       SET Stok_Tersedia_Liter = Stok_Tersedia_Liter - v_selisih
     WHERE ID_SPBU = v_spbu AND ID_Bensin = NEW.ID_Bensin;
END$$

-- Setelah detail dihapus: stok dikembalikan ke SPBU
CREATE TRIGGER trg_detail_bd
BEFORE DELETE ON detail_transaksi
FOR EACH ROW
BEGIN
    UPDATE stok_spbu s
      JOIN transaksi t ON t.ID_SPBU = s.ID_SPBU
       SET s.Stok_Tersedia_Liter = s.Stok_Tersedia_Liter + OLD.Qty_Liter
     WHERE t.ID_Transaksi = OLD.ID_Transaksi
       AND s.ID_Bensin    = OLD.ID_Bensin;
END$$

-- Total_Harga transaksi = jumlah seluruh Subtotal detail (R8)
CREATE TRIGGER trg_detail_ai
AFTER INSERT ON detail_transaksi
FOR EACH ROW
BEGIN
    UPDATE transaksi
       SET Total_Harga = (SELECT COALESCE(SUM(Subtotal), 0)
                            FROM detail_transaksi
                           WHERE ID_Transaksi = NEW.ID_Transaksi)
     WHERE ID_Transaksi = NEW.ID_Transaksi;
END$$

CREATE TRIGGER trg_detail_au
AFTER UPDATE ON detail_transaksi
FOR EACH ROW
BEGIN
    UPDATE transaksi
       SET Total_Harga = (SELECT COALESCE(SUM(Subtotal), 0)
                            FROM detail_transaksi
                           WHERE ID_Transaksi = NEW.ID_Transaksi)
     WHERE ID_Transaksi = NEW.ID_Transaksi;
END$$

CREATE TRIGGER trg_detail_ad
AFTER DELETE ON detail_transaksi
FOR EACH ROW
BEGIN
    UPDATE transaksi
       SET Total_Harga = (SELECT COALESCE(SUM(Subtotal), 0)
                            FROM detail_transaksi
                           WHERE ID_Transaksi = OLD.ID_Transaksi)
     WHERE ID_Transaksi = OLD.ID_Transaksi;
END$$

-- Audit (R11): Upd_dt dan Upd_by harus diisi berpasangan
CREATE TRIGGER trg_transaksi_bu
BEFORE UPDATE ON transaksi
FOR EACH ROW
BEGIN
    IF (NEW.Upd_dt IS NULL) <> (NEW.Upd_by IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Upd_dt dan Upd_by harus diisi bersamaan';
    END IF;
END$$

DELIMITER ;

-- =====================================================================
-- 4. VIEW
-- =====================================================================

-- Status stok tidak disimpan, dihitung saat query (R10).
-- Ambang batas: >= 1000 L Aman, 300-999 L Menipis, < 300 L Kritis.
CREATE VIEW v_status_stok AS
SELECT s.ID_Stok,
       s.ID_SPBU,
       p.Nama_SPBU,
       b.Nama_Bensin,
       s.Stok_Tersedia_Liter,
       CASE
           WHEN s.Stok_Tersedia_Liter >= 1000 THEN 'Aman'
           WHEN s.Stok_Tersedia_Liter >= 300  THEN 'Menipis'
           ELSE 'Kritis'
       END AS Status_Stok
  FROM stok_spbu s
  JOIN spbu   p ON p.ID_SPBU   = s.ID_SPBU
  JOIN bensin b ON b.ID_Bensin = s.ID_Bensin;

-- Rincian nota lengkap (dipakai aplikasi untuk menampilkan transaksi)
CREATE VIEW v_nota AS
SELECT t.ID_Transaksi,
       t.No_Nota,
       t.Tgl_Transaksi,
       pl.Nama_Lengkap AS Pelanggan,
       sp.Nama_SPBU,
       st.Nama_Staff,
       ss.Nama_Status,
       d.No_Plat,
       k.Jenis_Kendaraan,
       b.Nama_Bensin,
       d.Qty_Liter,
       d.Harga_Satuan,
       d.Subtotal,
       t.Total_Harga
  FROM transaksi t
  JOIN pelanggan        pl ON pl.ID_Pelanggan = t.ID_Pelanggan
  JOIN spbu             sp ON sp.ID_SPBU      = t.ID_SPBU
  JOIN staff            st ON st.ID_Staff     = t.ID_Staff
  JOIN `status`         ss ON ss.ID_Status    = t.ID_Status
  JOIN detail_transaksi d  ON d.ID_Transaksi  = t.ID_Transaksi
  JOIN kendaraan        k  ON k.No_Plat       = d.No_Plat
  JOIN bensin           b  ON b.ID_Bensin     = d.ID_Bensin;

-- =====================================================================
-- 5. INSERT DATA CONTOH (data dummy sesuai Laporan I)
-- =====================================================================

INSERT INTO staff (ID_Staff, Nama_Staff) VALUES
('S1', 'Komang Dwi Arta'),
('S2', 'Luh Putu Sari'),
('S3', 'Gede Arya Wiguna');

INSERT INTO pelanggan (ID_Pelanggan, NIK, Nama_Lengkap, No_Telepon, Alamat_Kabupaten) VALUES
('P1', '5103011205900001', 'I Wayan Sudharma',  '081234567890', 'Badung'),
('P2', '5171022408850003', 'Ni Made Sukarni',   '081987654321', 'Denpasar'),
('P3', '5102041510920002', 'I Nyoman Gede',     '085739112233', 'Tabanan'),
('P4', '5105010303880004', 'Ketut Rai Suparta', '082144556677', 'Gianyar'),
('P5', '5108031911950005', 'Made Agus Satria',  '087860112244', 'Buleleng'),
('P6', '5171034507990006', 'Ni Luh Ayu Lestari', NULL,          'Denpasar');  -- belum punya kendaraan/transaksi (R2)

INSERT INTO kendaraan (No_Plat, Jenis_Kendaraan, Kapasitas_CC, ID_Pelanggan) VALUES
('DK 1234 AB', 'Mobil', 1500, 'P1'),
('DK 2468 KL', 'Motor',  125, 'P1'),
('DK 5678 CD', 'Motor',  125, 'P2'),
('DK 9012 EF', 'Mobil', 2000, 'P3'),
('DK 1357 MN', 'Motor',  150, 'P3'),
('DK 3456 GH', 'Motor',  150, 'P4'),
('DK 7890 IJ', 'Mobil', 1300, 'P5');

INSERT INTO spbu (ID_SPBU, Nama_SPBU, Wilayah_Kabupaten, Alamat_Lengkap) VALUES
('SPBU-51801', 'SPBU Sunset Road', 'Badung',   'Jl. Sunset Road No. 88, Kuta'),
('SPBU-51802', 'SPBU Renon',       'Denpasar', 'Jl. Raya Puputan No. 12, Denpasar'),
('SPBU-51803', 'SPBU Kediri',      'Tabanan',  'Jl. Raya Kediri No. 45, Tabanan'),
('SPBU-51804', 'SPBU Ubud',        'Gianyar',  'Jl. Raya Ubud No. 99, Ubud'),
('SPBU-51805', 'SPBU Singaraja',   'Buleleng', 'Jl. Ahmad Yani No. 101, Singaraja');

INSERT INTO bensin (ID_Bensin, Nama_Bensin, Kuota_Harian_Maks_Liter) VALUES
('B1', 'Pertalite', 20),
('B2', 'Biosolar',  40),
('B3', 'Pertamax',  60);

INSERT INTO harga_bensin (ID_Bensin, Tgl_Berlaku, Harga_Per_Liter) VALUES
('B1', '2026-07-01',  9500),
('B1', '2026-10-01', 10000),
('B2', '2026-10-01',  6800),
('B3', '2026-07-01', 13200),
('B3', '2026-10-01', 13700);

-- Stok awal sebelum transaksi tanggal 2026-10-27.
-- STK-7 dan STK-8 ditambahkan karena SPBU-51801 dan SPBU-51804 menjual
-- Pertamax (transaksi 3 dan 4) tetapi belum punya baris stok di Laporan I.
-- Setelah data transaksi di bawah dimasukkan, trigger mengurangi stok ini.
INSERT INTO stok_spbu (ID_Stok, ID_SPBU, ID_Bensin, Stok_Tersedia_Liter) VALUES
('STK-1', 'SPBU-51801', 'B1', 1200),
('STK-2', 'SPBU-51801', 'B2',  500),
('STK-3', 'SPBU-51802', 'B1', 4500),
('STK-4', 'SPBU-51802', 'B3', 3000),
('STK-5', 'SPBU-51803', 'B1',  800),
('STK-6', 'SPBU-51805', 'B2',  200),
('STK-7', 'SPBU-51801', 'B3', 2500),
('STK-8', 'SPBU-51804', 'B3',  950);

INSERT INTO `status` (ID_Status, Nama_Status) VALUES
('STS-1', 'Process'),
('STS-2', 'Finished');

-- Header transaksi. Total_Harga dibiarkan 0, diisi trigger dari detail.
INSERT INTO transaksi
    (ID_Transaksi, Tgl_Transaksi, No_Nota, ID_Pelanggan, ID_SPBU, ID_Staff,
     ID_Status, Create_dt, Create_by, Upd_dt, Upd_by)
VALUES
(1, '2026-10-27 08:15:00', 'NTA-261027-001', 'P1', 'SPBU-51801', 'S1', 'STS-2', '2026-10-27 08:16:00', 'S1', '2026-10-27 08:17:00', 'S1'),
(2, '2026-10-27 08:20:00', 'NTA-261027-002', 'P2', 'SPBU-51802', 'S2', 'STS-2', '2026-10-27 08:21:00', 'S2', '2026-10-27 08:22:00', 'S2'),
(3, '2026-10-27 08:35:00', 'NTA-261027-003', 'P3', 'SPBU-51801', 'S1', 'STS-2', '2026-10-27 08:36:00', 'S1', '2026-10-27 08:39:00', 'S1'),
(4, '2026-10-27 09:00:00', 'NTA-261027-004', 'P4', 'SPBU-51804', 'S2', 'STS-2', '2026-10-27 09:01:00', 'S2', '2026-10-27 09:02:00', 'S2'),
(5, '2026-10-27 09:12:00', 'NTA-261027-005', 'P5', 'SPBU-51803', 'S1', 'STS-1', '2026-10-27 09:13:00', 'S1', NULL, NULL),
(6, '2026-10-27 10:05:00', 'NTA-261027-006', 'P1', 'SPBU-51802', 'S2', 'STS-2', '2026-10-27 10:06:00', 'S2', '2026-10-27 10:07:00', 'S2'),
(7, '2026-10-27 10:30:00', 'NTA-261027-007', 'P3', 'SPBU-51801', 'S1', 'STS-2', '2026-10-27 10:31:00', 'S1', '2026-10-27 10:33:00', 'S1');

-- Detail transaksi. Harga_Satuan & Subtotal dihitung trigger, jadi
-- cukup isi kunci dan Qty_Liter.
INSERT INTO detail_transaksi (ID_Transaksi, No_Plat, ID_Bensin, Qty_Liter) VALUES
(1, 'DK 1234 AB', 'B1', 15),
(1, 'DK 2468 KL', 'B1',  4),
(2, 'DK 5678 CD', 'B1',  4),
(3, 'DK 9012 EF', 'B2', 30),
(3, 'DK 1357 MN', 'B3',  5),
(4, 'DK 3456 GH', 'B3',  5),
(5, 'DK 7890 IJ', 'B1', 20),
(6, 'DK 2468 KL', 'B3',  3),
(7, 'DK 1357 MN', 'B1',  4);

-- =====================================================================
-- 6. QUERY VERIFIKASI (hasil harus sama dengan tabel di Laporan I)
-- =====================================================================

-- Jumlah baris tiap tabel
SELECT 'staff' AS tabel, COUNT(*) AS jumlah FROM staff
UNION ALL SELECT 'pelanggan',        COUNT(*) FROM pelanggan
UNION ALL SELECT 'kendaraan',        COUNT(*) FROM kendaraan
UNION ALL SELECT 'spbu',             COUNT(*) FROM spbu
UNION ALL SELECT 'bensin',           COUNT(*) FROM bensin
UNION ALL SELECT 'harga_bensin',     COUNT(*) FROM harga_bensin
UNION ALL SELECT 'stok_spbu',        COUNT(*) FROM stok_spbu
UNION ALL SELECT 'status',           COUNT(*) FROM `status`
UNION ALL SELECT 'transaksi',        COUNT(*) FROM transaksi
UNION ALL SELECT 'detail_transaksi', COUNT(*) FROM detail_transaksi;

-- Total_Harga hasil trigger (harus 190000, 40000, 272500, 68500,
-- 200000, 41100, 40000)
SELECT ID_Transaksi, No_Nota, Total_Harga FROM transaksi ORDER BY ID_Transaksi;

-- Status stok setelah transaksi
SELECT * FROM v_status_stok ORDER BY ID_SPBU, Nama_Bensin;
