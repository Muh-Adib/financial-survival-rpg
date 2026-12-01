# ADR-0003: Kartu Kredit Accrual, Capped Payment Reserve, dan Hybrid Settlement

- **Status:** Accepted
- **Date:** 2026-11-30

## Context

Pencatatan kartu kredit secara *cash-basis* (baru memotong anggaran saat tagihan dibayar) menciptakan ilusi HP penuh padahal utang sedang menumpuk. Sebaliknya, pencatatan *accrual* biasa tanpa mekanisme cadangan memecah invarian `Liquidity Pool`, sedangkan pemindahan cadangan penuh saat saldo `Operational Pocket` tidak mencukupi akan diam-diam menyedot likuiditas `Vault` atau `Bills`. Selain itu, aplikasi tidak boleh memblokir pencatatan pelunasan tagihan aktual (misalnya *auto-debit*) meskipun cadangan belum penuh.

## Decision

Transaksi kartu kredit non-cicilan menggunakan pendekatan *Accrual* dengan **Capped Reserve**: `Operational Pocket` berkurang maksimal sebesar saldo tersedia dan memindahkan jumlah terdanai tersebut ke `CC Payment Reserve` (terpisah dari `Bills Pocket`). Kekurangan cadangan tidak dibuat sebagai liabilitas kedua, melainkan dihitung sebagai metrik turunan `Unfunded CC Debt = max(CC Liability - CC Payment Reserve, 0)`. Untuk cicilan/PayLater, total pokok masuk `Liability` saat disetujui dan angsuran bulanannya menjadi `Committed Bills`. Saat pelunasan tagihan melebihi `CC Payment Reserve`, sistem memakai **Hybrid Settlement**: *Explicit Settlement Reallocation* sebagai alur normal, dan *Unfunded Settlement Deficit* (via `Unfunded Deficit`) sebagai *non-blocking fallback*.

## Considered Options

- **Accrual + Capped Reserve + Hybrid Settlement (Dipilih)**: Mencegah *double counting* saat bayar tagihan, menjaga `Vault` tetap aman, melaporkan utang CC tak terdanai secara jujur, dan tidak pernah memblokir transaksi aktual.
- **Negative Operational Pocket + Full Reserve**: Ditolak karena mengklaim cadangan bayar CC penuh dengan secara diam-diam meminjam likuiditas `Vault` atau `Bills`.
- **Cash-Basis Credit Card Tracking**: Ditolak karena menyembunyikan dampak belanja kartu kredit terhadap HP harian sampai tagihan datang di bulan berikutnya.

## Consequences

- **Positive:** Pengguna melihat dampak belanja CC pada HP secara *real-time* dan mengetahui persis berapa tagihan CC yang sudah ada uangnya vs yang belum terdanai; pelunasan tagihan tidak pernah mengurangi HP dua kali.
- **Trade-off:** Antarmuka kartu kredit harus menampilkan dua nilai secara jelas (`CC Liability` dan `CC Payment Reserve`), serta membedakan mekanisme transaksi CC non-cicilan dari cicilan/PayLater.
