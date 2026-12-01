# ADR-0004: Isolasi Owner Scope sejak v1 dan Single Base Currency dengan Integer Minor Units

- **Status:** Accepted
- **Date:** 2026-11-30

## Context

Fitur kolaborasi keluarga (`Party` dan `Shared Party Pocket`) serta dukungan multi-mata uang penuh dijadwalkan pada fase pengembangan berikutnya (Phase 2/3), bukan pada MVP v1. Namun, merombak kepemilikan data dari *single-user* menjadi *multi-owner* atau mengubah tipe data finansial dari *floating-point* menjadi *integer minor units* setelah sistem memiliki data transaksi nyata membawa biaya migrasi dan risiko korupsi ledger yang sangat tinggi.

## Decision

Sejak schema v1, seluruh entitas inti (`FinancialAccount`, `VirtualPocket`, `HpPool`, `FinancialCycle`, `Transaction`, `LedgerPosting`, `Liability`, `AssetHolding`) terikat pada sebuah `Owner Scope` (`owner_type: USER | PARTY`). Kontribusi anggota ke `Party` dicatat sebagai perpindahan kepemilikan kas ke `Party Account` agar tidak pernah dihitung ganda. Untuk nilai uang, v1 menerapkan satu *Base Currency* per `Owner Scope` (default `IDR`), menyimpan seluruh nominal uang sebagai **integer minor units** disertai `currency_code`, serta memakai `DECIMAL` khusus untuk `quantity` pada `AssetHolding`.

## Considered Options

- **Owner Scope + Single Base Currency Integer Minor Units sejak v1 (Dipilih)**: Menjaga kesederhanaan UX MVP sambil memastikan ekspansi multiplayer keluarga dan multi-currency tidak memerlukan perombakan schema inti.
- **User-Only Schema di v1 + Refactor di Phase 3**: Ditolak karena akan memaksa migrasi besar pada tabel `LedgerPosting`, kunci kepemilikan pocket, dan aturan otorisasi saat *Party* diluncurkan.
- **Full Multi-Currency Live FX di v1**: Ditolak karena memperkenalkan kompleksitas selisih kurs (*FX gain/loss*) ke dalam invarian `Liquidity Pool` sebelum mekanik survival inti tervalidasi.

## Consequences

- **Positive:** Schema v1 langsung siap menampung `Party` tanpa merusak invarian *Pooled Liquidity*; presisi akuntansi bebas dari kesalahan pembulatan *floating-point*.
- **Trade-off:** Setiap query inti perlu menyertakan filter `owner_scope_id` sejak hari pertama, dan aset/rekening valas pada v1 harus dikelola sebagai `Off-Budget Account` dengan valuasi manual dalam *Base Currency*.
