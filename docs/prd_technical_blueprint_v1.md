# PRD & Technical Blueprint v1 — Financial Survival RPG

- **Status:** Baseline v1 (Siap Implementasi & Desain UI)
- **Tanggal:** 2026-11-30
- **Referensi Pendamping:** `GLOSSARY.md`, `ADR-0001` s.d. `ADR-0004`
- **Identitas Produk:** *A financial survival RPG powered by a real financial ledger.*

---

## 1. Visi Produk, Prinsip & Batasan Ruang Lingkup

### 1.1 Masalah & Proposisi Nilai
Aplikasi pencatat keuangan konvensional sering gagal membangun kebiasaan karena hanya menampilkan angka historis tanpa memberi batas daya tahan harian yang intuitif. Sebaliknya, aplikasi gamifikasi keuangan sering menyederhanakan akuntansi sehingga merusak kebenaran saldo.

Produk ini menggabungkan tiga pilar:
1. **Financial Awareness:** Pengguna selalu tahu di mana uangnya berada (`Financial Account`) dan untuk apa uang tersebut dialokasikan (`Virtual Pocket`).
2. **Financial Survival:** Pengguna mengetahui daya tahan pengeluaran variabel harian (`HP Pool`) hingga siklus pemasukan berikutnya.
3. **Financial Progression:** Pengguna melihat pertumbuhan kekayaan bersih (`Character Sheet`), pengurangan `Liability`, dan pencapaian tujuan keuangan disertai literasi keuangan yang suportif.

### 1.2 Prinsip Non-Negosiasi
- **Realitas Akuntansi di Atas Gamifikasi:** Lapisan permainan tidak boleh mendistorsi fakta akuntansi atau memblokir pencatatan transaksi dunia nyata.
- **Zero Double Counting:** Saldo `Virtual Pocket` tidak pernah dihitung sebagai aset tambahan di `Character Sheet`, dan pelunasan `Credit Card Liability` tidak pernah mengurangi HP dua kali.
- **Perlindungan Absolut `Vault` & `Bills Pocket`:** Tidak ada pemindahan alokasi otomatis dari `Vault` atau `Bills Pocket` tanpa persetujuan eksplisit pengguna.
- **Gamifikasi Sehat & Etis:** Sistem memberi penghargaan pada perilaku finansial sehat (bukan sekadar saldo besar), tidak mempermalukan pengeluaran esensial (kesehatan, pendidikan, darurat), tidak mempercantik utang, dan menjaga independensi rekomendasi finansial dari monetisasi.

### 1.3 Pemisahan Ruang Lingkup: v1 vs Phase 2 vs Phase 3 vs Prototype Items

| Tahap | Ruang Lingkup Fitur | Status Kontrak |
| :--- | :--- | :--- |
| **v1 — Phase 1 (Financial Survival MVP)** | Arsitektur 4 Lapis, `Owner Scope` (`USER` aktif, `PARTY` siap di schema), `On-Budget Liquid` & `Off-Budget Account`, `Virtual Pocket` + `Unfunded Deficit`, `HP Pool` (Adaptive & Disciplined Mode), `Financial Cycle` (`Anchor + Overtime` & `Fixed Horizon`), `Transaction Engine` (*append-only double-entry*), `CC Payment Reserve` & `PayLater`, `Quick Log`, `Transaction Inbox` (manual/import dasar), `Recovery Event` (2 subtipe), `Character Sheet` dasar (manual valuation + tanggal), `XP & Survival Streak`, Single Base Currency (`IDR` default, integer minor units). | **Wajib di v1** |
| **Phase 2 (Financial Progression)** | Parser notifikasi Android (`NotificationListenerService`) ke `Transaction Inbox`, import mutasi bank/e-wallet lebih cerdas, *Apple Shortcuts* untuk iOS, valuasi investasi lebih mendalam (grafik progresi, histori dividen/kupon), analisis kebiasaan finansial & rekomendasi literasi kontekstual, *Goals & Achievement* lanjutan. | **Roadmap Phase 2** |
| **Phase 3 (Party & Ecosystem)** | Antarmuka *Multiplayer Keluarga* (`Party`, `Party Account`, `Shared Party Pocket`, *Role & Permission*: `Leader`, `Member`, `Child`, *approval threshold*, *gift vs loan*), *Family Financial Quest*, integrasi provider investasi / kemitraan finansial etis (setelah basis user aktif bertumbuh), *full multi-currency live FX*. | **Roadmap Phase 3** |
| **Prototype / Experiment Items** | (1) Uji lapangan format teks notifikasi bank/e-wallet Indonesia & izin notifikasi sensitif Android API terbaru; (2) Uji *clickable wireframe* alur *Quick Setup* 7 langkah & *Transaction Inbox*; (3) Uji nada visual & *copywriting* `Recovery Event` dan sistem XP ke calon pengguna. | **Validasi via Prototipe** |

---

## 2. Arsitektur Sistem 4 Lapis

Sistem memisahkan realitas fisik uang, alokasi anggaran, mekanik permainan, dan neraca kekayaan ke dalam empat lapisan tegas yang semuanya digerakkan oleh satu `Transaction Engine` dan satu `Ledger`.

