# ADR-0002: Unified Append-Only Double-Entry Ledger dan Immutable Closed Cycles

- **Status:** Accepted
- **Date:** 2026-11-30

## Context

Aplikasi menggabungkan arus kas harian (*Combat Layer*), alokasi anggaran (*Virtual Pocket*), kewajiban utang/piutang, dan kekayaan bersih (*Character Sheet*). Sistem pencatatan biasa yang langsung menimpa (*UPDATE*) atau menghapus (*DELETE*) baris transaksi sangat rentan terhadap *double counting*, ketidakkonsistenan saldo saat koreksi hasil parsing otomatis, serta efek domino yang membingungkan apabila koreksi transaksi masa lalu mengubah histori HP dan *Survival Streak* bulan-bulan sebelumnya.

## Decision

Seluruh aktivitas finansial diproses melalui satu `Transaction Engine` tunggal yang menulis jurnal berganda (*double-entry*) bersifat *append-only* pada `Ledger`, dengan pemisahan eksplisit antara waktu kejadian transaksi (`effective_at`) dan waktu pencatatan/koreksi (`recorded_at`). Koreksi transaksi hanya dilakukan melalui *reversal* dan *replacement/adjustment posting*. Koreksi pada `Financial Cycle` aktif menghitung ulang HP dan *Daily Limit* saat ini, sedangkan `Financial Cycle` yang sudah ditutup bersifat *immutable* (histori HP/XP/streak tetap terkunci; selisih saldo masuk ke `Unallocated` pada siklus aktif).

## Considered Options

- **Append-Only Double-Entry Ledger + Immutable Closed Cycles (Dipilih)**: Menjamin *audit trail* lengkap, konsistensi otomatis antara kas dan *Net Worth*, kemudahan koreksi dari `Transaction Inbox`, serta kestabilan histori gameplay.
- **Mutable Single-Entry Transactions**: Ditolak karena mudah rusak saat menangani split pokok/bunga cicilan, transfer berbiaya, kartu kredit, dan pembatalan transaksi.
- **Retroactive Cascade Recalculation pada Closed Cycles**: Ditolak karena menyebabkan perhitungan ulang berantai yang mahal dan mengubah riwayat XP/*streak* bulan lalu secara membingungkan pengguna.

## Consequences

- **Positive:** Rekonsiliasi saldo rekening, total pocket, dan *Net Worth* dapat diverifikasi secara matematis kapan saja; kesalahan input atau *parsing* mudah diaudit dan dibalik tanpa kehilangan jejak.
- **Trade-off:** Kompleksitas model penulisan jurnal lebih tinggi dibanding CRUD sederhana, dan laporan metrik HP pada siklus tertutup tidak berubah secara retroaktif jika ditemukan kesalahan pencatatan bulan lalu.
