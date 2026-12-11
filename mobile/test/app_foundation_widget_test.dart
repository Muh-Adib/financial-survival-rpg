import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fsr_mobile/main.dart';

void main() {
  group('W1-02 Native Foundation Shell Accessibility & Honesty', () {
    testWidgets(
      'shows honest local foundation state without fake Sync v12 or cmd-101',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const FsrFoundationApp(
            initialState: FoundationShellState(
              keystoreMode: 'ThisDeviceOnly (resetOnError=false)',
              sqlCipherVersion: 'pending_device_runtime (B03b)',
              encryptedReplicaReady: false,
              pendingOutboxCount: 0,
              keyLossDetected: false,
              deviceExecutionBlocked: true,
            ),
          ),
        );

        expect(find.textContaining('Sync v12'), findsNothing);
        expect(find.textContaining('cmd-101'), findsNothing);
        expect(
          find.textContaining('pending_device_runtime (B03b)'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Gate B03b / ENV-DEVICE-01'),
          findsOneWidget,
        );
        expect(find.textContaining('ThisDeviceOnly'), findsOneWidget);
      },
    );

    testWidgets(
      'handles 200% text scaling without overflow and keeps >=48px targets',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 640),
              textScaler: TextScaler.linear(2.0),
            ),
            child: const FsrFoundationApp(
              initialState: FoundationShellState(
                keystoreMode: 'ThisDeviceOnly (resetOnError=false)',
                sqlCipherVersion: '4.10.0',
                encryptedReplicaReady: true,
                pendingOutboxCount: 1,
                keyLossDetected: true,
                deviceExecutionBlocked: true,
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final wipeButton = find.byKey(
          const Key('confirm_wipe_rebootstrap_button'),
        );
        expect(wipeButton, findsOneWidget);
        final size = tester.getSize(wipeButton);
        expect(size.height, greaterThanOrEqualTo(48.0));
        expect(size.width, greaterThanOrEqualTo(48.0));
      },
    );
  });
}
