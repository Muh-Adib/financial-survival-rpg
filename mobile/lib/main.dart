import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const FsrFoundationApp());
}

@immutable
class FoundationShellState {
  const FoundationShellState({
    required this.keystoreMode,
    required this.sqlCipherVersion,
    required this.encryptedReplicaReady,
    required this.pendingOutboxCount,
    required this.keyLossDetected,
    required this.deviceExecutionBlocked,
  });

  const FoundationShellState.initialUnverified()
    : keystoreMode = 'ThisDeviceOnly (resetOnError=false)',
      sqlCipherVersion = 'Menunggu verifikasi perangkat fisik (B03b)',
      encryptedReplicaReady = false,
      pendingOutboxCount = 0,
      keyLossDetected = false,
      deviceExecutionBlocked = true;

  final String keystoreMode;
  final String sqlCipherVersion;
  final bool encryptedReplicaReady;
  final int pendingOutboxCount;
  final bool keyLossDetected;
  final bool deviceExecutionBlocked;
}

class FsrFoundationApp extends StatelessWidget {
  const FsrFoundationApp({
    super.key,
    this.initialState = const FoundationShellState.initialUnverified(),
    this.onConfirmWipeAndRebootstrap,
  });

  final FoundationShellState initialState;
  final VoidCallback? onConfirmWipeAndRebootstrap;

  // WCAG 2.1 AA high-contrast natural palette (>= 4.5:1 contrast)
  static const Color _bgSurface = Color(0xFFF6F8F5);
  static const Color _cardSurface = Color(0xFFFFFFFF);
  static const Color _inkPrimary = Color(0xFF121A16);
  static const Color _inkSecondary = Color(0xFF33443C);
  static const Color _forestEmerald = Color(0xFF165B44);
  static const Color _warningAmberText = Color(0xFF6B3E00);
  static const Color _warningAmberBg = Color(0xFFFFF4E0);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Financial Survival RPG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: _bgSurface,
        colorScheme: const ColorScheme.light(
          primary: _forestEmerald,
          onPrimary: Colors.white,
          surface: _cardSurface,
          onSurface: _inkPrimary,
        ),
      ),
      home: _FoundationStatusPage(
        state: initialState,
        onConfirmWipeAndRebootstrap: onConfirmWipeAndRebootstrap,
      ),
    );
  }
}

class _FoundationStatusPage extends StatelessWidget {
  const _FoundationStatusPage({
    required this.state,
    required this.onConfirmWipeAndRebootstrap,
  });

  final FoundationShellState state;
  final VoidCallback? onConfirmWipeAndRebootstrap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: FsrFoundationApp._forestEmerald,
        foregroundColor: Colors.white,
        title: const Text('Fondasi Keamanan Lokal (W1-02)'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _StatusCard(
                icon: Icons.vpn_key_outlined,
                title: 'Brankas Kunci Perangkat',
                value: state.keystoreMode,
                detail: 'Kunci SQLCipher 256-bit disimpan lokal tanpa cadangan cloud.',
              ),
              const SizedBox(height: 12),
              _StatusCard(
                icon: state.encryptedReplicaReady
                    ? Icons.lock_outline
                    : Icons.hourglass_top_outlined,
                title: 'Antrean Offline Terenkripsi (Bukan Ledger Resmi)',
                value: state.encryptedReplicaReady
                    ? 'Aktif (${state.pendingOutboxCount} draf tertunda) • SQLCipher ${state.sqlCipherVersion}'
                    : 'Terkunci • ${state.sqlCipherVersion}',
                detail: 'Catatan saldo resmi tetap divalidasi oleh server Rust + PostgreSQL.',
              ),
              if (state.deviceExecutionBlocked) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: FsrFoundationApp._warningAmberBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: FsrFoundationApp._warningAmberText,
                    ),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.phonelink_off_outlined,
                        color: FsrFoundationApp._warningAmberText,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Gate B03b / ENV-DEVICE-01: Uji runtime Android fisik belum dijalankan di runner ini.',
                          style: TextStyle(
                            color: FsrFoundationApp._warningAmberText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (state.keyLossDetected) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: FsrFoundationApp._cardSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: FsrFoundationApp._inkPrimary),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Kunci perangkat tidak ditemukan. Draf lokal yang belum tersinkron tidak dapat dipulihkan tanpa ekspor terenkripsi Anda.',
                        style: TextStyle(color: FsrFoundationApp._inkPrimary),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: FilledButton.icon(
                          key: const Key('confirm_wipe_rebootstrap_button'),
                          onPressed: onConfirmWipeAndRebootstrap ?? () {},
                          icon: const Icon(Icons.refresh_outlined),
                          label: const Text('Hapus Lokal & Sinkron Ulang'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FsrFoundationApp._cardSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD0DBD4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: FsrFoundationApp._forestEmerald),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: FsrFoundationApp._inkPrimary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: const TextStyle(
                    color: FsrFoundationApp._forestEmerald,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(color: FsrFoundationApp._inkSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