```mermaid
flowchart TB
    subgraph Ownership["Owner Scope (USER | PARTY — Isolated Boundary)"]
        direction TB
        TE["Transaction Engine\n(Single Entry Point · Append-Only Double-Entry · Serializable Lock)"]
        INBOX["Transaction Inbox\n(Semi-Auto Capture · Confirmation Gate)"]
        INBOX -->|Confirm & Post| TE

        subgraph L1["Layer 1: Financial Accounts (Physical Reality)"]
            LIQ["On-Budget Liquid Accounts\n(Bank, E-Wallet, Cash)\n= Liquidity Pool"]
            OFF["Off-Budget Accounts\n(Deposito, RDN, Valas)"]
            LIAB["Liability Accounts\n(Credit Card, PayLater, Loans)"]
        end

        subgraph L2["Layer 2: Virtual Pockets (Budget Allocation)"]
            OP["Operational Pockets"]
            BILLS["Bills Pocket\n(Committed)"]
            VAULT["Vault\n(Protected)"]
            INV["Investment Pocket\n(Cash Ready to Invest)"]
            UNAL["Unallocated"]
            CCRES["CC Payment Reserve"]
            UDEF["Unfunded Deficit\n(System Contra-Allocation <= 0)"]
        end

        subgraph L3["Layer 3: HP Engine (Combat Layer)"]
            HP["Configurable HP Pools\n(Combined / Independent / Custom Hybrid)"]
            MODE["Adaptive Mode | Disciplined Mode"]
            REC["Recovery Events\n(OPERATIONAL_HP_DEPLETED |\nLIQUIDITY_ALLOCATION_DEFICIT)"]
        end

        subgraph L4["Layer 4: Character Sheet (Net Worth & Progression)"]
            ASSETS["AssetHolding\n(Emas, Saham, Reksadana, Properti)\n+ Liquid & Off-Budget Cash + Receivables"]
            NW["Net Worth = Total Assets - Total Liabilities\n(Zero Virtual Pocket Double Counting)"]
        end

        TE --> L1
        TE --> L2
        OP --> HP
        HP --> MODE
        L2 -.-> REC
        L1 --> ASSETS
        OFF --> ASSETS
        LIAB --> NW
        ASSETS --> NW
    end
```

---

## 3. Kontrak Akuntansi Formal & Invarian Sistem

Seluruh implementasi backend dan basis data **wajib** menegakkan persamaan invarian berikut pada setiap transaksi yang berhasil di-*commit* dalam satu `Owner Scope`:

### 3.1 Invarian Utama `Liquidity Pool`
```text
Total Liquid Account Balance = Total User-Managed Pocket Balances + Unfunded Deficit Balance
```
Dengan syarat mutlak:
- `Total Liquid Account Balance = SUM(balance of all On-Budget Liquid Accounts in Owner Scope)`
- `Total User-Managed Pocket Balances = SUM(balance of Operational + Bills + Vault + Investment + Unallocated + CC Payment Reserve)`
- `Unfunded Deficit Balance <= 0`
- Seluruh `On-Budget Liquid Account` dalam satu `Liquidity Pool` wajib memiliki `currency_code` yang sama dengan `base_currency` milik `Owner Scope`.

### 3.2 Kontrak Khusus `Unfunded Deficit`
`Unfunded Deficit` adalah **system-owned contra-allocation**, bukan `Virtual Pocket` biasa:
1. Tidak dapat dibuat, dihapus, atau diedit langsung oleh pengguna.
2. Tidak dapat dimasukkan ke dalam `HP Pool`.
3. Tidak dapat menjadi sumber transaksi pengeluaran atau transfer.
4. Tidak dihitung sebagai aset maupun `Liability` tambahan di `Character Sheet`.
5. Hanya berubah melalui: (a) pengeluaran otomatis tak terdanai (biaya admin bank saat `Default Friction Pocket` tidak cukup), (b) *Unfunded Settlement Deficit* pada pelunasan kartu kredit, atau (c) aksi pemulihan eksplisit yang disetujui pengguna.

### 3.3 Kontrak `Credit Card` & Metrik Turunan `Unfunded CC Debt`
- `Unfunded CC Debt` adalah **derived metric**, bukan `Liability` kedua dan bukan saldo independen di `Ledger`:
  ```text
  Unfunded CC Debt = max(CC Liability Balance - CC Payment Reserve Balance, 0)
  ```
- Transaksi CC non-cicilan memindahkan alokasi dari pocket sumber ke `CC Payment Reserve` maksimal sebesar saldo pocket sumber yang tersedia (*Capped Reserve*):
  ```text
  funded_reserve_move = min(transaction_amount, max(source_pocket_balance, 0))
  ```
- Saat `CC Liability` lunas (`0`), `Unfunded CC Debt` otomatis menjadi `0`. Jika pelunasan menggunakan *Unfunded Settlement Deficit*, defisit alokasi tetap tercatat di `Unfunded Deficit` hingga dipulihkan pengguna.
- `CC Payment Reserve` secara eksplisit dibedakan dari `Bills Pocket` agar pelunasan tagihan CC tidak tercatat sebagai pengeluaran baru.

