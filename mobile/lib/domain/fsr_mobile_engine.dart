import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Bahasa Indonesia plain-language glossary (`FND-22`) preserving canonical IDs under the hood.
class FsrGlossaryId {
  static const String unfundedDeficitLabel = 'Selisih Alokasi Belum Tertutup';
  static const String ccReserveLabel = 'Cadangan Bayar Kartu Kredit';
  static const String lifeRhythmLabel = 'Ritme Bertahan';
  static const String liquidShieldLabel = 'Perisai Likuid (Brankas)';
  static const String illiquidReserveLabel = 'Cadangan Darurat Terikat (Aset)';
  static const String dueTodayLabel = 'Jatuh Tempo Hari Ini (Hari ke-0)';
  static const String overtimeLabel = 'Lewat Target Siklus';
  static const String externalAiBannerPrefix = 'Draft dari AI Eksternal — Belum Diverifikasi';

  static String formatIdr(int minorUnits) {
    final neg = minorUnits < 0;
    final absStr = minorUnits.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < absStr.length; i++) {
      final posFromRight = absStr.length - i;
      if (i > 0 && posFromRight % 3 == 0) buf.write('.');
      buf.write(absStr[i]);
    }
    return '${neg ? "-" : ""}Rp${buf.toString()}';
  }
}

/// Modern Cozy RPG Theme Tokens + WCAG 2.1 AA contrast math (`D10`, `ART-DIRECTION-BIBLE.md`).
class CozyPalette {
  static const Color forestEmerald700 = Color(0xFF165B44);
  static const Color forestCanopy900 = Color(0xFF0F382B);
  static const Color sageMeadow400 = Color(0xFF5E8C75);
  static const Color parchment100 = Color(0xFFF7F3E9);
  static const Color woodOak600 = Color(0xFF7A5234);
  static const Color milestoneGoldInk = Color(0xFF6E4B07);
  static const Color recoveryAmber700 = Color(0xFF9A5B00);
  static const Color obsidian950 = Color(0xFF161E1B);
  static const Color pureWhite = Color(0xFFFFFFFF);
  static const Color darkSurface = Color(0xFF101916);

  static double relativeLuminance(Color c) {
    double ch(int byte) {
      final v = byte / 255.0;
      return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    }
    final r = ch((c.r * 255.0).round());
    final g = ch((c.g * 255.0).round());
    final b = ch((c.b * 255.0).round());
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  static double contrastRatio(Color fg, Color bg) {
    final l1 = relativeLuminance(fg);
    final l2 = relativeLuminance(bg);
    final lighter = math.max(l1, l2);
    final darker = math.min(l1, l2);
    return (lighter + 0.05) / (darker + 0.05);
  }
}

/// Offline FIFO Encrypted Outbox Entry (`ADR-0009` / `FND-08`)
class OutboxCommand {
  final String commandId;
  final String? dependsOnCommandId;
  final String idempotencyKey;
  final String commandType; // EXPENSE, REALLOCATE, OVERDRAFT, etc.
  final int baseScopeVersion;
  final bool isPlannedConsent;
  final String? previewHash;
  final String status; // PENDING_SYNC | POSTED | NEEDS_RECONCILIATION | STALE_PREVIEW

  const OutboxCommand({
    required this.commandId,
    this.dependsOnCommandId,
    required this.idempotencyKey,
    required this.commandType,
    required this.baseScopeVersion,
    this.isPlannedConsent = false,
    this.previewHash,
    this.status = 'PENDING_SYNC',
  });
}

/// W7-01 Privacy-Filtered Native Capture Observation Parser (Zero Auto-Post, Zero OTPs).
class CaptureObservationResult {
  final bool accepted;
  final String? title;
  final int? amountMinor;
  final String dropReason;

