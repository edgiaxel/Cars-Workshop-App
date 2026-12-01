import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_typography.dart';
import '../../data/models/invoice_export_payload.dart';
import '../../data/repositories/invoice_repository.dart';
import '../../services/invoice_export_service.dart';
import 'printable_invoice_sheet.dart';

/// Responsive modal dialog that hydrates a live [InvoiceExportPayload] via
/// `get_invoice_export_payload` and lets Admin or Customer export PNG/JPG or Print.
class InvoiceExportPreviewDialog extends ConsumerStatefulWidget {
  const InvoiceExportPreviewDialog({
    super.key,
    required this.invoiceId,
    this.invoiceNumber,
    this.repository,
    this.initialPayload,
    this.exportService,
  });

  final String invoiceId;
  final String? invoiceNumber;
  final IInvoiceRepository? repository;
  final InvoiceExportPayload? initialPayload;
  final InvoiceExportService? exportService;

  static Future<void> show(
    BuildContext context, {
    required String invoiceId,
    String? invoiceNumber,
    IInvoiceRepository? repository,
    InvoiceExportPayload? initialPayload,
    InvoiceExportService? exportService,
  }) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => InvoiceExportPreviewDialog(
        invoiceId: invoiceId,
        invoiceNumber: invoiceNumber,
        repository: repository,
        initialPayload: initialPayload,
        exportService: exportService,
      ),
    );
  }

  @override
  ConsumerState<InvoiceExportPreviewDialog> createState() =>
      _InvoiceExportPreviewDialogState();
}

