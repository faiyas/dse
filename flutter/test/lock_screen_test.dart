import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:dse_procurement/providers/security_provider.dart';
import 'package:dse_procurement/screens/lock/lock_screen.dart';

class MockSecurityProvider extends ChangeNotifier implements SecurityProvider {
  final String _securityType = 'pin';
  bool _isUnlocked = false;
  final bool _isCurrentlyLockedOut = false;
  final int _remainingLockoutSeconds = 0;
  String? _errorMessage;
  String? lastEnteredPin;

  @override
  String get securityType => _securityType;
  @override
  bool get isLocked => !_isUnlocked;
  @override
  bool get isCurrentlyLockedOut => _isCurrentlyLockedOut;
  @override
  int get remainingLockoutSeconds => _remainingLockoutSeconds;
  @override
  String? get errorMessage => _errorMessage;

  @override
  Future<bool> unlock(String passcode) async {
    lastEnteredPin = passcode;
    if (passcode == '9565') {
      _isUnlocked = true;
      _errorMessage = null;
      notifyListeners();
      return true;
    } else {
      _errorMessage = 'Invalid PIN entered. Please try again.';
      notifyListeners();
      return false;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('LockScreen renders government header, keypad, and handles 4-digit PIN', (tester) async {
    // Set standard desktop screen dimensions
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockProvider = MockSecurityProvider();

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<SecurityProvider>.value(
          value: mockProvider,
          child: const LockScreen(),
        ),
      ),
    );

    // Verify Government Branding & Typography
    expect(find.text('GOVERNMENT OF PUDUCHERRY'), findsOneWidget);
    expect(find.text('DIRECTORATE OF SCHOOL EDUCATION'), findsOneWidget);
    expect(find.text('Procurement & Scheme Distribution Portal'), findsOneWidget);
    expect(find.text('ENTER SECURITY PIN'), findsOneWidget);
    expect(find.text('UNLOCK APPLICATION'), findsOneWidget);
    expect(find.text('Official Government Portal • Secure Local Vault'), findsOneWidget);

    // Verify keypad digits 1..9, 0, CLEAR, and BACK
    for (int i = 0; i <= 9; i++) {
      expect(find.text('$i'), findsOneWidget);
    }
    expect(find.text('CLEAR'), findsOneWidget);
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);

    // Tap 9, 5, 6, 5
    await tester.tap(find.text('9'));
    await tester.pump();
    await tester.tap(find.text('5'));
    await tester.pump();
    await tester.tap(find.text('6'));
    await tester.pump();
    await tester.tap(find.text('5'));
    await tester.pump();

    // Tap 5 again to verify exactly 4 digits limit
    await tester.tap(find.text('5'));
    await tester.pump();

    // Tap Unlock Application
    await tester.ensureVisible(find.text('UNLOCK APPLICATION'));
    await tester.tap(find.text('UNLOCK APPLICATION'));
    await tester.pumpAndSettle();

    expect(mockProvider.lastEnteredPin, '9565');
    expect(mockProvider.isLocked, false);
  });

  testWidgets('LockScreen CLEAR and BACK actions work correctly', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    final mockProvider = MockSecurityProvider();

    await tester.pumpWidget(
      MaterialApp(
        home: ChangeNotifierProvider<SecurityProvider>.value(
          value: mockProvider,
          child: const LockScreen(),
        ),
      ),
    );

    // Enter 1, 2, 3
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.text('3'));
    await tester.pump();

    // Backspace
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();

    // Clear
    await tester.tap(find.text('CLEAR'));
    await tester.pump();

    // Enter wrong PIN: 1, 1, 1, 1
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();
    await tester.tap(find.text('1'));
    await tester.pump();

    await tester.ensureVisible(find.text('UNLOCK APPLICATION'));
    await tester.tap(find.text('UNLOCK APPLICATION'));
    await tester.pumpAndSettle();

    expect(mockProvider.lastEnteredPin, '1111');
    expect(mockProvider.isLocked, true);
    expect(find.text('Invalid PIN entered. Please try again.'), findsOneWidget);
  });
}
