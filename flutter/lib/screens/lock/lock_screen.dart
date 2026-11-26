import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../providers/security_provider.dart';

/// Professional Government UI Palette
abstract final class _GovTheme {
  static const Color bgPrimary = Color(0xFF071426); // Deep Navy Blue
  static const Color bgGradientMid = Color(0xFF0A1B30); // Rich Navy Mid
  static const Color surfaceCard = Color(0xFF10233B); // Dark Blue Surface
  static const Color surfaceElevated = Color(0xFF142B48); // Keypad & Pill Surface
  static const Color surfaceHover = Color(0xFF1A3860); // Keypad Hover State
  static const Color accentGold = Color(0xFFE8B844); // Government Gold
  static const Color accentBlue = Color(0xFF1769AA); // Professional Blue
  static const Color textWhite = Color(0xFFF8FAFC); // Crisp White Typography
  static const Color textSlate = Color(0xFF94A3B8); // Muted Slate Typography
  static const Color errorRed = Color(0xFFEF4444); // Error Red
  static const Color errorBg = Color(0xFF450A0A); // Error Banner Background
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  late final AnimationController _shakeController;
  Timer? _lockoutTimer;

  bool _isObscured = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startLockoutTimerIfNeeded();
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _focusNode.dispose();
    _controller.dispose();
    _lockoutTimer?.cancel();
    super.dispose();
  }

  void _startLockoutTimerIfNeeded() {
    final provider = Provider.of<SecurityProvider>(context, listen: false);
    if (provider.isCurrentlyLockedOut) {
      _lockoutTimer?.cancel();
      _lockoutTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {});
        if (!provider.isCurrentlyLockedOut) {
          timer.cancel();
        }
      });
    }
  }

  void _onKeypadTap(String val) {
    final provider = Provider.of<SecurityProvider>(context, listen: false);
    if (provider.isCurrentlyLockedOut || _isSubmitting) return;

    if (val == 'BACK') {
      if (_controller.text.isNotEmpty) {
        setState(() {
          _controller.text = _controller.text.substring(
            0,
            _controller.text.length - 1,
          );
        });
      }
    } else if (val == 'CLEAR') {
      if (_controller.text.isNotEmpty) {
        setState(() {
          _controller.clear();
        });
      }
    } else {
      // Exactly 4 digits for PIN
      if (_controller.text.length < 4) {
        setState(() {
          _controller.text += val;
        });
      }
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final provider = Provider.of<SecurityProvider>(context, listen: false);
    if (provider.isCurrentlyLockedOut || _isSubmitting) {
      return KeyEventResult.ignored;
    }

    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _onKeypadTap('BACK');
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.escape ||
        event.logicalKey == LogicalKeyboardKey.delete) {
      _onKeypadTap('CLEAR');
      return KeyEventResult.handled;
    } else if (event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      // Only trigger submit if required PIN length (4) is reached
      if (_controller.text.length == 4) {
        _unlock();
      }
      return KeyEventResult.handled;
    }

    final digit = _getDigit(event);
    if (digit != null) {
      _onKeypadTap(digit);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  String? _getDigit(KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      return '0';
    }
    if (key == LogicalKeyboardKey.digit1 || key == LogicalKeyboardKey.numpad1) {
      return '1';
    }
    if (key == LogicalKeyboardKey.digit2 || key == LogicalKeyboardKey.numpad2) {
      return '2';
    }
    if (key == LogicalKeyboardKey.digit3 || key == LogicalKeyboardKey.numpad3) {
      return '3';
    }
    if (key == LogicalKeyboardKey.digit4 || key == LogicalKeyboardKey.numpad4) {
      return '4';
    }
    if (key == LogicalKeyboardKey.digit5 || key == LogicalKeyboardKey.numpad5) {
      return '5';
    }
    if (key == LogicalKeyboardKey.digit6 || key == LogicalKeyboardKey.numpad6) {
      return '6';
    }
    if (key == LogicalKeyboardKey.digit7 || key == LogicalKeyboardKey.numpad7) {
      return '7';
    }
    if (key == LogicalKeyboardKey.digit8 || key == LogicalKeyboardKey.numpad8) {
      return '8';
    }
    if (key == LogicalKeyboardKey.digit9 || key == LogicalKeyboardKey.numpad9) {
      return '9';
    }

    if (event.character != null && RegExp(r'^[0-9]$').hasMatch(event.character!)) {
      return event.character;
    }
    return null;
  }

  void _unlock() async {
    final passcode = _controller.text.trim();
    if (passcode.isEmpty || _isSubmitting) return;

    final provider = Provider.of<SecurityProvider>(context, listen: false);
    if (provider.isCurrentlyLockedOut) return;

    setState(() => _isSubmitting = true);

    final success = await provider.unlock(passcode);

    if (!mounted) return;

    setState(() => _isSubmitting = false);

    if (!success) {
      _shakeController.forward(from: 0.0);
      setState(() {
        _controller.clear();
      });
      _startLockoutTimerIfNeeded();
      _focusNode.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final securityProvider = Provider.of<SecurityProvider>(context);
    final isPin = securityProvider.securityType == 'pin';
    final isLockedOut = securityProvider.isCurrentlyLockedOut;
    final remainingSeconds = securityProvider.remainingLockoutSeconds;

    return Scaffold(
      backgroundColor: _GovTheme.bgPrimary,
      body: LayoutBuilder(
        builder: (context, constraints) {
          // Dynamic sizing for desktop resolutions (e.g. 1686 x 950 vs laptop/small screen)
          final isCompact = constraints.maxHeight < 820;
          final keypadButtonSize = isCompact ? 64.0 : 72.0;
          final cardPaddingV = isCompact ? 28.0 : 36.0;
          final cardPaddingH = constraints.maxWidth < 560 ? 24.0 : 42.0;
          final emblemSize = isCompact ? 68.0 : 78.0;
          final spacingY = isCompact ? 16.0 : 22.0;

          return Focus(
            focusNode: _focusNode,
            autofocus: true,
            onKeyEvent: isPin ? _handleKeyEvent : null,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () => _focusNode.requestFocus(),
              child: Stack(
                children: [
                  // 1a. Actual Puducherry architecture photograph
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/puducherry_architecture_bg.jpg',
                      fit: BoxFit.cover,
                      alignment: Alignment.center,
                      errorBuilder: (ctx, err, st) => Container(
                        color: _GovTheme.bgPrimary,
                      ),
                    ),
                  ),

                  // 1b. Semi-transparent navy overlay — architecture stays clearly visible
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _GovTheme.bgPrimary.withValues(alpha: 0.52),
                            _GovTheme.bgGradientMid.withValues(alpha: 0.38),
                            _GovTheme.bgPrimary.withValues(alpha: 0.58),
                          ],
                          stops: const [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),

                  // 1c. Subtle decorative dot grid + gold/blue waves on top
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _GovernmentOverlayPainter(),
                    ),
                  ),

                  // 2. Centered Authentication Card with Responsive Constraints (560-610px desktop)
                  SafeArea(
                    child: Center(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        padding: EdgeInsets.symmetric(
                          vertical: isCompact ? 20.0 : 32.0,
                          horizontal: 20.0,
                        ),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: 580,
                            minWidth: 320,
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                              // Glassmorphism: dark translucent surface so architecture breathes through edges
                              color: _GovTheme.surfaceCard.withValues(alpha: 0.88),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: _GovTheme.accentGold.withValues(alpha: 0.45),
                                width: 1.4,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.55),
                                  blurRadius: 44,
                                  offset: const Offset(0, 18),
                                ),
                                BoxShadow(
                                  color: _GovTheme.accentBlue.withValues(alpha: 0.14),
                                  blurRadius: 4,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: cardPaddingH,
                              vertical: cardPaddingV,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                // Official Puducherry Government Emblem & Titles
                                _buildGovernmentHeader(
                                  emblemSize: emblemSize,
                                  isCompact: isCompact,
                                ),

                                SizedBox(height: spacingY),

                                // Security Status Pill
                                _buildSecurityPill(isLockedOut: isLockedOut),

                                SizedBox(height: spacingY),

                                // PIN Entry Indicators (4 dots) or Passcode Input
                                if (isPin) ...[
                                  _buildPinDots(),
                                  SizedBox(height: spacingY),
                                  _buildNumericKeypad(
                                    isLockedOut: isLockedOut,
                                    buttonSize: keypadButtonSize,
                                    rowSpacing: isCompact ? 10.0 : 12.0,
                                  ),
                                ] else ...[
                                  _buildPasscodeInput(isLockedOut: isLockedOut),
                                ],

                                // Error Message Banner
                                if (securityProvider.errorMessage != null) ...[
                                  const SizedBox(height: 14),
                                  _buildErrorMessage(securityProvider.errorMessage!),
                                ],

                                SizedBox(height: spacingY),

                                // Primary Unlock Button (Disabled until 4 digits entered)
                                _buildUnlockButton(
                                  isPin: isPin,
                                  isLockedOut: isLockedOut,
                                  remainingSeconds: remainingSeconds,
                                ),

                                SizedBox(height: spacingY),

                                // Official Security Footer
                                _buildFooter(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Official Government Header with Emblem and Hierarchy
  Widget _buildGovernmentHeader({
    required double emblemSize,
    required bool isCompact,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Official Emblem in Refined Gold Ring
        Container(
          width: emblemSize,
          height: emblemSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(
              color: _GovTheme.accentGold.withValues(alpha: 0.85),
              width: 2.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _GovTheme.accentGold.withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipOval(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Image.asset(
                'assets/images/puducherry_govt_logo.png',
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return const Icon(
                    Icons.account_balance_rounded,
                    size: 40,
                    color: _GovTheme.surfaceCard,
                  );
                },
              ),
            ),
          ),
        ),

        SizedBox(height: isCompact ? 12 : 15),

        // Small uppercase gold typography with wide letter spacing
        const Text(
          'GOVERNMENT OF PUDUCHERRY',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.4,
            color: _GovTheme.accentGold,
          ),
        ),

        const SizedBox(height: 4),

        // Bold white department title
        Text(
          'DIRECTORATE OF SCHOOL EDUCATION',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: isCompact ? 16.0 : 17.5,
            fontWeight: FontWeight.bold,
            letterSpacing: 0.6,
            color: _GovTheme.textWhite,
          ),
        ),

        const SizedBox(height: 4),

        // Portal subtitle in muted slate
        const Text(
          'Procurement & Scheme Distribution Portal',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.2,
            color: _GovTheme.textSlate,
          ),
        ),
      ],
    );
  }

  /// Security Status Pill
  Widget _buildSecurityPill({required bool isLockedOut}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: isLockedOut
            ? _GovTheme.errorBg.withValues(alpha: 0.65)
            : _GovTheme.surfaceElevated.withValues(alpha: 0.80),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isLockedOut
              ? _GovTheme.errorRed.withValues(alpha: 0.45)
              : _GovTheme.accentGold.withValues(alpha: 0.32),
          width: 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isLockedOut
                ? Icons.lock_clock_outlined
                : Icons.lock_outline_rounded,
            size: 13,
            color: isLockedOut ? _GovTheme.errorRed : _GovTheme.accentGold,
          ),
          const SizedBox(width: 7),
          Text(
            isLockedOut
                ? 'AUTHENTICATION SUSPENDED'
                : 'ENTER SECURITY PIN',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.1,
              color: isLockedOut ? const Color(0xFFFCA5A5) : _GovTheme.textSlate,
            ),
          ),
        ],
      ),
    );
  }

  /// Four Circular PIN Indicators with Smooth Animation
  Widget _buildPinDots() {
    final enteredCount = _controller.text.length;

    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final offset = math.sin(t * math.pi * 6) * (1 - t) * 12.0;
        return Transform.translate(
          offset: Offset(offset, 0),
          child: child,
        );
      },
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(4, (index) {
          final isFilled = enteredCount > index;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isFilled
                  ? _GovTheme.accentGold
                  : Colors.white.withValues(alpha: 0.05),
              border: Border.all(
                color: isFilled
                    ? const Color(0xFFF3C766)
                    : _GovTheme.textSlate.withValues(alpha: 0.45),
                width: 1.7,
              ),
              boxShadow: isFilled
                  ? [
                      BoxShadow(
                        color: _GovTheme.accentGold.withValues(alpha: 0.50),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
          );
        }),
      ),
    );
  }

  /// 3-Column Numeric Keypad with Circular Buttons & Tactile Feedback
  Widget _buildNumericKeypad({
    required bool isLockedOut,
    required double buttonSize,
    required double rowSpacing,
  }) {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['CLEAR', '0', 'BACK'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: keys.map((row) {
        return Padding(
          padding: EdgeInsets.only(bottom: rowSpacing),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: _KeypadButton(
                  keyLabel: key,
                  size: buttonSize,
                  isDisabled: isLockedOut || _isSubmitting,
                  onTap: () {
                    _focusNode.requestFocus();
                    _onKeypadTap(key);
                  },
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  /// Alternative Passcode Text Field for non-PIN security mode
  Widget _buildPasscodeInput({required bool isLockedOut}) {
    return TextField(
      controller: _controller,
      obscureText: _isObscured,
      autofocus: true,
      enabled: !isLockedOut,
      onSubmitted: (_) => _unlock(),
      style: const TextStyle(
        color: _GovTheme.textWhite,
        fontSize: 16,
        letterSpacing: 2.0,
      ),
      decoration: InputDecoration(
        filled: true,
        fillColor: _GovTheme.surfaceElevated.withValues(alpha: 0.8),
        prefixIcon: const Icon(
          Icons.lock_outline_rounded,
          color: _GovTheme.textSlate,
          size: 20,
        ),
        hintText: 'Enter access passcode',
        hintStyle: TextStyle(
          color: _GovTheme.textSlate.withValues(alpha: 0.5),
          fontSize: 14,
          letterSpacing: 0.5,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: Colors.white.withValues(alpha: 0.14),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(
            color: _GovTheme.accentGold,
            width: 1.5,
          ),
        ),
        suffixIcon: IconButton(
          icon: Icon(
            _isObscured
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
            color: _GovTheme.textSlate,
            size: 20,
          ),
          onPressed: () => setState(() => _isObscured = !_isObscured),
        ),
      ),
    );
  }

  /// Prominent Full-Width Unlock Button
  /// Disabled until the required 4-digit PIN is entered!
  Widget _buildUnlockButton({
    required bool isPin,
    required bool isLockedOut,
    required int remainingSeconds,
  }) {
    // PIN mode requires exactly 4 digits to become enabled
    final isInputComplete = isPin ? _controller.text.length == 4 : _controller.text.isNotEmpty;
    final isEnabled = !isLockedOut && !_isSubmitting && isInputComplete;

    return SizedBox(
      width: double.infinity,
      height: 50,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: isEnabled ? _unlock : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            decoration: BoxDecoration(
              gradient: isLockedOut
                  ? null
                  : (isEnabled
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFF1B73B8),
                            Color(0xFF104A7B),
                          ],
                        )
                      : LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            const Color(0xFF1769AA).withValues(alpha: 0.25),
                            const Color(0xFF10233B).withValues(alpha: 0.45),
                          ],
                        )),
              color: isLockedOut
                  ? _GovTheme.errorBg.withValues(alpha: 0.4)
                  : null,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: isLockedOut
                    ? _GovTheme.errorRed.withValues(alpha: 0.4)
                    : (isEnabled
                        ? _GovTheme.accentGold.withValues(alpha: 0.75)
                        : Colors.white.withValues(alpha: 0.08)),
                width: 1.2,
              ),
              boxShadow: isEnabled
                  ? [
                      BoxShadow(
                        color: _GovTheme.accentBlue.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: _isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: _GovTheme.textWhite,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        isLockedOut
                            ? Icons.timer_outlined
                            : Icons.lock_open_rounded,
                        size: 18,
                        color: isLockedOut
                            ? _GovTheme.errorRed
                            : (isEnabled
                                ? _GovTheme.textWhite
                                : _GovTheme.textSlate.withValues(alpha: 0.45)),
                      ),
                      const SizedBox(width: 9),
                      Text(
                        isLockedOut
                            ? 'LOCKED OUT (${remainingSeconds}s)'
                            : 'UNLOCK APPLICATION',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.3,
                          color: isLockedOut
                              ? const Color(0xFFFCA5A5)
                              : (isEnabled
                                  ? _GovTheme.textWhite
                                  : _GovTheme.textSlate.withValues(alpha: 0.45)),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// Refined Error Message Alert
  Widget _buildErrorMessage(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _GovTheme.errorBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _GovTheme.errorRed.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFFCA5A5),
            size: 16,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFCA5A5),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Official Government Security Footer
  Widget _buildFooter() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(
          color: Colors.white.withValues(alpha: 0.08),
          height: 1,
        ),
        const SizedBox(height: 15),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shield_outlined,
              size: 14,
              color: _GovTheme.accentGold.withValues(alpha: 0.8),
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(
                'Official Government Portal • Secure Local Vault',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w400,
                  letterSpacing: 0.5,
                  color: _GovTheme.textSlate,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Custom Keypad Button with Interactive Hover & Focus Feedback
class _KeypadButton extends StatefulWidget {
  final String keyLabel;
  final double size;
  final bool isDisabled;
  final VoidCallback onTap;

  const _KeypadButton({
    required this.keyLabel,
    required this.size,
    required this.isDisabled,
    required this.onTap,
  });

  @override
  State<_KeypadButton> createState() => _KeypadButtonState();
}

class _KeypadButtonState extends State<_KeypadButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isClear = widget.keyLabel == 'CLEAR';
    final isBack = widget.keyLabel == 'BACK';
    final isSpecial = isClear || isBack;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: MouseRegion(
          cursor: widget.isDisabled
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _isHovered = true),
          onExit: (_) => setState(() => _isHovered = false),
          child: InkWell(
            customBorder: const CircleBorder(),
            hoverColor: Colors.transparent,
            splashColor: _GovTheme.accentGold.withValues(alpha: 0.25),
            highlightColor: _GovTheme.accentBlue.withValues(alpha: 0.15),
            onTap: widget.isDisabled ? null : widget.onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOut,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isSpecial
                    ? (_isHovered
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.transparent)
                    : (_isHovered
                        ? _GovTheme.surfaceHover
                        : _GovTheme.surfaceElevated.withValues(alpha: 0.90)),
                border: Border.all(
                  color: isSpecial
                      ? (_isHovered
                          ? Colors.white.withValues(alpha: 0.2)
                          : Colors.transparent)
                      : (_isHovered
                          ? _GovTheme.accentGold.withValues(alpha: 0.60)
                          : Colors.white.withValues(alpha: 0.10)),
                  width: _isHovered ? 1.5 : 1.0,
                ),
                boxShadow: (_isHovered && !isSpecial)
                    ? [
                        BoxShadow(
                          color: _GovTheme.accentBlue.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              alignment: Alignment.center,
              child: isBack
                  ? Icon(
                      Icons.backspace_outlined,
                      color: _isHovered
                          ? _GovTheme.accentGold
                          : _GovTheme.textSlate,
                      size: 21,
                    )
                  : Text(
                      widget.keyLabel,
                      style: TextStyle(
                        color: isClear
                            ? (_isHovered
                                ? _GovTheme.accentGold
                                : _GovTheme.textSlate)
                            : _GovTheme.textWhite,
                        fontWeight: isClear
                            ? FontWeight.w700
                            : FontWeight.w600,
                        fontSize: isClear ? 11 : 22,
                        letterSpacing: isClear ? 0.9 : 0,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Overlay painter: draws subtle dot grid + gold/blue accent waves on top of the photograph
class _GovernmentOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);

    // Subtle Geometric Dotted Matrix (very faint)
    final dotPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.025)
      ..style = PaintingStyle.fill;

    const double dotSpacing = 38.0;
    for (double x = 16; x < size.width; x += dotSpacing) {
      for (double y = 16; y < size.height; y += dotSpacing) {
        canvas.drawCircle(Offset(x, y), 0.8, dotPaint);
      }
    }

    // Fine Curved Gold Accent Line Near Bottom
    final goldWavePaint = Paint()
      ..color = _GovTheme.accentGold.withValues(alpha: 0.50)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    final goldWave = Path()
      ..moveTo(0, size.height * 0.93)
      ..cubicTo(
        size.width * 0.30,
        size.height * 0.98,
        size.width * 0.68,
        size.height * 0.87,
        size.width,
        size.height * 0.94,
      );
    canvas.drawPath(goldWave, goldWavePaint);

    // Fine Curved Blue Accent Line Near Bottom
    final blueWavePaint = Paint()
      ..color = _GovTheme.accentBlue.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;

    final blueWave = Path()
      ..moveTo(0, size.height * 0.90)
      ..cubicTo(
        size.width * 0.25,
        size.height * 0.85,
        size.width * 0.62,
        size.height * 0.95,
        size.width,
        size.height * 0.88,
      );
    canvas.drawPath(blueWave, blueWavePaint);

    // Thin top gold accent line
    final topLinePaint = Paint()
      ..color = _GovTheme.accentGold.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.06),
      Offset(size.width * 0.92, size.height * 0.06),
      topLinePaint,
    );
    canvas.drawLine(
      Offset(size.width * 0.08, size.height * 0.065),
      Offset(size.width * 0.92, size.height * 0.065),
      Paint()
        ..color = _GovTheme.accentBlue.withValues(alpha: 0.30)
        ..strokeWidth = 0.7
        ..style = PaintingStyle.stroke,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