### 3.4 Kontrak `Net Worth` (Anti Double Counting)
```text
Net Worth = (Total Liquid Account Balance
           + Total Off-Budget Account Valuation in Base Currency
           + Total AssetHolding Current Valuation in Base Currency
           + Total Active Receivables)
          - Total Liabilities (CC Liability + PayLater Principal + Loans)
```
- Saldo `Virtual Pocket` dan `Unfunded Deficit` **dilarang keras** dimasukkan ke rumus `Net Worth`.
- Membeli aset (misal emas Rp1.000.000 dari `Investment Pocket`) mengurangi kas Rp1.000.000 dan menambah `AssetHolding` Rp1.000.000 → `Net Worth` netral pada saat beli, dan berubah kemudian berdasarkan `Current Valuation` (terpisah dari `Acquisition Cost`).
- Setiap `AssetHolding` wajib menyimpan `valuation_updated_at` agar pengguna tahu usia estimasi harga manualnya.

### 3.5 Kontrak Waktu & Presisi Nominal
- **Dual Timestamp:** Setiap transaksi menyimpan `effective_at` (waktu transaksi nyata) dan `recorded_at` (waktu pencatatan/koreksi di sistem).
- **Presisi Uang:** Seluruh nominal moneter disimpan sebagai **integer minor units** (`BIGINT`), bukan *floating-point*, disertai `currency_code` (ISO-4217, default `IDR` dengan minor unit = 1 Rupiah `[Implementation Choice: skala minor unit per mata uang mengikuti ISO-4217]`).
- **Presisi Kuantitas Aset:** `AssetHolding.quantity` menggunakan tipe `DECIMAL(20, 8)` untuk mendukung gram emas, unit reksadana, atau lembar saham.

---

## 4. Model Data & Schema Inti (v1, Siap Phase 3)

```mermaid
erDiagram
    OWNER_SCOPE ||--o{ FINANCIAL_ACCOUNT : owns
    OWNER_SCOPE ||--o{ VIRTUAL_POCKET : owns
    OWNER_SCOPE ||--o{ HP_POOL : configures
    OWNER_SCOPE ||--o{ FINANCIAL_CYCLE : runs
    OWNER_SCOPE ||--o{ TRANSACTION : records
    OWNER_SCOPE ||--o{ ASSET_HOLDING : holds
    OWNER_SCOPE ||--o{ LIABILITY : owes
    OWNER_SCOPE ||--o{ RECEIVABLE : tracks
    OWNER_SCOPE ||--o{ RECOVERY_EVENT : triggers
    OWNER_SCOPE ||--o{ PARTY_MEMBER : has_members

    HP_POOL ||--o{ HP_POOL_MEMBER : groups
    VIRTUAL_POCKET ||--o{ HP_POOL_MEMBER : belongs_to

    TRANSACTION ||--o{ LEDGER_POSTING : generates
    TRANSACTION ||--o{ POCKET_POSTING : allocates
    TRANSACTION_INBOX ||--o| TRANSACTION : posts_to

    FINANCIAL_ACCOUNT ||--o{ LEDGER_POSTING : affects
    VIRTUAL_POCKET ||--o{ POCKET_POSTING : affects
```

### 4.1 Tabel Inti & Kontrak Kolom

