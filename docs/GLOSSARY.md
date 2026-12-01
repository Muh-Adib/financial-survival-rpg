# Glossary

Dokumen ini menetapkan **bahasa domain kanonis (*ubiquitous language*)** untuk seluruh produk, spesifikasi teknis, desain UI, dan kode sumber. Setiap istilah memiliki satu makna tunggal. Istilah di bawah `_Avoid_:` tidak boleh digunakan sebagai pengganti pada spesifikasi, schema, maupun antarmuka teknis.

## Ownership & Boundaries

**Owner Scope**: Batas kepemilikan finansial independen (`USER` atau `PARTY`) yang memiliki `Liquidity Pool`, `Virtual Pocket`, `Financial Cycle`, dan `Ledger` terpisah.
_Avoid_: Workspace, tenant, account group

**Party**: Entitas kolaborasi keluarga yang bertindak sebagai `Owner Scope` tersendiri untuk mengelola dana bersama tanpa mencampur likuiditas pribadi anggota.
_Avoid_: Family group, household team, shared wallet

**Party Account**: `Financial Account` yang secara eksklusif ditetapkan untuk menampung dana milik sebuah `Party` dalam sistem, tanpa mengklaim perubahan kepemilikan hukum atas rekening bank.
_Avoid_: Joint account, shared bank

## Layer 1 — Financial Accounts

**Financial Account**: Wadah fisik atau nyata tempat kas, aset likuid, atau kewajiban kredit berada.
_Avoid_: Pocket, wallet, budget bucket

**On-Budget Liquid Account**: `Financial Account` yang menampung dana likuid siap pakai sehari-hari (rekening bank, e-wallet, uang tunai) dan masuk ke dalam `Liquidity Pool`.
_Avoid_: Operational bank, active account

**Off-Budget Account**: `Financial Account` yang menampung dana terkunci, investasi, atau mata uang asing di luar `Liquidity Pool` dan dilacak sebagai kekayaan di `Character Sheet`.
_Avoid_: Savings pocket, vault account

**Liquidity Pool**: Kumpulan seluruh `On-Budget Liquid Account` dalam satu `Owner Scope` yang diperlakukan sebagai satu sumber likuiditas *fungible* untuk menopang seluruh alokasi anggaran.
_Avoid_: Total balance, cash pool, wallet total

## Layer 2 — Virtual Pockets & Allocations

**Virtual Pocket**: Amplop alokasi anggaran buatan pengguna di dalam `Liquidity Pool` yang menentukan tujuan penggunaan dana tanpa memerlukan rekening fisik terpisah.
_Avoid_: Account, sub-account, bank pocket

**Operational Pocket**: `Virtual Pocket` yang menampung anggaran pengeluaran variabel harian dan dapat dihubungkan ke sebuah `HP Pool`.
_Avoid_: Main wallet, spending account, HP account

**Bills Pocket**: `Virtual Pocket` yang menampung dana yang telah dikunci (*Committed Bills*) untuk membayar tagihan rutin dan angsuran cicilan terjadwal.
_Avoid_: Expense pocket, credit card pocket

**Vault**: `Virtual Pocket` terlindungi untuk dana darurat atau tabungan tujuan tertentu yang berada di luar perhitungan HP harian dan tidak boleh dikurangi secara otomatis.
_Avoid_: Shield account, emergency bank, savings account

**Investment Pocket**: `Virtual Pocket` yang menampung alokasi dana kas yang disiapkan untuk membeli instrumen investasi sebelum dikonversi menjadi `AssetHolding`.
_Avoid_: Portfolio, investment asset

**Unallocated**: `Virtual Pocket` sistem untuk menampung kas likuid yang belum diberi tujuan anggaran (termasuk pemasukan baru, bunga rekening, cashback, dan penyesuaian siklus tertutup).
_Avoid_: Leftover cash, free balance, unassigned pool

**CC Payment Reserve**: `Virtual Pocket` khusus penyangga dana yang otomatis menyisihkan alokasi dari pocket sumber saat transaksi kartu kredit non-cicilan dicatat, terpisah dari `Bills Pocket`.
_Avoid_: Credit card bill pocket, CC budget

**Default Friction Pocket**: `Virtual Pocket` yang ditunjuk pada tingkat `Owner Scope` (dengan opsi *override* per rekening) untuk menanggung biaya administrasi bank dan biaya gesekan otomatis.
_Avoid_: Admin pocket, fee account

**Unfunded Deficit**: Alokasi kontra (*contra-allocation*) milik sistem bersaldo nol atau negatif yang mencatat kekurangan pendanaan alokasi aktual agar invarian `Liquidity Pool` tetap seimbang tanpa menyentuh `Vault` atau `Bills` secara diam-diam.
_Avoid_: Negative pocket, overdraft pocket, debt pocket

