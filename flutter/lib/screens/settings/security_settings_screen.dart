import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_theme.dart';
import '../../providers/security_provider.dart';
import '../../widgets/dashboard/dashboard_header.dart';

class SecuritySettingsScreen extends StatefulWidget {
  const SecuritySettingsScreen({super.key});

  @override
  State<SecuritySettingsScreen> createState() => _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState extends State<SecuritySettingsScreen> {
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  String _selectedType = 'pin';
  String? _statusMessage;
  bool _isSuccess = false;
  bool _isLoading = false;

  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    final sec = Provider.of<SecurityProvider>(context, listen: false);
    _selectedType = sec.securityType;
  }

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _handleChangePasscode() async {
    setState(() {
      _statusMessage = null;
      _isSuccess = false;
    });

    final current = _currentController.text.trim();
    final newPass = _newController.text.trim();
    final confirm = _confirmController.text.trim();

    if (current.isEmpty || newPass.isEmpty || confirm.isEmpty) {
      setState(() => _statusMessage = 'Please fill in all required fields.');
      return;
    }

    if (newPass != confirm) {
      setState(() => _statusMessage = 'New passcode and confirmation do not match.');
      return;
    }

    if (_selectedType == 'pin') {
      if (!RegExp(r'^\d{4,8}$').hasMatch(newPass)) {
        setState(() => _statusMessage = 'Numeric PIN must contain between 4 and 8 digits.');
        return;
      }
    } else {
      if (newPass.length < 6) {
        setState(() => _statusMessage = 'Alphanumeric passcode must be at least 6 characters.');
        return;
      }
    }

    setState(() => _isLoading = true);

    final provider = Provider.of<SecurityProvider>(context, listen: false);
    final ok = await provider.changePasscode(current, _selectedType, newPass);

    if (mounted) {
      setState(() {
        _isLoading = false;
        if (ok) {
          _isSuccess = true;
          _statusMessage = 'Security credentials updated and encrypted successfully!';
          _currentController.clear();
          _newController.clear();
          _confirmController.clear();
        } else {
          _isSuccess = false;
          _statusMessage = provider.errorMessage ?? 'Failed to update passcode. Please verify your current passcode.';
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sec = Provider.of<SecurityProvider>(context);

    return Scaffold(
      backgroundColor: AppTheme.bgSlate,
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DashboardHeader(
                  title: 'Application Security & Passcode Configuration',
                  subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • LOCAL ENCRYPTED ACCESS CONTROL',
                  contextText: 'Hardware-Isolated Local Authentication • SHA-256 Passcode Salt & Master Lockout Controls',
                  statusBadgeText: sec.securityType == 'pin' ? 'PIN MODE ACTIVE' : 'PASSCODE MODE ACTIVE',
                  statusBadgeColor: AppTheme.successGreen,
                  leadingIcon: const Icon(Icons.admin_panel_settings_outlined, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 14),

                // 2-Column Responsive Layout
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth > 780;
                    return isWide
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: _buildSecurityGovernancePanel(sec)),
                              const SizedBox(width: 24),
                              Expanded(flex: 6, child: _buildCredentialUpdatePanel()),
                            ],
                          )
                        : Column(
                            children: [
                              _buildSecurityGovernancePanel(sec),
                              const SizedBox(height: 24),
                              _buildCredentialUpdatePanel(),
                            ],
                          );
                  },
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSecurityGovernancePanel(SecurityProvider sec) {
    return Column(
      children: [
        // Card 1: Active Security Mode
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderLight),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.02),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.shield_outlined, color: AppTheme.primaryNavy, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'Active Authentication Governance',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.primaryNavy,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 8),
              _buildGovernanceRow(
                icon: sec.securityType == 'pin' ? Icons.dialpad : Icons.password,
                label: 'Current Mode',
                value: sec.securityType == 'pin' ? 'Numeric PIN (4-8 Digits)' : 'Alphanumeric Passcode',
                color: AppTheme.primaryNavy,
              ),
              _buildGovernanceRow(
                icon: Icons.enhanced_encryption_outlined,
                label: 'Encryption Hash',
                value: 'SHA-256 + Unique Machine Salt',
                color: Colors.teal.shade700,
              ),
              _buildGovernanceRow(
                icon: Icons.stay_current_portrait_outlined,
                label: 'Storage Tier',
                value: 'Local Windows DPAPI / Secure File',
                color: Colors.indigo.shade700,
              ),
              _buildGovernanceRow(
                icon: Icons.cloud_off_outlined,
                label: 'Remote Telemetry',
                value: 'Zero (100% Offline Standalone)',
                color: Colors.green.shade700,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Card 2: Security Best Practices
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Colors.blue.shade50, Colors.indigo.shade50],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.blue.shade200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.blue.shade800, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Security Best Practices',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue.shade900,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildTipItem('Choose a PIN or Passcode known only to authorized Directorate officials.'),
              _buildTipItem('Lock the application when stepping away using the Lock button in the top toolbar or the Alt+L shortcut.'),
              _buildTipItem('No default fallback backdoor exists. Ensure you record your credentials securely.'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCredentialUpdatePanel() {
    return Container(
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.lock_reset, color: AppTheme.primaryNavy, size: 22),
              SizedBox(width: 10),
              Text(
                'Change Security Passcode / PIN',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryNavy,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Requires verification of your current active credentials before establishing new ones.',
            style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 18),
          const Divider(),
          const SizedBox(height: 16),

          // Current Passcode Input
          TextField(
            controller: _currentController,
            obscureText: _obscureCurrent,
            decoration: InputDecoration(
              labelText: 'Current Passcode / PIN',
              hintText: 'Enter your existing credential',
              prefixIcon: const Icon(Icons.key, size: 20),
              suffixIcon: IconButton(
                icon: Icon(_obscureCurrent ? Icons.visibility_off : Icons.visibility, size: 18),
                onPressed: () => setState(() => _obscureCurrent = !_obscureCurrent),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 20),

          // Security Type Segmented Selector
          const Text(
            'Target Security Format:',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppTheme.textMain,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedType = 'pin'),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                    decoration: BoxDecoration(
                      color: _selectedType == 'pin' ? AppTheme.primaryNavy.withOpacity(0.08) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _selectedType == 'pin' ? AppTheme.primaryNavy : AppTheme.borderLight,
                        width: _selectedType == 'pin' ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.dialpad,
                          size: 18,
                          color: _selectedType == 'pin' ? AppTheme.primaryNavy : AppTheme.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Numeric PIN (4-8 Digits)',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedType == 'pin' ? FontWeight.bold : FontWeight.normal,
                            color: _selectedType == 'pin' ? AppTheme.primaryNavy : AppTheme.textMain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() => _selectedType = 'passcode'),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                    decoration: BoxDecoration(
                      color: _selectedType == 'passcode' ? AppTheme.primaryNavy.withOpacity(0.08) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _selectedType == 'passcode' ? AppTheme.primaryNavy : AppTheme.borderLight,
                        width: _selectedType == 'passcode' ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.password,
                          size: 18,
                          color: _selectedType == 'passcode' ? AppTheme.primaryNavy : AppTheme.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Alphanumeric Passcode',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: _selectedType == 'passcode' ? FontWeight.bold : FontWeight.normal,
                            color: _selectedType == 'passcode' ? AppTheme.primaryNavy : AppTheme.textMain,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // New Passcode Input
          TextField(
            controller: _newController,
            obscureText: _obscureNew,
            keyboardType: _selectedType == 'pin' ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(
              labelText: _selectedType == 'pin' ? 'New Numeric PIN (4 to 8 digits)' : 'New Alphanumeric Passcode (min 6 chars)',
              hintText: _selectedType == 'pin' ? 'e.g. 2026' : 'e.g. DsePdy2026!',
              prefixIcon: const Icon(Icons.lock_outline, size: 20),
              suffixIcon: IconButton(
                icon: Icon(_obscureNew ? Icons.visibility_off : Icons.visibility, size: 18),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),

          // Confirm Passcode Input
          TextField(
            controller: _confirmController,
            obscureText: _obscureConfirm,
            keyboardType: _selectedType == 'pin' ? TextInputType.number : TextInputType.text,
            decoration: InputDecoration(
              labelText: 'Confirm New Passcode / PIN',
              hintText: 'Re-enter your new credential',
              prefixIcon: const Icon(Icons.lock_reset, size: 20),
              suffixIcon: IconButton(
                icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility, size: 18),
                onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              border: const OutlineInputBorder(),
            ),
          ),

          // Live Feedback Status Alert
          if (_statusMessage != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: _isSuccess ? Colors.green.shade50 : Colors.red.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _isSuccess ? Colors.green.shade200 : Colors.red.shade200),
              ),
              child: Row(
                children: [
                  Icon(
                    _isSuccess ? Icons.check_circle : Icons.error_outline,
                    color: _isSuccess ? Colors.green.shade700 : Colors.red.shade700,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        color: _isSuccess ? Colors.green.shade900 : Colors.red.shade900,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),

          // Submit Action Button
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: _isLoading ? null : _handleChangePasscode,
              icon: _isLoading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_outlined, size: 18),
              label: Text(
                _isLoading ? 'Updating Credentials...' : 'Update & Encrypt Credentials',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGovernanceRow({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: color,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTipItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.check, size: 14, color: Colors.blue.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: Color(0xFF0F2942), height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
