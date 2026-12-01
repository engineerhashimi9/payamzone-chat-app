import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../database/chat_data.dart';

/// Prompts for confirmation, clears the active session, and returns to `/welcome`.
Future<void> confirmAndLogout(BuildContext context) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Log out?'),
      content: const Text('You will need to sign in again to continue.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Log out'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;

  await context.read<ChatData>().logout();
  if (!context.mounted) return;

  Navigator.pushNamedAndRemoveUntil(context, '/welcome', (route) => false);
}