## Layer 3 — HP Engine & Gameplay

**HP Pool**: Entitas kalkulasi *Health Points* yang mengelompokkan satu atau lebih `Operational Pocket` dalam satu aturan perhitungan batas harian.
_Avoid_: Daily wallet, operational account, budget bar

**Combat Layer**: Lapisan permainan arus kas harian yang merepresentasikan daya tahan pengeluaran pengguna selama satu `Financial Cycle` melalui HP, *Daily Limit*, *Damage*, *Streak*, dan `Recovery Event`.
_Avoid_: Cashflow screen, expense dashboard

**Financial Cycle**: Periode bertahan hidup finansial berbasis jadwal pemasukan (`Anchor Cycle` dengan `Overtime Mode`, atau `Fixed Horizon` untuk penghasilan tidak tetap).
_Avoid_: Budget month, billing period

**Overtime Mode**: Status perpanjangan otomatis `Financial Cycle` ketika tanggal gajian terlewati tetapi pemasukan baru belum diterima dan dikonfirmasi pengguna.
_Avoid_: Grace period, late cycle

**Payday Distribution**: Proses alokasi terstruktur saat pemasukan utama diterima untuk melunasi `Unfunded Deficit` (jika disetujui pengguna) dan membagikan dana ke berbagai `Virtual Pocket`.
_Avoid_: Salary split, income allocation

**Carry-Forward**: Kebijakan pada *Disciplined Mode* di mana sisa jatah harian tetap berada di `Operational Pocket` untuk menambah jatah hari berikutnya.
_Avoid_: Shield sweep, auto-save

**Shield Sweep**: Tindakan memindahkan sisa dana secara nyata dari `Operational Pocket` ke `Vault` sehingga tidak lagi tersedia sebagai HP harian.
_Avoid_: Carry-forward, rollover

**Friction Damage**: Kategori pengurangan HP akibat biaya non-produktif seperti biaya administrasi bank, biaya transfer antar-rekening, atau denda keterlambatan.
_Avoid_: Bank expense, transfer loss

**Recovery Event**: Kondisi pemulihan sadar yang terbagi menjadi subtipe spesifik (`OPERATIONAL_HP_DEPLETED` dan `LIQUIDITY_ALLOCATION_DEFICIT`) dengan opsi tindakan eksplisit sesuai penyebabnya.
_Avoid_: Game over, bankruptcy state, overdraft alert

## Layer 4 — Character Sheet & Wealth

**Character Sheet**: Lapisan neraca kekayaan jangka panjang yang menampilkan `Net Worth`, seluruh `AssetHolding`, `Liability`, piutang, dan progres finansial pengguna tanpa menghitung ulang saldo `Virtual Pocket`.
_Avoid_: Balance sheet tab, total pocket view

**AssetHolding**: Kepemilikan aset non-kas atau *off-budget* (emas, saham, reksadana, deposito, properti, valas) yang melacak *Acquisition Cost*, *Current Valuation*, *Unrealized/Realized Gain/Loss*, dan *Cash Yield*.
_Avoid_: Investment pocket, asset wallet

**Liability**: Kewajiban finansial nyata yang harus dilunasi kepada pihak luar (saldo kartu kredit, pokok cicilan PayLater, pinjaman bank, atau utang personal).
_Avoid_: Negative HP, unfunded deficit

**Unfunded CC Debt**: Metrik turunan (*derived metric*) yang mengukur porsi `Credit Card Liability` yang belum memiliki cadangan kas di `CC Payment Reserve`, bukan merupakan `Liability` tambahan di `Ledger`.
_Avoid_: Extra CC liability, CC deficit account

**Net Worth**: Kekayaan bersih pemilik dalam satu `Owner Scope` yang dihitung dari total nilai seluruh aset nyata dikurangi total `Liability`.
_Avoid_: Total HP, total pockets

## Transaction Engine & Ledger

**Transaction Engine**: Subsistem tunggal yang memproses seluruh aktivitas finansial dan menghasilkan pencatatan jurnal seimbang ke `Ledger` lintas lapisan.
_Avoid_: Expense logger, budget calculator

**Ledger**: Buku besar pencatatan jurnal berganda (*double-entry*) yang bersifat *append-only* sebagai satu-satunya sumber kebenaran (*source of truth*) saldo dan riwayat finansial.
_Avoid_: Transaction list, history table

**Transaction Inbox**: Area penampungan sementara bagi kandidat transaksi dari sumber semi-otomatis (notifikasi, import mutasi, *shortcuts*) sebelum dikonfirmasi pengguna dan diposting ke `Ledger`.
_Avoid_: Pending transactions, draft history
