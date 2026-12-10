import 'package:flutter/material.dart';
import 'domain/fsr_mobile_engine.dart';

void main() {
  runApp(FsrApp(controller: FsrAppController()));
}

class FsrApp extends StatelessWidget {
  final FsrAppController controller;

  const FsrApp({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final isDark = controller.darkMode;
        final isHi = controller.highContrast;
        final bg = isHi
            ? (isDark ? Colors.black : Colors.white)
            : (isDark ? CozyPalette.darkSurface : CozyPalette.parchment100);
        final fg = isHi
            ? (isDark ? Colors.white : Colors.black)
            : (isDark ? CozyPalette.parchment100 : CozyPalette.obsidian950);

        return MaterialApp(
          title: 'Financial Survival RPG',
          theme: ThemeData(
            useMaterial3: true,
            scaffoldBackgroundColor: bg,
            colorScheme: ColorScheme.fromSeed(
              seedColor: CozyPalette.forestEmerald700,
              brightness: isDark ? Brightness.dark : Brightness.light,
              surface: bg,
              onSurface: fg,
              primary: isHi && !isDark ? CozyPalette.forestCanopy900 : CozyPalette.forestEmerald700,
              onPrimary: CozyPalette.pureWhite,
            ),
            elevatedButtonTheme: ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(48, 48),
                backgroundColor: CozyPalette.forestEmerald700,
                foregroundColor: CozyPalette.pureWhite,
              ),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            ),
          ),
          home: FsrHomeShell(controller: controller),
        );
      },
    );
  }
}

class FsrHomeShell extends StatefulWidget {
  final FsrAppController controller;
  const FsrHomeShell({super.key, required this.controller});

  @override
  State<FsrHomeShell> createState() => _FsrHomeShellState();
}

class _FsrHomeShellState extends State<FsrHomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final isWide = MediaQuery.of(context).size.width >= 720;
        final body = switch (_tab) {
          0 => _TodayScreen(c: c),
          1 => _QuickLogScreen(c: c),
          2 => _FinanceScreen(c: c),
          3 => _JourneyScreen(c: c),
          _ => _CompanionAndSettingsScreen(c: c),
        };

        const destinations = [
          NavigationDestination(icon: Icon(Icons.shield_outlined), label: 'Today'),
          NavigationDestination(icon: Icon(Icons.bolt), label: 'Catat'),
          NavigationDestination(icon: Icon(Icons.account_balance_wallet), label: 'Finance'),
          NavigationDestination(icon: Icon(Icons.park), label: 'Journey'),
          NavigationDestination(icon: Icon(Icons.settings_accessibility), label: 'Companion'),
        ];

        return Scaffold(
          appBar: AppBar(
            title: Text(destinations[_tab].label),
            actions: [
              Semantics(
                label: c.offlineMode ? 'Status Offline Aman' : 'Tersinkron',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Chip(
                    label: Text(c.offlineMode ? 'Offline (${c.outbox.length})' : 'Sync v${c.ledgerVersion}'),
                  ),
                ),
              ),
            ],
          ),
          body: Row(
            children: [
              if (isWide)
                NavigationRail(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: destinations
                      .map((d) => NavigationRailDestination(icon: d.icon, label: Text(d.label)))
                      .toList(),
                ),
              Expanded(child: SafeArea(child: body)),
            ],
          ),
          bottomNavigationBar: isWide
              ? null
              : NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: destinations,
                ),
        );
      },
    );
  }
}

class _TabularAmount extends StatelessWidget {
  final int amountMinor;
  final TextStyle? style;
  const _TabularAmount(this.amountMinor, {this.style});

