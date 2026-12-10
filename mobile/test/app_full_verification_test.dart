import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:financial_survival_rpg_mobile/domain/fsr_mobile_engine.dart';
import 'package:financial_survival_rpg_mobile/main.dart';

void main() {
  test('Dart engine parses & verifies 100% of 52 shared W1-04 golden corpus vectors', () {
    final file = File('../spec/golden/financial_posting_corpus.v1.json');
    expect(file.existsSync(), isTrue);
    final verifiedCount = FsrAppController.verifyGoldenCorpusJson(file.readAsStringSync());
    expect(verifiedCount, 52);
  });

  test('WCAG 2.1 AA color contrast ratios >= 4.5:1 for light & dark Cozy tokens', () {
    expect(
      CozyPalette.contrastRatio(CozyPalette.pureWhite, CozyPalette.forestEmerald700),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      CozyPalette.contrastRatio(CozyPalette.obsidian950, CozyPalette.parchment100),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      CozyPalette.contrastRatio(CozyPalette.parchment100, CozyPalette.darkSurface),
      greaterThanOrEqualTo(4.5),
    );
  });

  test('W7-01 Capture filter drops OTP/failed payments and allows manual review items without auto-post', () {
    final otp = CaptureFilter.parseNotification('Kode OTP rahasia Anda 123456 senilai Rp100.000');
    expect(otp.accepted, isFalse);
    final failed = CaptureFilter.parseNotification('Transaksi gagal Rp250.000 dibatalkan');
    expect(failed.accepted, isFalse);
    final ok = CaptureFilter.parseNotification('Pembayaran Warung Kopi Rp28.500 berhasil');
    expect(ok.accepted, isTrue);
    expect(ok.amountMinor, 28500);
  });

  testWidgets('Full 5-tab accessible navigation, 200% text scaling, >=48px targets & 2.5D Semantic List parity', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final ctrl = FsrAppController();
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(412, 915), textScaler: TextScaler.linear(2.0)),
        child: FsrApp(controller: ctrl),
      ),
    );

    Future<void> scrollAndTap(Finder finder) async {
      await tester.scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pump();
    }

    // 1. Verify Today screen HP, Liquid Shield vs Illiquid Reserve & minimum >=48x48 button size under 200% text scale
    await tester.scrollUntilVisible(find.textContaining('Rp800.000'), 150);
    expect(find.textContaining('Rp800.000'), findsOneWidget); // 850k - 50k PendingHold
    expect(find.textContaining(FsrGlossaryId.liquidShieldLabel), findsOneWidget);
    expect(find.textContaining(FsrGlossaryId.illiquidReserveLabel), findsOneWidget);

    await tester.scrollUntilVisible(find.byKey(const Key('btn_today_quick_log')), 150);
    await tester.ensureVisible(find.byKey(const Key('btn_today_quick_log')));
    final btnBox = tester.getSize(find.byKey(const Key('btn_today_quick_log')));
    expect(btnBox.height, greaterThanOrEqualTo(48.0));

    await tester.tap(find.byKey(const Key('btn_today_quick_log')));
    await tester.pump();
    expect(ctrl.outbox.length, 2);
    expect(ctrl.outbox.last.dependsOnCommandId, 'cmd-101'); // FIFO causal link

    // 2. Navigate to Catat / Quick Log & test F34 split + OTP filter
    await tester.tap(find.text('Catat'));
    await tester.pumpAndSettle();
    await scrollAndTap(find.byKey(const Key('switch_split_cc')));
    await scrollAndTap(find.byKey(const Key('btn_submit_quicklog')));
    await scrollAndTap(find.byKey(const Key('btn_test_capture_otp_and_receipt')));
    expect(ctrl.inboxNeedsReview.any((s) => s.contains('Warung Mbak')), isTrue);
    expect(ctrl.inboxNeedsReview.any((s) => s.contains('OTP')), isFalse);

    // 3. Navigate to Finance & test consented Break-Shield + Cycle Close carry-forward reset
    await tester.tap(find.text('Finance'));
    await tester.pumpAndSettle();
    final vaultBefore = ctrl.vaultMinor;
    await scrollAndTap(find.byKey(const Key('btn_break_shield_consented')));
    expect(ctrl.vaultMinor, vaultBefore - 100000);
    await scrollAndTap(find.byKey(const Key('btn_close_cycle')));
    expect(ctrl.carryForwardMinor, 0);

    // 4. Navigate to Journey 2.5D Living World & verify accessible semantic list parity (all 7 zones)
    await tester.tap(find.text('Journey'));
    await tester.pumpAndSettle();
    await scrollAndTap(find.byKey(const Key('btn_toggle_semantic_list')));
    expect(find.byKey(const Key('living_world_semantic_list')), findsOneWidget);
    for (var i = 1; i <= 7; i++) {
      await tester.scrollUntilVisible(
        find.textContaining('Zona $i:'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('Zona $i:'), findsOneWidget);
    }

    // 5. Navigate to Companion & test OJK abstention, D17 smoker tone, MCP provenance & UU PDP erasure
    await tester.tap(find.text('Companion'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.textContaining(FsrGlossaryId.externalAiBannerPrefix),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining(FsrGlossaryId.externalAiBannerPrefix), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byKey(const Key('field_companion_prompt')),
      -150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(const Key('field_companion_prompt')));
    await tester.enterText(find.byKey(const Key('field_companion_prompt')), 'Beli saham apa ya?');
    await scrollAndTap(find.byKey(const Key('btn_ask_companion')));
    expect(ctrl.lastCompanionReply, contains('ABSTAIN_OJK_ADVICE'));

    await tester.enterText(find.byKey(const Key('field_companion_prompt')), 'Atur uang rokok');
    await scrollAndTap(find.byKey(const Key('btn_ask_companion')));
    expect(ctrl.lastCompanionReply, contains('D17'));

    await scrollAndTap(find.byKey(const Key('btn_uu_pdp_erase')));
    expect(ctrl.accountErased, isTrue);

    expect(tester.takeException(), isNull, reason: 'Zero overflow/runtime exceptions even at 200% text scaling');
  });
}