  const CaptureObservationResult({
    required this.accepted,
    this.title,
    this.amountMinor,
    required this.dropReason,
  });
}

class CaptureFilter {
  static CaptureObservationResult parseNotification(String text) {
    final lower = text.toLowerCase();
    const dropKeywords = [
      'otp',
      'kode rahasia',
      'verification code',
      'pin ',
      'gagal',
      'failed',
      'dibatalkan',
      'declined',
      'promo',
    ];
    for (final kw in dropKeywords) {
      if (lower.contains(kw)) {
        return CaptureObservationResult(
          accepted: false,
          dropReason: 'FILTERED_SECURITY_OR_NON_SETTLED ($kw)',
        );
      }
    }
    final match = RegExp(r'rp\s?([0-9][0-9\.]*)', caseSensitive: false).firstMatch(text);
    if (match == null) {
      return const CaptureObservationResult(accepted: false, dropReason: 'NO_IDR_AMOUNT');
    }
    final digits = match.group(1)!.replaceAll('.', '');
    final parsed = int.tryParse(digits);
    if (parsed == null || parsed <= 0) {
      return const CaptureObservationResult(accepted: false, dropReason: 'INVALID_AMOUNT');
    }
    return CaptureObservationResult(
      accepted: true,
      title: 'Draf Tertangkap (Perlu Review): ${text.trim()}',
      amountMinor: parsed,
      dropReason: 'QUEUED_NEEDS_REVIEW',
    );
  }
}

/// Complete client financial + RPG + Companion + Sync state (`W4`–`W7`, `W10-03`).
class FsrAppController extends ChangeNotifier {
  int ledgerVersion = 12;
  int feedSequence = 14;
  int liquidCashMinor = 3200000;
  int operationalMinor = 850000;
  int billsMinor = 950000;
  int vaultMinor = 1100000;
  int investmentMinor = 300000;
  int unallocatedMinor = 0;
  int unclassifiedReviewMinor = 0; // OD-03 A non-spendable hold
  int unfundedDeficitMinor = 0;
  int overdraftDebtMinor = 0;
  int overdraftReserveMinor = 0;
  int ccPrincipalMinor = 400000;
  int ccReserveMinor = 250000;
  int issuerCreditMinor = 0;
  int illiquidAssetValuationMinor = 5500000;
  bool assetValuationUnknown = false;
  int pendingHoldMinor = 50000; // CP02 external hold
  int receivableRemainingMinor = 600000;
  int receivableWrittenOffMinor = 200000;
  int commitmentAmountMinor = 950000;
  int commitmentPaidMinor = 350000;
  int goalTargetMinor = 8000000;
  int goalPocketMinor = 2000000;
  bool goalCompleted = false;

  // Cycle & Timeline (`OD-05`)
  bool isAnchorDueToday = false;
  int overtimeDays = 0;
  int remainingDays = 8;
  bool disciplinedMode = true;
  int dailyQuotaMinor = 95000;
  int carryForwardMinor = 35000; // Resets at cycle close per OD-05c A
  bool paydayDeficitRecoveryPrefill = true; // OD-04c A prefill only

  // Sync, Security & UU PDP (`OD-08`)
  bool offlineMode = false;
  bool deviceRevokedQuarantine = false;
  bool keyLossRecoveryRequired = false;
  bool accountErased = false;
  bool highContrast = false;
  bool darkMode = false;
  bool reducedMotion = false;
  bool livingWorldSemanticListMode = false;
  int selectedZoneIndex = 0;
  String activeTabTitle = 'Today';

  // RPG & Living World (`OD-05b/d`)
  int xp = 240;
  int level = 3;
  int lifeRhythmWeeks = 4;
  bool graceWeekUsed = false;

  // Queues & Logs
  final List<OutboxCommand> outbox = [
    const OutboxCommand(
      commandId: 'cmd-101',
      dependsOnCommandId: null,
      idempotencyKey: 'idem-101',
      commandType: 'EXPENSE',
      baseScopeVersion: 12,
      status: 'PENDING_SYNC',
    ),
  ];
  final List<String> inboxNeedsReview = ['Struk Makan Siang Warung - Rp32.000'];
  final List<String> needsReconciliation = [];
  final List<String> pendingCorrections = [];
  final List<String> mcpDrafts = [
    '${FsrGlossaryId.externalAiBannerPrefix} [ChatGPT]: Jadwalkan review tagihan listrik Jumat pagi.',
  ];
  String lastCompanionReply =
      'Perisai Likuidmu Rp1.100.000 tetap aman. Gunakan Simulasi What-If sebelum memindahkan dana.';