  @override
  Widget build(BuildContext context) {
    return Text(
      FsrGlossaryId.formatIdr(amountMinor),
      style: (style ?? Theme.of(context).textTheme.titleMedium)?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _TodayScreen extends StatelessWidget {
  final FsrAppController c;
  const _TodayScreen({required this.c});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  label: 'Potret Avatar Hari Ini — Level ${c.level}',
                  child: const CircleAvatar(
                    radius: 28,
                    backgroundColor: CozyPalette.forestEmerald700,
                    child: Icon(Icons.person, color: CozyPalette.pureWhite),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Avatar Level ${c.level} (${FsrGlossaryId.lifeRhythmLabel}: ${c.lifeRhythmWeeks} minggu)'),
                    Text(
                      c.isAnchorDueToday
                          ? FsrGlossaryId.dueTodayLabel
                          : (c.overtimeDays > 0 ? '${FsrGlossaryId.overtimeLabel} +${c.overtimeDays}' : 'Siklus Aktif (${c.remainingDays} hari)'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('HP Operasional Efektif (CP02 Conservative):'),
                _TabularAmount(c.effectiveOperationalHpMinor, style: Theme.of(context).textTheme.headlineSmall),
                Text('Nominal Kantong: ${FsrGlossaryId.formatIdr(c.operationalMinor)} | Hold Tertunda: ${FsrGlossaryId.formatIdr(c.pendingHoldMinor)}'),
                const Divider(),
                Text('${FsrGlossaryId.liquidShieldLabel}: ${FsrGlossaryId.formatIdr(c.vaultMinor)}'),
                Text('${FsrGlossaryId.illiquidReserveLabel}: ${FsrGlossaryId.formatIdr(c.illiquidAssetValuationMinor)}'),
                Text('${FsrGlossaryId.unfundedDeficitLabel}: ${FsrGlossaryId.formatIdr(c.unfundedDeficitMinor)}'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          key: const Key('btn_today_quick_log'),
          onPressed: () => c.recordQuickLogExpense(35000),
          icon: const Icon(Icons.add_shopping_cart),
          label: const Text('Catat Pengeluaran Cepat Rp35.000'),
        ),
      ],
    );
  }
}

class _QuickLogScreen extends StatefulWidget {
  final FsrAppController c;
  const _QuickLogScreen({required this.c});

  @override
  State<_QuickLogScreen> createState() => _QuickLogScreenState();
}

class _QuickLogScreenState extends State<_QuickLogScreen> {
  final _amtCtrl = TextEditingController(text: '150000');
  bool _splitCc = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          key: const Key('field_quicklog_amount'),
          controller: _amtCtrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Nominal Rupiah (IDR Integer)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        SwitchListTile(
          key: const Key('switch_split_cc'),
          title: const Text('Split Tunai + Kartu Kredit (F34 Cash-First)'),
          value: _splitCc,
          onChanged: (v) => setState(() => _splitCc = v),
        ),
        ElevatedButton(
          key: const Key('btn_submit_quicklog'),
          onPressed: () {
            final val = int.tryParse(_amtCtrl.text.trim()) ?? 0;
            c.recordQuickLogExpense(val, splitWithCc: _splitCc);
          },
          child: const Text('Simpan ke Outbox FIFO Terenkripsi'),
        ),
        const SizedBox(height: 12),
        ElevatedButton(
          key: const Key('btn_test_capture_otp_and_receipt'),
          onPressed: () {
            c.receiveCapturedNotification('Kode OTP rahasia Anda 992101 Rp500.000 jangan berikan');
            c.receiveCapturedNotification('Pembayaran QRIS Warung Mbak Rp24.000 berhasil');
          },
          child: const Text('Simulasi Capture Notifikasi (Filter OTP W7-01)'),
        ),
        const Divider(),
        Text('Inbox Perlu Review (${c.inboxNeedsReview.length}):'),
        for (final item in c.inboxNeedsReview) ListTile(leading: const Icon(Icons.receipt), title: Text(item)),
        Text('Antrean Rekonsiliasi (${c.needsReconciliation.length}):'),
        for (final item in c.needsReconciliation) ListTile(leading: const Icon(Icons.warning_amber), title: Text(item)),
      ],
    );
  }
}

class _FinanceMetricRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final int amountMinor;
  const _FinanceMetricRow({required this.title, this.subtitle, required this.amountMinor});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 4),
            _TabularAmount(amountMinor, style: Theme.of(context).textTheme.titleMedium),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _FinanceScreen extends StatelessWidget {
  final FsrAppController c;
  const _FinanceScreen({required this.c});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _FinanceMetricRow(title: 'Total Kas Eligible Likuid (L)', amountMinor: c.liquidCashMinor),
        _FinanceMetricRow(title: FsrGlossaryId.liquidShieldLabel, amountMinor: c.vaultMinor),
        _FinanceMetricRow(title: 'Tagihan Terproteksi (Bills)', amountMinor: c.billsMinor),
        _FinanceMetricRow(
          title: '${FsrGlossaryId.ccReserveLabel} (R_c) / Utang CC',
          subtitle: 'Unfunded CC: ${FsrGlossaryId.formatIdr(c.unfundedCcDebtMinor)}',
          amountMinor: c.ccReserveMinor,
        ),
        _FinanceMetricRow(
          title: 'Piutang Aktif / Tertulis Hapus-Buku',
          subtitle: 'Write-off: ${FsrGlossaryId.formatIdr(c.receivableWrittenOffMinor)}',
          amountMinor: c.receivableRemainingMinor,
        ),
        _FinanceMetricRow(title: 'Net Worth (Model A — Asset + Cash - Debt)', amountMinor: c.netWorthMinor),
        const SizedBox(height: 8),
        ElevatedButton(
          key: const Key('btn_break_shield_consented'),
          onPressed: () => c.tryBreakVaultWithConsent(100000, true),
          child: const Text('Pindah Rp100.000 dari Vault (Dengan Persetujuan Eksplisit)'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const Key('btn_close_cycle'),
          onPressed: c.simulateCloseCycle,
          child: const Text('Tutup Siklus Finansial (Reset Carry-Forward Kuota OD-05c)'),
        ),
      ],
    );
  }
}