| Tabel | Kolom Kunci & Tipe | Kontrak Domain |
| :--- | :--- | :--- |
| `owner_scopes` | `id`, `owner_type` (`USER \| PARTY`), `base_currency` (`IDR`), `default_friction_pocket_id`, `payday_deficit_recovery_opt_in` (`BOOLEAN`, default `false`), `version` (`BIGINT`) | Batas isolasi *Liquidity Pool* & kunci *optimistic/pessimistic concurrency* untuk penegakan invarian. |
| `financial_accounts` | `id`, `owner_scope_id`, `account_class` (`ON_BUDGET_LIQUID \| OFF_BUDGET \| LIABILITY`), `account_subtype` (`BANK \| EWALLET \| CASH \| DEPOSITO \| RDN \| FX \| CREDIT_CARD \| PAYLATER \| LOAN`), `currency_code`, `friction_pocket_override_id` (nullable), `cached_balance_minor` (`BIGINT`) | Hanya `ON_BUDGET_LIQUID` yang masuk *Liquidity Pool*. `cached_balance_minor` adalah proyeksi dari `ledger_postings`. |
| `virtual_pockets` | `id`, `owner_scope_id`, `pocket_type` (`OPERATIONAL \| BILLS \| VAULT \| INVESTMENT \| UNALLOCATED \| CC_PAYMENT_RESERVE`), `is_system_managed` (`BOOLEAN`), `cached_balance_minor` (`BIGINT`) | Tidak mencakup `Unfunded Deficit` (dipisahkan atau ditandai khusus sebagai *system contra-allocation* non-user-managed). `[Implementation Choice: Unfunded Deficit dapat disimpan sebagai kolom khusus pada owner_scope_liquidity_state atau baris khusus bertipe SYSTEM_UNFUNDED_DEFICIT yang dikunci di domain service]` |
| `hp_pools` | `id`, `owner_scope_id`, `name`, `game_mode` (`ADAPTIVE \| DISCIPLINED`), `fixed_daily_allowance_minor` (nullable), `disciplined_surplus_policy` (`CARRY_FORWARD \| SHIELD_SWEEP`), `sweep_target_vault_id` (nullable) | Mengelompokkan 1+ `Operational Pocket` via `hp_pool_members`. Satu `Operational Pocket` hanya boleh menjadi anggota maksimal 1 `HpPool` aktif. |
| `financial_cycles` | `id`, `owner_scope_id`, `cycle_type` (`ANCHOR_PAYDAY \| FIXED_HORIZON`), `status` (`DRAFT \| ACTIVE \| OVERTIME \| CLOSED`), `start_date`, `target_end_date`, `actual_closed_at`, `closed_snapshot_json` | Saat `CLOSED`, `closed_snapshot_json` mengunci HP akhir, XP, dan *Survival Streak* agar *immutable*. |
| `transactions` | `id`, `owner_scope_id`, `cycle_id`, `tx_type`, `status` (`POSTED \| REVERSED`), `effective_at`, `recorded_at`, `reversed_tx_id` (nullable), `idempotency_key`, `damage_type` (`NORMAL_NEEDS \| CRITICAL_WANTS \| FRICTION_DECAY \| NONE`) | *Append-only*. Tidak ada `DELETE` atau `UPDATE` nominal. |
| `ledger_postings` | `id`, `transaction_id`, `owner_scope_id`, `account_ref_type` (`FINANCIAL_ACCOUNT \| INCOME \| EXPENSE \| EQUITY \| ASSET_HOLDING \| RECEIVABLE \| LIABILITY`), `account_ref_id`, `direction` (`DEBIT \| CREDIT`), `amount_minor` (`BIGINT > 0`), `currency_code` | Untuk setiap `transaction_id`, `SUM(DEBIT) == SUM(CREDIT)` pada mata uang yang sama. |
| `pocket_postings` | `id`, `transaction_id`, `owner_scope_id`, `target_type` (`VIRTUAL_POCKET \| UNFUNDED_DEFICIT`), `target_id`, `delta_minor` (`BIGINT`) | Mengontrol pergerakan lapisan anggaran. Untuk setiap `transaction_id`, `SUM(pocket_postings.delta_minor) == net_change_in_on_budget_liquid_accounts`. |
| `asset_holdings` | `id`, `owner_scope_id`, `asset_type` (`GOLD \| STOCK \| MUTUAL_FUND \| DEPOSITO \| PROPERTY \| VEHICLE \| FX`), `quantity` (`DECIMAL(20,8)`), `acquisition_cost_minor`, `current_valuation_minor`, `valuation_updated_at`, `realized_gain_loss_minor`, `cumulative_cash_yield_minor` | Terpisah dari `Investment Pocket`. Saat beli aset, `Investment Pocket` turun dan `AssetHolding` naik. |
| `liabilities` & `receivables` | `id`, `owner_scope_id`, `principal_minor`, `remaining_minor`, `status` (`ACTIVE \| PAID \| WRITTEN_OFF`), `linked_account_id` | Mendukung pelacakan pokok cicilan, PayLater, pinjaman, dan piutang (*write-off* tanpa memotong HP ulang). |
| `recovery_events` | `id`, `owner_scope_id`, `cycle_id`, `subtype` (`OPERATIONAL_HP_DEPLETED \| LIQUIDITY_ALLOCATION_DEFICIT`), `trigger_tx_id`, `amount_minor`, `status` (`OPEN \| RESOLVED`), `resolution_action`, `resolved_at` | Memisahkan penyebab pemulihan dan mencatat persetujuan eksplisit pengguna. |
| `party_members` | `id`, `party_owner_scope_id`, `user_id`, `role` (`LEADER \| MEMBER \| CHILD`), `approval_limit_minor` | Schema disiapkan di v1; UI & endpoint kolaborasi diaktifkan pada Phase 3. |

---

## 5. Transaction Engine & Aturan Jurnal Double-Entry Seimbang

Setiap transaksi menghasilkan dua set posting atomik dalam satu transaksi database:
1. **Financial Ledger (`ledger_postings`):** Menjaga keseimbangan akuntansi `SUM(DEBIT) == SUM(CREDIT)`.
2. **Budget/Pocket Ledger (`pocket_postings`):** Menjaga invarian `SUM(delta_minor) == Net Delta On-Budget Liquid Accounts`.

### 5.1 Contoh Jurnal Seimbang untuk Seluruh Skenario Utama