class _InvoiceExportPreviewDialogState
    extends ConsumerState<InvoiceExportPreviewDialog> {
  final GlobalKey _boundaryKey = GlobalKey();

  bool _isLoading = false;
  bool _isExporting = false;
  String? _activeActionLabel;
  String? _errorMessage;
  InvoiceExportPayload? _payload;

  IInvoiceRepository get _repo =>
      widget.repository ?? ref.read(invoiceRepositoryProvider);

  InvoiceExportService get _exportService =>
      widget.exportService ?? ref.read(invoiceExportServiceProvider);

  @override
  void initState() {
    super.initState();
    if (widget.initialPayload != null) {
      _payload = widget.initialPayload;
    } else {
      _loadPayload();
    }
  }

  Future<void> _loadPayload() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _repo.fetchInvoiceExportPayload(widget.invoiceId);
    if (!mounted) return;

    result.when(
      success: (payload) {
        setState(() {
          _payload = payload;
          _isLoading = false;
        });
      },
      failure: (exception) {
        setState(() {
          _errorMessage = exception.message;
          _isLoading = false;
        });
      },
    );
  }

  void _showFeedbackSnackBar(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppColors.danger : AppColors.success,
        ),
      );
  }

  Future<void> _handleExportPng() async {
    final payload = _payload;
    if (payload == null || _isExporting) return;

    setState(() {
      _isExporting = true;
      _activeActionLabel = 'Exporting PNG...';
    });

    try {
      final resultMessage = await _exportService.exportPng(
        _boundaryKey,
        payload.invoiceNumber,
      );
      if (!mounted) return;
      _showFeedbackSnackBar(resultMessage);
    } catch (e) {
      if (!mounted) return;
      _showFeedbackSnackBar('PNG export failed: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _activeActionLabel = null;
        });
      }
    }
  }

  Future<void> _handleExportJpg() async {
    final payload = _payload;
    if (payload == null || _isExporting) return;

    setState(() {
      _isExporting = true;
      _activeActionLabel = 'Exporting JPG...';
    });

    try {
      final resultMessage = await _exportService.exportJpg(
        _boundaryKey,
        payload.invoiceNumber,
      );
      if (!mounted) return;
      _showFeedbackSnackBar(resultMessage);
    } catch (e) {
      if (!mounted) return;
      _showFeedbackSnackBar('JPG export failed: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _activeActionLabel = null;
        });
      }
    }
  }

  Future<void> _handlePrint() async {
    final payload = _payload;
    if (payload == null || _isExporting) return;

    setState(() {
      _isExporting = true;
      _activeActionLabel = 'Preparing print layout...';
    });

    try {
      final printed = await _exportService.printInvoice(
        _boundaryKey,
        payload.invoiceNumber,
      );
      if (!mounted) return;
      if (printed) {
        _showFeedbackSnackBar(
          'Print job prepared for ${payload.invoiceNumber}.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      _showFeedbackSnackBar('Print failed: $e', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _isExporting = false;
          _activeActionLabel = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final isCompact = screenSize.width < 600;
    final displayNumber =
        _payload?.invoiceNumber ?? widget.invoiceNumber ?? widget.invoiceId;

    return Dialog(
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      insetPadding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 24,
        vertical: isCompact ? 12 : 24,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 920,
          maxHeight: screenSize.height * 0.9,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, isDark, displayNumber),
            const Divider(height: 1),
            if (_isExporting) ...[
              LinearProgressIndicator(
                minHeight: 3,
                color: AppColors.accentRed,
                backgroundColor:
                    isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.space16,
                  vertical: 6,
                ),
                child: Text(
                  _activeActionLabel ?? 'Processing...',
                  style: AppTypography.telemetrySmall(
                    color: AppColors.accentRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            Expanded(child: _buildBody(isDark)),
            const Divider(height: 1),
            _buildActionsBar(context, isDark),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    String displayNumber,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.receipt_long, color: AppColors.accentRed, size: 22),
          const SizedBox(width: AppSpacing.space8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INVOICE PREVIEW & EXPORT',
                  style: AppTypography.headlineSmall(
                    color: isDark
                        ? AppColors.textPrimaryDark
                        : AppColors.graphitePrimary,
                  ),
                ),
                Text(
                  displayNumber,
                  style: AppTypography.telemetrySmall(
                    color: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close Preview',
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            icon: const Icon(Icons.close),
            onPressed: _isExporting ? null : () => Navigator.pop(context),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(bool isDark) {
    if (_isLoading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: AppColors.accentRed),
              const SizedBox(height: AppSpacing.space12),
              Text(
                'Loading official invoice layout...',
                style: AppTypography.bodySmall(
                  color: isDark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.danger, size: 42),
              const SizedBox(height: AppSpacing.space12),
              Text(
                'Failed to load invoice export payload',
                style: AppTypography.headlineSmall(
                  color: isDark
                      ? AppColors.textPrimaryDark
                      : AppColors.graphitePrimary,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.space8),
              Text(
                _errorMessage!,
                style: AppTypography.bodySmall(color: AppColors.danger),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.space16),
              FilledButton.icon(
                key: const Key('btn_retry_export_payload'),
                onPressed: _loadPayload,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('RETRY'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentRed,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(120, 44),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final payload = _payload;
    if (payload == null) {
      return const SizedBox.shrink();
    }

    return Container(
      color: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      padding: const EdgeInsets.all(AppSpacing.space8),
      child: InteractiveViewer(
        minScale: 0.5,
        maxScale: 3.0,
        child: SingleChildScrollView(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: Container(
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.14),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: PrintableInvoiceSheet(
                  payload: payload,
                  boundaryKey: _boundaryKey,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionsBar(BuildContext context, bool isDark) {
    final canExport = !_isLoading && !_isExporting && _payload != null;

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.space12),
      child: Align(
        alignment: Alignment.centerRight,
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.end,
          children: [
            OutlinedButton.icon(
              key: const Key('btn_export_png'),
              onPressed: canExport ? _handleExportPng : null,
              icon: _isExporting && (_activeActionLabel?.contains('PNG') ?? false)
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.image_outlined, size: 18),
              label: const Text('EXPORT PNG'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('btn_export_jpg'),
              onPressed: canExport ? _handleExportJpg : null,
              icon: _isExporting && (_activeActionLabel?.contains('JPG') ?? false)
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.photo_outlined, size: 18),
              label: const Text('EXPORT JPG'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(44, 44),
                foregroundColor: isDark
                    ? AppColors.textPrimaryDark
                    : AppColors.graphitePrimary,
              ),
            ),
            FilledButton.icon(
              key: const Key('btn_print_invoice'),
              onPressed: canExport ? _handlePrint : null,
              icon: _isExporting && (_activeActionLabel?.contains('print') ?? false)
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.print, size: 18),
              label: const Text('PRINT'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 44),
                backgroundColor: AppColors.accentRed,
                foregroundColor: Colors.white,
              ),
            ),
            TextButton(
              key: const Key('btn_close_export_preview'),
              onPressed: _isExporting ? null : () => Navigator.pop(context),
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
              ),
              child: const Text('CLOSE'),
            ),
          ],
        ),
      ),
    );
  }
}