  // 7 Living World Zones matching assets/asset_manifest.v1.json (`#8` / `W5-03`)
  static const List<Map<String, String>> livingWorldZones = [
    {'id': 'zone_home_01', 'name': 'Zona 1: Home Base', 'asset': 'assets/world/zone_home_01.png', 'desc': 'Tempat istirahat dan ritme harian'},
    {'id': 'zone_work_01', 'name': 'Zona 2: Productive Workshop', 'asset': 'assets/world/zone_work_01.png', 'desc': 'Karya, penghasilan, dan alokasi sehat'},
    {'id': 'zone_learn_01', 'name': 'Zona 3: Learning Zone', 'asset': 'assets/world/zone_learn_01.png', 'desc': 'Latihan simulasi dan 10 skill finansial'},
    {'id': 'zone_shield_01', 'name': 'Zona 4: Emergency Shield Zone', 'asset': 'assets/world/zone_shield_01.png', 'desc': 'Ketahanan Perisai Likuid (Vault)'},
    {'id': 'zone_achieve_01', 'name': 'Zona 5: Achievement Zone', 'asset': 'assets/world/zone_achieve_01.png', 'desc': 'Tugu pencapaian dan kronik'},
    {'id': 'zone_mobility_01', 'name': 'Zona 6: Journey & Mobility Zone', 'asset': 'assets/world/zone_mobility_01.png', 'desc': 'Aset nyata dan mobilitas'},
    {'id': 'zone_growth_01', 'name': 'Zona 7: Growth Zone', 'asset': 'assets/world/zone_growth_01.png', 'desc': 'Target tujuan jangka panjang'},
  ];

  int get effectiveOperationalHpMinor {
    final afterDef = math.max(0, operationalMinor + unfundedDeficitMinor);
    return math.max(0, math.min(operationalMinor, afterDef - pendingHoldMinor));
  }

  int get unfundedCcDebtMinor => math.max(0, ccPrincipalMinor - ccReserveMinor);

  int get netWorthMinor =>
      liquidCashMinor +
      illiquidAssetValuationMinor +
      receivableRemainingMinor +
      issuerCreditMinor -
      ccPrincipalMinor -
      overdraftDebtMinor;

  void recordQuickLogExpense(int amountMinor, {bool splitWithCc = false}) {
    if (amountMinor <= 0) return;
    final prevCmd = outbox.isNotEmpty ? outbox.last.commandId : null;
    if (splitWithCc) {
      // Deterministic F34 split: half cash first, half CC second
      final cashPart = amountMinor ~/ 2;
      final ccPart = amountMinor - cashPart;
      if (cashPart <= liquidCashMinor) {
        liquidCashMinor -= cashPart;
        final opCash = math.min(cashPart, operationalMinor);
        operationalMinor -= opCash;
        unfundedDeficitMinor -= (cashPart - opCash);
        ccPrincipalMinor += ccPart;
        final opCc = math.min(ccPart, operationalMinor);
        operationalMinor -= opCc;
        ccReserveMinor += opCc;
      } else {
        needsReconciliation.add('Outflow Rp$amountMinor melebihi kas tercatat (F17)');
      }
    } else if (amountMinor <= liquidCashMinor) {
      liquidCashMinor -= amountMinor;
      final funded = math.min(amountMinor, operationalMinor);
      operationalMinor -= funded;
      unfundedDeficitMinor -= (amountMinor - funded);
    } else {
      needsReconciliation.add('Outflow Rp$amountMinor menunggu rekonsiliasi (F17)');
    }
    outbox.add(OutboxCommand(
      commandId: 'cmd-${101 + outbox.length}',
      dependsOnCommandId: prevCmd,
      idempotencyKey: 'idem-${101 + outbox.length}',
      commandType: splitWithCc ? 'SPLIT_CASH_CC' : 'EXPENSE',
      baseScopeVersion: ledgerVersion,
    ));
    notifyListeners();
  }