| # | Skenario | Financial Ledger (`Debit` = `Credit`) | Budget / Pocket Postings (`SUM(delta)` = Net Liquid Delta) | Dampak HP & Net Worth |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **Belanja Makanan Rp50.000 (GoPay, Operational)** | Dr `Expense: Food` 50.000<br>Cr `Account: GoPay` 50.000 | `Operational`: -50.000<br>*(Net Liquid = -50.000)* | HP `-50.000` (`NORMAL_NEEDS`), Net Worth `-50.000`. |
| **2** | **Transfer BCA → GoPay Rp500.000 + Biaya Admin Rp2.500** | Dr `Account: GoPay` 500.000<br>Dr `Expense: Transfer Fee` 2.500<br>Cr `Account: BCA` 502.500 | `Default Friction Pocket`: -2.500<br>*(Net Liquid = +500.000 - 502.500 = -2.500)* | Pokok netral; HP turun `-2.500` (`FRICTION_DECAY`); Net Worth `-2.500`. |
| **3** | **Realokasi Operational → Vault Rp300.000 (Tanpa Pindah Bank)** | *(Tidak ada perubahan kas fisik / Netral di Financial Ledger)* | `Operational`: -300.000<br>`Vault`: +300.000<br>*(Net Liquid = 0)* | HP `-300.000`, Shield `+300.000`, Net Worth netral. |
| **4** | **Beli Emas Rp1.000.000 dari BCA (`Investment Pocket`)** | Dr `AssetHolding: Emas` 1.000.000<br>Cr `Account: BCA` 1.000.000 | `Investment Pocket`: -1.000.000<br>*(Net Liquid = -1.000.000)* | HP tidak terdampak; Net Worth netral saat beli; `Acquisition Cost` = 1.000.000. |
| **5** | **Jual Emas Rp1.200.000 (Cost 1.000.000) masuk BCA** | Dr `Account: BCA` 1.200.000<br>Cr `AssetHolding: Emas` 1.000.000<br>Cr `Income: Realized Gain` 200.000 | `Unallocated`: +1.200.000<br>*(Net Liquid = +1.200.000)* | Pokok 1.000.000 kembali ke kas; Profit Heal = `200.000`; Net Worth `+200.000`. |
| **6** | **Belanja CC Non-Cicilan Rp100.000 (`Operational` cukup: Rp500.000)** | Dr `Expense: Food` 100.000<br>Cr `Liability: CC` 100.000 | `Operational`: -100.000<br>`CC Payment Reserve`: +100.000<br>*(Net Liquid = 0)* | HP `-100.000`; `Unfunded CC Debt` = `0`; Net Worth `-100.000`. |
| **7** | **Belanja CC Non-Cicilan Rp200.000 (`Operational` hanya Rp50.000 — Over-Budget)** | Dr `Expense: Dining` 200.000<br>Cr `Liability: CC` 200.000 | `Operational`: -50.000 (→ 0)<br>`CC Payment Reserve`: +50.000<br>*(Net Liquid = 0; `Vault` & `Bills` utuh)* | HP → `0` (picu `OPERATIONAL_HP_DEPLETED`); `Unfunded CC Debt` = `200.000 - 50.000 = 150.000`; Net Worth `-200.000`. |
| **8a** | **Settlement CC Rp200.000 — Happy Path (Setelah Realokasi Eksplisit Rp150.000 dari `Vault`)** | Dr `Liability: CC` 200.000<br>Cr `Account: BCA` 200.000 | *(Pra-settlement: `Vault` -150.000, `CC Reserve` +150.000)*<br>`CC Payment Reserve`: -200.000 (→ 0)<br>*(Net Liquid = -200.000)* | Tidak ada potongan HP kedua kali; `CC Liability` = `0`; `Unfunded CC Debt` = `0`; Net Worth netral. |
| **8b** | **Settlement CC Rp200.000 — Non-Blocking Fallback (`CC Reserve` hanya Rp50.000)** | Dr `Liability: CC` 200.000<br>Cr `Account: BCA` 200.000 | `CC Payment Reserve`: -50.000 (→ 0)<br>`Unfunded Deficit`: -150.000<br>*(Net Liquid = -200.000; `Vault` & `Bills` utuh)* | `CC Liability` = `0`; `Unfunded CC Debt` = `0`; memicu `LIQUIDITY_ALLOCATION_DEFICIT` sebesar `150.000`. |
| **9** | **Cicilan PayLater Rp1.200.000 (3x @Rp400.000 pokok + Rp20.000 bunga/bln)** | *Saat disetujui:* Dr `Expense/Asset` 1.200.000 / Cr `Liability: PayLater` 1.200.000.<br>*Bayar bln 1:* Dr `Liability: PayLater` 400.000, Dr `Expense: Interest` 20.000 / Cr `Account: BCA` 420.000 | *Saat disetujui:* Netral (tidak kunci ke `CC Reserve`).<br>*Bayar bln 1:* `Bills Pocket`: -420.000<br>*(Net Liquid = -420.000)* | Pokok tidak dihitung pengeluaran dua kali; bunga Rp20.000 mengurangi Net Worth. |
| **10** | **Bunga Bank Rp12.000 & Biaya Admin Bank Rp15.000 (Saldo Friction Pocket hanya Rp5.000)** | *Bunga:* Dr `Account: BCA` 12.000 / Cr `Income: Interest` 12.000.<br>*Admin:* Dr `Expense: Bank Admin` 15.000 / Cr `Account: BCA` 15.000 | *Bunga:* `Unallocated`: +12.000.<br>*Admin:* `Default Friction Pocket`: -5.000 (→ 0), `Unfunded Deficit`: -10.000 *(Net Liquid = -15.000)* | Admin memicu `FRICTION_DECAY` + `LIQUIDITY_ALLOCATION_DEFICIT` Rp10.000 tanpa menyentuh `Vault`. |
| **11** | **Pinjamkan Uang Rp500.000 → Pelunasan Rp300.000 → Piutang Macet Rp200.000** | *Pinjam:* Dr `Receivable` 500.000 / Cr `Account: BCA` 500.000.<br>*Lunas:* Dr `Account: BCA` 300.000 / Cr `Receivable` 300.000.<br>*Write-off:* Dr `Expense: Bad Debt` 200.000 / Cr `Receivable` 200.000 | *Pinjam:* `Operational`: -500.000.<br>*Lunas:* `Operational`: +300.000.<br>*Write-off:* **Tidak ada perubahan Pocket** *(Net Liquid = 0)* | *Write-off* menurunkan Net Worth `-200.000` tanpa memotong HP lagi. |
| **12** | **Refund Rp80.000 (Siklus Aktif vs Siklus Tertutup) & Cashback Rp10.000** | *Refund:* Dr `Account: GoPay` 80.000 / Cr `Expense: Food` 80.000.<br>*Cashback:* Dr `Account: GoPay` 10.000 / Cr `Income: Cashback` 10.000 | *Refund aktif:* `Operational`: +80.000.<br>*Refund tertutup:* `Unallocated`: +80.000.<br>*Cashback:* `Unallocated`: +10.000 | Refund aktif memulihkan HP; refund tertutup & cashback masuk `Unallocated` tanpa mengubah histori siklus lalu. |

