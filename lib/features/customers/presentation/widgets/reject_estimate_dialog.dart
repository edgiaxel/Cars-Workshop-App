import 'package:flutter/material.dart';
import 'package:pitmate/app/theme/app_colors.dart';
import 'package:pitmate/app/theme/app_spacing.dart';
import 'package:pitmate/app/theme/app_typography.dart';

/// Modal dialog asking the customer for a reason before declining an estimate.
class RejectEstimateDialog extends StatefulWidget {
  const RejectEstimateDialog({super.key});

  @override
  State<RejectEstimateDialog> createState() => _RejectEstimateDialogState();
}

class _RejectEstimateDialogState extends State<RejectEstimateDialog> {
  final _reasonController = TextEditingController();

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        'DECLINE WORK ESTIMATE',
        style: AppTypography.headlineSmall(
          color: AppColors.danger,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Please specify the reason for declining this repair estimate so the service advisor can assist you:',
            style: AppTypography.bodyMedium(),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('field_rejection_reason'),
            controller: _reasonController,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: 'e.g. Total cost exceeds budget / vehicle needed immediately...',
              border: OutlineInputBorder(borderRadius: AppSpacing.roundedSmall),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          style: TextButton.styleFrom(minimumSize: const Size(0, 44)),
          child: const Text('Back'),
        ),
        ElevatedButton(
          key: const Key('btn_confirm_dialog_reject'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
          ),
          onPressed: () => Navigator.of(context).pop(_reasonController.text.trim()),
          child: const Text('Decline Estimate'),
        ),
      ],
    );
  }
}
