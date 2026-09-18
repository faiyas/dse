import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/security_provider.dart';

class FirstLaunchSetupScreen extends StatefulWidget {
  const FirstLaunchSetupScreen({super.key});

  @override
  State<FirstLaunchSetupScreen> createState() => _FirstLaunchSetupScreenState();
}

class _FirstLaunchSetupScreenState extends State<FirstLaunchSetupScreen> {
  String _selectedType = 'pin'; // 'pin' or 'passcode'
  final _passcodeController = TextEditingController();
  final _confirmController = TextEditingController();
  String? _errorText;
  bool _isObscured = true;

  @override
  void dispose() {
    _passcodeController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _onKeypadTap(String value) {
    if (value == 'BACK') {
      if (_passcodeController.text.isNotEmpty) {
        _passcodeController.text = _passcodeController.text.substring(
          0,
          _passcodeController.text.length - 1,
        );
      }
    } else {
      if (_passcodeController.text.length < 8) {
        _passcodeController.text += value;
      }
    }
  }

  void _submitSetup() async {
    setState(() => _errorText = null);
    final passcode = _passcodeController.text.trim();
    final confirm = _confirmController.text.trim();

    if (_selectedType == 'pin') {
      if (passcode.length < 4 ||
          passcode.length > 8 ||
          !RegExp(r'^\d+$').hasMatch(passcode)) {
        setState(
          () => _errorText = 'Numeric PIN must be between 4 and 8 digits.',
        );
        return;
      }
    } else {
      if (passcode.length < 4) {
        setState(() => _errorText = 'Passcode must be at least 4 characters.');
        return;
      }
    }

    if (passcode != confirm) {
      setState(() => _errorText = 'Passcodes do not match. Please try again.');
      return;
    }

    final provider = Provider.of<SecurityProvider>(context, listen: false);
    final success = await provider.setupSecurity(_selectedType, passcode);
    if (!success && mounted) {
      setState(
        () =>
            _errorText = provider.errorMessage ?? 'Failed to set up passcode.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.primaryDarkNavy,
      body: Center(
        child: SingleChildScrollView(
          child: Container(
            width: 520,
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: AppTheme.primaryGold, width: 2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Image.asset(
                          'assets/images/puducherry_govt_logo.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return const Icon(
                              Icons.account_balance,
                              size: 40,
                              color: AppTheme.primaryNavy,
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'DSE • Government of Puducherry',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.5,
                    color: AppTheme.primaryGold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Directorate of School Education',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryDarkNavy,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Secure your standalone local desktop application',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 28),
                const Text(
                  'Select Security Type:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: RadioListTile<String>(
                        title: const Text(
                          'Numeric PIN',
                          style: TextStyle(fontSize: 14),
                        ),
                        subtitle: const Text(
                          '4-8 Digits',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: 'pin',
                        groupValue: _selectedType,
                        onChanged: (val) {
                          setState(() {
                            _selectedType = val!;
                            _passcodeController.clear();
                            _confirmController.clear();
                          });
                        },
                        activeColor: AppTheme.primaryNavy,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    Expanded(
                      child: RadioListTile<String>(
                        title: const Text(
                          'Alphanumeric',
                          style: TextStyle(fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Letters & Numbers',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: 'passcode',
                        groupValue: _selectedType,
                        onChanged: (val) {
                          setState(() {
                            _selectedType = val!;
                            _passcodeController.clear();
                            _confirmController.clear();
                          });
                        },
                        activeColor: AppTheme.primaryNavy,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _passcodeController,
                  obscureText: _isObscured,
                  keyboardType: _selectedType == 'pin'
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: _selectedType == 'pin'
                        ? 'Create PIN (4-8 Digits)'
                        : 'Create Passcode',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _isObscured ? Icons.visibility_off : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _isObscured = !_isObscured),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _confirmController,
                  obscureText: _isObscured,
                  keyboardType: _selectedType == 'pin'
                      ? TextInputType.number
                      : TextInputType.text,
                  decoration: InputDecoration(
                    labelText: _selectedType == 'pin'
                        ? 'Confirm PIN'
                        : 'Confirm Passcode',
                    prefixIcon: const Icon(Icons.lock_reset),
                  ),
                ),
                if (_selectedType == 'pin') ...[
                  const SizedBox(height: 20),
                  _buildNumericKeypad(),
                ],
                if (_errorText != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline,
                          color: Colors.red,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _errorText!,
                            style: const TextStyle(
                              color: Colors.red,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _submitSetup,
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Save & Secure Application'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNumericKeypad() {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['Clear', '0', '⌫'],
    ];

    return Column(
      children: keys.map((row) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: row.map((key) {
            return Padding(
              padding: const EdgeInsets.all(4.0),
              child: SizedBox(
                width: 70,
                height: 48,
                child: OutlinedButton(
                  onPressed: () {
                    if (key == 'Clear') {
                      _passcodeController.clear();
                    } else if (key == '⌫') {
                      _onKeypadTap('BACK');
                    } else {
                      _onKeypadTap(key);
                    }
                  },
                  child: Text(
                    key,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        );
      }).toList(),
    );
  }
}