### 5.2 Aturan Koreksi Transaksi (*Active vs Closed Cycle*)
- **Siklus Aktif:** Membuat transaksi `REVERSAL` yang membalik seluruh `ledger_postings` & `pocket_postings` transaksi asal (menggunakan `recorded_at = now()`), diikuti transaksi `REPLACEMENT` dengan nilai benar (`effective_at` tetap tanggal kejadian asli). HP dan `Daily Limit` siklus aktif dihitung ulang otomatis.
- **Siklus Tertutup:** Siklus berstatus `CLOSED` bersifat *immutable*. Koreksi hanya memposting `ADJUSTMENT` selisih saldo rekening dan `Net Worth` pada siklus aktif (`recorded_at = now()`), dengan seluruh selisih likuiditas masuk ke `Unallocated` (atau `Unfunded Deficit` jika negatif) tanpa mengubah HP, XP, atau *Survival Streak* bulan lalu.

---

## 6. Formula HP Engine, Gamifikasi & Literasi Keuangan

### 6.1 Rumus `HP Pool`
Untuk sebuah `HpPool` yang berisi himpunan `Operational Pocket` $P_{op}$:
```text
Remaining_Operational_HP = SUM(balance of p for p in P_op) - Pending_Holds
```
- **Adaptive Mode:**
  ```text
  Effective_Remaining_Days = max(days_until(cycle.target_end_date), 1)
  Daily_Limit = floor(max(Remaining_Operational_HP, 0) / Effective_Remaining_Days)
  ```
  *(Pada `Overtime Mode`, `Effective_Remaining_Days` dikunci di `1` dan UI menampilkan label `Hari Ekstra +N` hingga gaji dikonfirmasi.)*

- **Disciplined / Hardcore Mode:**
  ```text
  Daily_Quota = pool.fixed_daily_allowance_minor
  Daily_Variance = Daily_Quota - Today_Pool_Spending
  ```
  - Jika `Daily_Variance > 0` di akhir hari:
    - Kebijakan `CARRY_FORWARD`: sisa tetap berada di `Operational Pocket` dan ditambahkan ke kuota besok.
    - Kebijakan `SHIELD_SWEEP`: pengguna mengonfirmasi (atau mengaktifkan opsi sweep terjadwal) pemindahan dana nyata `Operational Pocket → Vault` sebesar `Daily_Variance` (`Shield XP`).
  - Jika `Daily_Variance < 0`: memicu `Over-Budget Event` dan *gameplay debuff* visual (bukan transaksi keuangan fiktif).

### 6.2 Sistem XP Sehat (Berbasis Perilaku, Bukan Besar Saldo)
| Perilaku Finansial | Kategori XP | Catatan Guardrail |
| :--- | :--- | :--- |
| Melunasi tagihan dari `Bills Pocket` tepat waktu | **Responsibility XP** | Tidak menghukum tagihan esensial. |
| Menyelesaikan hari di bawah `Daily Limit` / `Daily Quota` | **Survival XP** + *Streak* | Pengeluaran darurat/kesehatan dapat ditandai *Essential* agar tidak terasa mempermalukan. |
| Memindahkan dana ke `Vault` (*Shield Sweep* / tabungan rutin) | **Shield XP** | Menumbuhkan dana darurat. |
| Membayar pokok `Liability` atau melunasi `Unfunded Deficit` | **Recovery XP** | Tidak pernah memberi *buff* saat menambah utang baru. |
| Mencatat transaksi / mengonfirmasi `Transaction Inbox` rutin | **Discipline XP** | Mendorong konsistensi pencatatan. |
| Mencapai target `FinancialGoal` / *End-of-Month Loot Sweep* | **Achievement XP** | Menutup siklus dengan rasa menang. |

