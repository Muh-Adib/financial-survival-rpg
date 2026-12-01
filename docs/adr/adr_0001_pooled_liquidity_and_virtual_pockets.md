# ADR-0001: Pooled Liquidity dengan Virtual Pocket Independen dan System Contra-Allocation

- **Status:** Accepted
- **Date:** 2026-11-30

## Context

Pengguna di Indonesia umumnya menyimpan dana pada beberapa rekening bank, e-wallet, dan uang tunai secara bersamaan (misalnya gaji masuk BCA, belanja harian lewat GoPay/tunai). Jika setiap kantong anggaran dipetakan secara fisik ke rekening tertentu atau dikelola lewat matriks alokasi eksplisit `Account × Pocket`, pengguna akan mengalami friksi tinggi setiap kali berbelanja atau memindahkan saldo antar-rekening, serta muncul risiko *auto-rebalance* diam-diam yang melanggar perlindungan `Vault`.

## Decision

Kami memisahkan `Financial Account` (lokasi fisik uang) dan `Virtual Pocket` (alokasi tujuan anggaran) sebagai dua dimensi independen di dalam satu `Liquidity Pool` yang *fungible* per `Owner Scope`. Hanya `On-Budget Liquid Account` yang masuk ke `Liquidity Pool`, sedangkan instrumen terkunci atau investasi dicatat sebagai `Off-Budget Account` / `AssetHolding`. Invarian sistem ditetapkan sebagai:

`Total Liquid Account Balance = Total User-Managed Pocket Balances + Unfunded Deficit Balance` (dengan `Unfunded Deficit Balance <= 0`).

`Unfunded Deficit` adalah *system-owned contra-allocation* (bukan `Virtual Pocket` biasa) yang menangkap pengeluaran atau *settlement* aktual yang tidak terdanai tanpa pernah mengurangi `Vault` atau `Bills Pocket` secara otomatis.

## Considered Options

- **Pooled Liquidity + `Unfunded Deficit` contra-allocation (Dipilih)**: Menghilangkan matriks `Account × Pocket`, menjaga *Quick Log* tetap ringan, melindungi `Vault` dan `Bills` secara absolut, serta mempertahankan invarian pembukuan 100% seimbang.
- **Explicit `Account × Pocket` Matrix (`PocketAllocation`)**: Ditolak karena menimbulkan friksi pemeliharaan manual pada setiap transaksi lintas rekening, dan *auto-rebalance* berisiko menggeser dana antar-jenis pocket secara diam-diam.
- **Physical Account per Pocket**: Ditolak karena memaksa pengguna membuka banyak rekening bank/e-wallet hanya untuk memisahkan anggaran operasional, tagihan, dan tabungan.

## Consequences

- **Positive:** *Quick Log* hanya perlu memilih rekening sumber dan pocket tujuan; transfer antar-rekening likuid bersifat netral terhadap HP; `Vault` dan `Bills` tidak pernah terpotong tanpa persetujuan eksplisit pengguna.
- **Trade-off:** Pengguna harus membedakan rekening *On-Budget Liquid* vs *Off-Budget* saat pengaturan awal, dan aplikasi wajib menampilkan indikator *Over-Allocated* secara transparan setiap kali `Unfunded Deficit < 0`.