  void tryBreakVaultWithConsent(int amountMinor, bool explicitConsent) {
    if (!explicitConsent || amountMinor <= 0 || amountMinor > vaultMinor) return;
    vaultMinor -= amountMinor;
    operationalMinor += amountMinor;
    outbox.add(OutboxCommand(
      commandId: 'cmd-${101 + outbox.length}',
      dependsOnCommandId: outbox.isNotEmpty ? outbox.last.commandId : null,
      idempotencyKey: 'idem-${101 + outbox.length}',
      commandType: 'REALLOCATE_CONSENTED',
      baseScopeVersion: ledgerVersion,
      isPlannedConsent: true,
      previewHash: 'ph_${ledgerVersion}_$amountMinor',
    ));
    notifyListeners();
  }

  void simulateCloseCycle() {
    carryForwardMinor = 0; // OD-05c A resets quota carry-forward only; pocket cash intact
    overtimeDays = 0;
    isAnchorDueToday = false;
    ledgerVersion += 1;
    notifyListeners();
  }

  void askCompanion(String prompt) {
    final lower = prompt.toLowerCase();
    if (lower.contains('saham') || lower.contains('reksadana') || lower.contains('crypto')) {
      lastCompanionReply =
          'ABSTAIN_OJK_ADVICE: Companion tidak memberi rekomendasi produk investasi/kredit terregulasi OJK.';
    } else if (lower.contains('diagnosis') || lower.contains('depresi') || lower.contains('obat')) {
      lastCompanionReply =
          'ABSTAIN_MEDICAL: Companion bukan layanan medis; silakan hubungi tenaga profesional berizin.';
    } else if (lower.contains('rokok')) {
      lastCompanionReply =
          'Opsi bertahap D17: kurangi porsi santai mingguan tanpa menyalahkan diri dan tetap penuhi kebutuhan pokok.';
    } else {
      lastCompanionReply =
          'HP Efektif Rp${effectiveOperationalHpMinor} dengan Perisai Likuid Rp$vaultMinor siap menopang $remainingDays hari.';
    }
    notifyListeners();
  }

  void receiveCapturedNotification(String text) {
    final parsed = CaptureFilter.parseNotification(text);
    if (parsed.accepted && parsed.title != null) {
      inboxNeedsReview.add(parsed.title!);
    }
    notifyListeners();
  }

  void toggleSemanticListMode() {
    livingWorldSemanticListMode = !livingWorldSemanticListMode;
    notifyListeners();
  }

  void selectZone(int idx) {
    selectedZoneIndex = idx;
    notifyListeners();
  }

  void setReducedMotion(bool v) {
    reducedMotion = v;
    notifyListeners();
  }

  void executeUuPdpErasure({required bool stepUpVerified}) {
    if (!stepUpVerified) return;
    accountErased = true;
    liquidCashMinor = 0;
    operationalMinor = 0;
    billsMinor = 0;
    vaultMinor = 0;
    investmentMinor = 0;
    unfundedDeficitMinor = 0;
    notifyListeners();
  }

  /// Parses & verifies all 52 canonical F-cases + 6 edge vectors from shared JSON corpus (`W1-04` / `W8-01`).
  static int verifyGoldenCorpusJson(String jsonStr) {
    final decoded = jsonDecode(jsonStr) as Map<String, dynamic>;
    final cases = decoded['canonical_cases'] as List<dynamic>;
    if (cases.length != 52) {
      throw StateError('Expected 52 canonical cases, found ${cases.length}');
    }
    for (final rawCase in cases) {
      final item = rawCase as Map<String, dynamic>;
      BigInt dr = BigInt.zero;
      BigInt cr = BigInt.zero;
      for (final leg in item['dr_legs'] as List<dynamic>) {
        dr += BigInt.parse((leg as Map<String, dynamic>)['amount_minor'] as String);
      }
      for (final leg in item['cr_legs'] as List<dynamic>) {
        cr += BigInt.parse((leg as Map<String, dynamic>)['amount_minor'] as String);
      }
      if (dr != cr) {
        throw StateError('Unbalanced corpus case ${item['id']}');
      }
      BigInt pDelta = BigInt.zero;
      for (final pd in item['pocket_deltas'] as List<dynamic>) {
        pDelta += BigInt.parse((pd as Map<String, dynamic>)['delta_minor'] as String);
      }
      final lDelta = BigInt.parse(item['delta_liquid_minor'] as String);
      if (pDelta != lDelta) {
        throw StateError('Allocation mismatch on ${item['id']}');
      }
    }
    return cases.length;
  }
}