---

## 7. State Machines & Lifecycles

### 7.1 `FinancialCycle` State Machine
```mermaid
stateDiagram-v2
    [*] --> DRAFT : Quick Setup / Siapkan Siklus
    DRAFT --> ACTIVE : Payday Distribution dikonfirmasi\n(atau Fixed Horizon dimulai)
    ACTIVE --> OVERTIME : Melewati target_end_date\ndan pemasukan baru belum masuk
    ACTIVE --> CLOSED : Pemasukan siklus baru dikonfirmasi\n(atau user menutup siklus)
    OVERTIME --> CLOSED : Pemasukan terlambat masuk\ndan dikonfirmasi pengguna
    CLOSED --> [*] : Snapshot HP, XP & Streak Immutable
```

### 7.2 `Transaction` & `TransactionInbox` Lifecycle
```mermaid
stateDiagram-v2
    [*] --> CAPTURED : Notifikasi / Import Mutasi / Shortcut
    CAPTURED --> NEEDS_REVIEW : Confidence rendah atau\nbutuh pilihan Pocket
    CAPTURED --> CONFIRMED : User 1-Tap Approve
    NEEDS_REVIEW --> CONFIRMED : User lengkapi Account, Pocket & Kategori
    NEEDS_REVIEW --> DISMISSED : Duplikat / Bukan Transaksi
    [*] --> CONFIRMED : Quick Log Manual
    CONFIRMED --> POSTED : Transaction Engine Commit\n(Ledger + Pocket + Invariant Check)
    POSTED --> REVERSED : Koreksi Siklus Aktif\n(Reversal + Replacement)
    POSTED --> ADJUSTED : Koreksi Siklus Tertutup\n(Delta ke Unallocated Siklus Aktif)
```

### 7.3 Subtipe `Recovery Event` & Alur Persetujuan Eksplisit
```mermaid
flowchart LR
    T1["Operational HP == 0\n(atau CC Over-Budget)"] --> E1["Recovery Event:\nOPERATIONAL_HP_DEPLETED"]
    E1 --> A1["1. Reallocate dari Unallocated / HP Pool lain\n(Eksplisit)"]
    E1 --> A2["2. Break Shield dari Vault\n(Persetujuan + Edukasi)"]
    E1 --> A3["3. Request Party Heal (Phase 3)\n(Tag: Gift vs Loan)"]
    E1 --> A4["4. Cast Debt / Terima Unfunded CC Debt\n(Catat Liability + Konsekuensi)"]

    T2["Unfunded Deficit < 0\n(CC Settlement Fallback /\nAdmin Fee Tak Terdanai)"] --> E2["Recovery Event:\nLIQUIDITY_ALLOCATION_DEFICIT"]
    E2 --> B1["1. Tutup dari Unallocated / Pocket lain\n(Eksplisit)"]
    E2 --> B2["2. Break Shield dari Vault\n(Persetujuan Eksplisit)"]
    E2 --> B3["3. Opt-in Potong dari Payday Distribution Berikutnya\n(Hanya jika user setuju; prioritas sebelum alokasi baru)"]
```

---

## 8. Concurrency Control & Ketahanan Invarian

Untuk mencegah *race condition* (misalnya pengguna menekan *Quick Log* sambil mengonfirmasi item di `Transaction Inbox`, atau dua anggota `Party` di Phase 3 bertransaksi bersamaan):
1. **Per-Owner Scope Serialization:** Setiap operasi *write* di `Transaction Engine` wajib mengunci baris `owner_scopes` terkait (`SELECT ... FOR UPDATE` atau *optimistic concurrency* pada `owner_scopes.version` dengan retry terbatas `[Implementation Choice: PostgreSQL row lock pada owner_scopes untuk backend, atau SQLite IMMEDIATE transaction untuk local-first mobile]`).
2. **Idempotency Key:** Setiap permintaan posting menyertakan `idempotency_key` unik per `Owner Scope` agar retry jaringan atau ketukan ganda tidak pernah menghasilkan transaksi ganda.
3. **Post-Commit Invariant Assertion:** Sebelum transaksi database di-*commit*, domain service memverifikasi:
   - `SUM(ledger_postings DEBIT) == SUM(ledger_postings CREDIT)`
   - `Total Liquid Account Balance == Total User-Managed Pocket Balances + Unfunded Deficit Balance`
   - `Unfunded Deficit Balance <= 0`
   - Jika salah satu gagal, seluruh transaksi di-*rollback* secara atomik.

---

## 9. Acceptance Criteria & Skenario Pengujian Invarian

