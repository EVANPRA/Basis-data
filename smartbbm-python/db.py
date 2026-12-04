"""Akses database: koneksi PyMySQL per request dan helper query."""
import pymysql
from flask import g

import config


def db():
    """Koneksi ke database smartbbm (satu koneksi per request)."""
    if "db" not in g:
        g.db = pymysql.connect(
            **config.DB,
            charset="utf8mb4",
            cursorclass=pymysql.cursors.DictCursor,
            autocommit=True,
        )
    return g.db


def close_db(_exc=None):
    conn = g.pop("db", None)
    if conn is not None:
        conn.close()


def rows(sql, params=()):
    with db().cursor() as cur:
        cur.execute(sql, params)
        return cur.fetchall()


def one(sql, params=()):
    with db().cursor() as cur:
        cur.execute(sql, params)
        return cur.fetchone()


def run(sql, params=()):
    """Menjalankan INSERT/UPDATE/DELETE, mengembalikan jumlah baris yang berubah."""
    with db().cursor() as cur:
        return cur.execute(sql, params)


def pesan_error(e: pymysql.MySQLError) -> str:
    """Mengubah error MySQL menjadi kalimat yang mudah dipahami pengguna."""
    code = e.args[0] if e.args else 0
    msg = e.args[1] if len(e.args) > 1 else str(e)
    if code == 1062:
        return f"Data ditolak: nilai sudah ada (duplikat). {msg}"
    if code == 1451:
        return "Data tidak dapat dihapus/diubah karena masih dipakai data lain."
    if code == 1452:
        return "Data ditolak: data rujukan (foreign key) tidak ditemukan."
    if code == 3819:
        return f"Data ditolak oleh aturan CHECK: {msg}"
    if code == 1265:
        return "Data ditolak: nilai tidak sesuai pilihan yang diizinkan."
    if code == 1644:  # SIGNAL dari trigger
        return f"Ditolak aturan bisnis: {msg}"
    return f"Kesalahan database ({code}): {msg}"