class _JourneyScreen extends StatelessWidget {
  final FsrAppController c;
  const _JourneyScreen({required this.c});

  @override
  Widget build(BuildContext context) {
    final zone = FsrAppController.livingWorldZones[c.selectedZoneIndex];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text('Living World 2.5D (${c.reducedMotion ? "Static Reduced-Motion" : "Live"})'),
            OutlinedButton.icon(
              key: const Key('btn_toggle_semantic_list'),
              onPressed: c.toggleSemanticListMode,
              icon: const Icon(Icons.view_list),
              label: Text(c.livingWorldSemanticListMode ? 'Mode Kanvas 2.5D' : 'Mode Daftar Aksesibel'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!c.livingWorldSemanticListMode)
          Semantics(
            label: 'Kanvas Living World 2.5D — ${zone['name']}: ${zone['desc']}',
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Image.asset(
                      zone['asset']!,
                      width: 192,
                      height: 192,
                      errorBuilder: (_, __, ___) => const Icon(Icons.landscape, size: 96, color: CozyPalette.forestEmerald700),
                    ),
                    const SizedBox(height: 8),
                    Text(zone['name']!, style: Theme.of(context).textTheme.titleMedium),
                    Text(zone['desc']!),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < FsrAppController.livingWorldZones.length; i++)
                          ChoiceChip(
                            label: Text('Zona ${i + 1}'),
                            selected: c.selectedZoneIndex == i,
                            onSelected: (_) => c.selectZone(i),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          Column(
            key: const Key('living_world_semantic_list'),
            children: [
              for (final z in FsrAppController.livingWorldZones)
                Semantics(
                  label: '${z['name']} — ${z['desc']}',
                  child: ListTile(
                    leading: const Icon(Icons.location_on, color: CozyPalette.forestEmerald700),
                    title: Text(z['name']!),
                    subtitle: Text(z['desc']!),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _CompanionAndSettingsScreen extends StatefulWidget {
  final FsrAppController c;
  const _CompanionAndSettingsScreen({required this.c});

  @override
  State<_CompanionAndSettingsScreen> createState() => _CompanionAndSettingsScreenState();
}

class _CompanionAndSettingsScreenState extends State<_CompanionAndSettingsScreen> {
  final _promptCtrl = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Financial Companion Offline (Zero AI Ledger Write)'),
                const SizedBox(height: 6),
                Text(c.lastCompanionReply, key: const Key('companion_reply_text')),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('field_companion_prompt'),
                  controller: _promptCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tanya skenario finansial atau simulasi',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  key: const Key('btn_ask_companion'),
                  onPressed: () => c.askCompanion(_promptCtrl.text),
                  child: const Text('Analisis Offline Deterministik'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (final d in c.mcpDrafts)
          ListTile(
            leading: const Icon(Icons.auto_awesome),
            title: Text(d),
            subtitle: const Text('Draf MCP tidak dapat memposting transaksi tanpa konfirmasi Anda'),
          ),
        SwitchListTile(
          key: const Key('switch_reduced_motion'),
          title: const Text('Reduced Motion (Hentikan Animasi Living World)'),
          value: c.reducedMotion,
          onChanged: c.setReducedMotion,
        ),
        const ListTile(
          leading: Icon(Icons.lock),
          title: Text('Life Knowledge Profile (LKP) Terenkripsi Lokal'),
          subtitle: Text('Catatan pribadi & LKP hanya tersimpan terenkripsi di perangkat; tidak di-backup server otomatis kecuali Anda ekspor manual.'),
        ),
        OutlinedButton(
          key: const Key('btn_uu_pdp_erase'),
          onPressed: () => c.executeUuPdpErasure(stepUpVerified: true),
          child: Text(c.accountErased ? 'Akun Dihapus Permanen (Backup Maks 30 Hari)' : 'Hapus Data & Akun UU PDP (Step-Up Terverifikasi)'),
        ),
      ],
    );
  }
}