| Kategori Uji | Skenario | Kondisi Awal | Aksi | Hasil yang Wajib Terpenuhi |
| :--- | :--- | :--- | :--- | :--- |
| **Normal** | Belanja harian lintas rekening (*Pooled Liquidity*) | BCA Rp1.000.000, GoPay Rp500.000 (Total Liquid Rp1.500.000); `Operational` Rp1.000.000, `Vault` Rp500.000. | Belanja makan Rp400.000 pakai GoPay dari `Operational`. | GoPay = Rp100.000; `Operational` = Rp600.000; `Vault` tetap Rp500.000; Invarian `1.100.000 == 1.100.000` lulus. |
| **Normal** | Transfer antar-rekening berbiaya | BCA Rp1.000.000, GoPay Rp0; `Operational` Rp1.000.000. | Transfer BCA → GoPay Rp200.000 + admin Rp2.500. | BCA = Rp797.500, GoPay = Rp200.000; `Default Friction Pocket` turun Rp2.500 (`FRICTION_DECAY`); pokok Rp200.000 netral. |
| **Deficit (CC Over-Budget)** | Gesek CC melebihi `Operational` | BCA Rp5.000.000; `Operational` Rp50.000, `Bills` Rp1.950.000, `Vault` Rp3.000.000, `CC Reserve` Rp0. | Belanja CC non-cicilan Rp200.000. | Transaksi tercatat; `Operational` = Rp0; `CC Reserve` = Rp50.000; `CC Liability` = Rp200.000; derived `Unfunded CC Debt` = Rp150.000; `Vault` & `Bills` utuh; `OPERATIONAL_HP_DEPLETED` terbuka. |
| **Deficit (CC Settlement Fallback)** | Bayar tagihan CC penuh melebihi `CC Reserve` | Lanjutan skenario di atas (`BCA` Rp5.000.000, `CC Reserve` Rp50.000, `CC Liability` Rp200.000). | Auto-debit pelunasan CC Rp200.000 dari BCA tanpa pra-realokasi. | BCA = Rp4.800.000; `CC Liability` = Rp0; `Unfunded CC Debt` = Rp0; `CC Reserve` = Rp0; `Unfunded Deficit` = `-150.000`; `Vault` & `Bills` utuh; Invarian `4.800.000 == 4.950.000 + (-150.000)` lulus; `LIQUIDITY_ALLOCATION_DEFICIT` terbuka. |
| **Deficit Recovery** | Pemulihan via Payday Distribution (Opt-in) | `Unfunded Deficit` = `-150.000`, `payday_deficit_recovery_opt_in = true`. | Gajian masuk Rp5.000.000. | Rp150.000 pertama menutup `Unfunded Deficit` → `0`; sisa Rp4.850.000 didistribusikan ke Pocket baru. Jika opt-in `false`, sistem meminta persetujuan eksplisit terlebih dahulu. |
| **Correction (Active)** | Salah ketik nominal di siklus aktif | Siklus `ACTIVE`; belanja tercatat Rp500.000 (seharusnya Rp50.000). | Koreksi transaksi. | Posting `REVERSAL` (-500.000) + `REPLACEMENT` (+50.000); `recorded_at` = sekarang, `effective_at` = tanggal asli; HP & `Daily Limit` siklus aktif naik Rp450.000. |
| **Correction (Closed)** | Koreksi transaksi bulan lalu | Siklus lalu `CLOSED`; selisih salah catat +Rp100.000. | Koreksi transaksi. | Snapshot HP/XP/Streak siklus lalu tidak berubah; jurnal `ADJUSTMENT` +Rp100.000 menambah saldo rekening, `Unallocated` siklus aktif, dan `Net Worth`. |
| **Concurrency** | Dua transaksi simultan pada `Owner Scope` yang sama | `Operational` Rp100.000, BCA Rp500.000. | Request A (belanja Rp80.000) dan Request B (belanja Rp80.000) masuk bersamaan. | Serialisasi per `owner_scope_id` memproses A lalu B secara berurutan; tidak ada *lost update*; B melihat sisa `Operational` Rp20.000 (bukan Rp100.000); invarian tetap 100% seimbang. |
| **Anti Double Counting** | Pembelian & valuasi `AssetHolding` | BCA Rp3.000.000; `Investment Pocket` Rp2.000.000, `Vault` Rp1.000.000. | Beli emas Rp2.000.000, lalu update valuasi manual ke Rp2.250.000. | `Investment Pocket` = Rp0; `AssetHolding` cost = Rp2.000.000, valuation = Rp2.250.000, `Unrealized Gain` = +Rp250.000; `Net Worth` = `1.000.000 (BCA) + 2.250.000 (Emas) = 3.250.000` (bukan Rp4.250.000). |

---

## 10. Catatan `Implementation Choice` (Terbuka untuk Tim Teknis)
Keputusan berikut sengaja ditandai sebagai *implementation choice* yang mudah diubah tanpa memengaruhi kontrak domain:
- **Stack Mobile & Backend:** Flutter atau React Native untuk cross-platform mobile; PostgreSQL untuk backend ledger atau arsitektur *local-first* SQLite + sinkronisasi server.
- **Representasi Penyimpanan `Unfunded Deficit`:** Dapat berupa kolom khusus pada tabel `owner_scope_liquidity_state` atau baris terproteksi pada `pocket_postings` dengan `target_type = UNFUNDED_DEFICIT`.
- **Skema Otentikasi & Sinkronisasi Offline:** Mekanisme queue offline dan resolusi konflik untuk `Quick Log` tanpa internet sebelum masuk ke `Transaction Engine`.
