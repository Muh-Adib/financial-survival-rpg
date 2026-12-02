import 'package:financial_survival_rpg/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shell opens with an honest prototype state', (tester) async {
    await tester.pumpWidget(const FinancialSurvivalApp());
    expect(find.text('Prototipe'), findsOneWidget);
    expect(find.text('Penyimpanan dan transaksi belum diaktifkan.'), findsOneWidget);
    expect(find.textContaining('Rp'), findsNothing);
  });

  testWidgets('navigation exposes pockets, inbox and character sheet', (tester) async {
    await tester.pumpWidget(const FinancialSurvivalApp());
    final navigation = find.byType(NavigationBar);
    await tester.tap(find.descendant(of: navigation, matching: find.text('Pockets')));
    await tester.pumpAndSettle();
    expect(find.text('Rekening dan alokasi belum terhubung ke ledger.'), findsOneWidget);
    await tester.tap(find.descendant(of: navigation, matching: find.text('Inbox')));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada layanan pencatatan transaksi.'), findsOneWidget);
    await tester.tap(find.descendant(of: navigation, matching: find.text('Character')));
    await tester.pumpAndSettle();
    expect(find.text('Character Sheet'), findsOneWidget);
  });
}
