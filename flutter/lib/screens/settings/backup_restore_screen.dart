import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../services/backup_service.dart';
import '../../services/excel_service.dart';
import '../../widgets/dashboard/dashboard_header.dart';

class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  final BackupService _backupService = BackupService();

  bool _isProcessing = false;
  String? _statusMessage;
  String? _lastExportPath;
  bool _isError = false;

  Future<void> _createBackup() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = 'Compressing SQLite database into .dsebackup archive...';
      _lastExportPath = null;
      _isError = false;
    });

    final res = await _backupService.createBackup();
    setState(() {
      _isProcessing = false;
      _isError = !res.success;
      _lastExportPath = res.success ? res.backupFilePath : null;
      _statusMessage = res.success
          ? 'Backup Created Successfully!\nSaved at: ${res.backupFilePath}'
          : 'Backup Error: ${res.message}';
    });
  }

  Future<void> _restoreBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['dsebackup', 'sqlite', 'db', 'zip'],
    );

    if (result == null || result.files.single.path == null) return;

    final filePath = result.files.single.path!;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Restoring database snapshot from $filePath...';
      _lastExportPath = null;
      _isError = false;
    });

    final res = await _backupService.restoreBackup(filePath);
    setState(() {
      _isProcessing = false;
      _isError = !res.success;
      _statusMessage = res.success
          ? 'Database Successfully Restored!\nPlease restart or refresh the application to apply restored state.'
          : 'Restore Error: ${res.message}';
    });
  }

  Future<void> _exportExcelBackup() async {
    setState(() {
      _isProcessing = true;
      _statusMessage = 'Generating Master Excel workbook (.xlsx)...';
      _lastExportPath = null;
      _isError = false;
    });

    final res = await _backupService.exportMasterDatabaseToExcel();
    setState(() {
      _isProcessing = false;
      _isError = !res.success;
      _lastExportPath = res.success ? res.backupFilePath : null;
      _statusMessage = res.success
          ? 'Master Excel Export Created Successfully!\nSaved at: ${res.backupFilePath}'
          : 'Excel Export Error: ${res.message}';
    });
  }

  Future<void> _importExcelBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
    );

    if (result == null || result.files.single.path == null) return;

    final filePath = result.files.single.path!;

    setState(() {
      _isProcessing = true;
      _statusMessage = 'Importing data from Excel workbook $filePath...';
      _lastExportPath = null;
      _isError = false;
    });

    final res = await _backupService.importMasterDatabaseFromExcel(filePath);
    setState(() {
      _isProcessing = false;
      _isError = !res.success;
      _statusMessage = res.message;
    });
  }

  @override
  Widget build(BuildContext context) {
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
                  title: 'Database Backup & Multi-Format Data Management',
                  subtitle: 'DIRECTORATE OF SCHOOL EDUCATION • OFFLINE BACKUPS & EXCEL EXPORT REPOSITORY',
                  contextText: '100% Offline-First Backup System • Export & Import Excel Workbooks (.xlsx) & Database Snapshots (.dsebackup)',
                  statusBadgeText: 'STANDALONE REPOSITORY',
                  statusBadgeColor: AppTheme.successGreen,
                  leadingIcon: const Icon(Icons.cloud_sync_outlined, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 14),

                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: _isError ? Colors.red.shade50 : Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _isError
                            ? Colors.red.shade200
                            : Colors.green.shade200,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isError ? Icons.error_outline : Icons.check_circle,
                          color: _isError ? Colors.red.shade700 : AppTheme.successGreen,
                          size: 22,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: _isError
                                  ? Colors.red.shade900
                                  : AppTheme.primaryNavy,
                            ),
                          ),
                        ),
                        if (_lastExportPath != null && _lastExportPath!.isNotEmpty) ...[
                          const SizedBox(width: 12),
                          ElevatedButton.icon(
                            onPressed: () =>
                                ExcelService.openFileWithSystemDefault(_lastExportPath!),
                            icon: const Icon(Icons.folder_open, size: 16),
                            label: const Text('Open File'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryNavy,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Section 1: Excel Format Operations
                const Text(
                  'Excel Format Operations (.xlsx)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(height: 12),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth > 700;
                    return isWide
                        ? Row(
                            children: [
                              Expanded(child: _buildExcelExportCard()),
                              const SizedBox(width: 16),
                              Expanded(child: _buildExcelImportCard()),
                            ],
                          )
                        : Column(
                            children: [
                              _buildExcelExportCard(),
                              const SizedBox(height: 16),
                              _buildExcelImportCard(),
                            ],
                          );
                  },
                ),
                const SizedBox(height: 24),

                // Section 2: SQLite Compressed Backup Operations
                const Text(
                  'SQLite Database Archive Operations (.dsebackup)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.primaryNavy,
                  ),
                ),
                const SizedBox(height: 12),

                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth > 700;
                    return isWide
                        ? Row(
                            children: [
                              Expanded(child: _buildDbBackupCard()),
                              const SizedBox(width: 16),
                              Expanded(child: _buildDbRestoreCard()),
                            ],
                          )
                        : Column(
                            children: [
                              _buildDbBackupCard(),
                              const SizedBox(height: 16),
                              _buildDbRestoreCard(),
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

  Widget _buildExcelExportCard() {
    return Container(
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.table_chart,
                  color: AppTheme.successGreen,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Export Master Excel (.xlsx)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Generates a multi-sheet Excel workbook containing official 18-column DMS matrix, school directory, and student census data.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _isProcessing ? null : _exportExcelBackup,
              icon: const Icon(Icons.download, size: 16),
              label: Text(
                _isProcessing ? 'Exporting...' : 'Export .xlsx Backup',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExcelImportCard() {
    return Container(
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.teal.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.file_upload_outlined,
                  color: Colors.teal,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Import Data from Excel (.xlsx)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Select an Excel workbook (.xlsx) containing school directory or student census matrices to import/update local database.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _isProcessing ? null : _importExcelBackup,
              icon: const Icon(Icons.upload_file, size: 16),
              label: Text(
                _isProcessing ? 'Importing...' : 'Choose .xlsx File',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal.shade700,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDbBackupCard() {
    return Container(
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primaryNavy.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.backup_outlined,
                  color: AppTheme.primaryNavy,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Export Local Snapshot (.dsebackup)',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Generates a timestamped compressed backup containing your entire offline SQLite database, school directory, student census matrix, and scheme allocations.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _isProcessing ? null : _createBackup,
              icon: const Icon(Icons.download, size: 16),
              label: Text(
                _isProcessing ? 'Creating...' : 'Create .dsebackup File',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryNavy,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDbRestoreCard() {
    return Container(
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.restore_page_outlined,
                  color: Colors.indigo,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Restore Database Snapshot',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textMain,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Select a previously generated .dsebackup file from your local Windows disk to overwrite and restore complete application state.',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textMuted,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton.icon(
              onPressed: _isProcessing ? null : _restoreBackup,
              icon: const Icon(Icons.upload_file, size: 16),
              label: Text(
                _isProcessing ? 'Restoring...' : 'Choose .dsebackup File',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.indigo,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
