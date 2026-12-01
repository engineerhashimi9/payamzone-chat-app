import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';

import '../theme/app_theme.dart';
import '../utils/message_utils.dart';

/// Pill header separating messages from different calendar days.
class DateSeparatorChip extends StatelessWidget {
  final String label;

  const DateSeparatorChip({super.key, required this.label});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: palette.surfaceCard,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: palette.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: palette.textSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Chat message bubble supporting sender grouping, delivery status, and long-press copy.
class MessageBubble extends StatelessWidget {
  final String messageText;
  final String sender;
  final String createdAt;
  final bool isMe;
  final bool showSender;
  final bool compactTop;
  final String deliveryStatus;
  final VoidCallback? onRetry;
  final VoidCallback? onLongPress;

  const MessageBubble({
    super.key,
    required this.messageText,
    required this.sender,
    required this.createdAt,
    required this.isMe,
    this.showSender = true,
    this.compactTop = false,
    required this.deliveryStatus,
    this.onRetry,
    this.onLongPress,
  });

  Widget _buildDeliveryStatus(AppPalette palette) {
    final (
      FaIconData icon,
      String label,
      Color color,
    ) = switch (deliveryStatus) {
      'pending' => (
        FontAwesomeIcons.clock,
        'Pending',
        palette.sentBubbleText.withValues(alpha: 0.85),
      ),
      'sending' => (
        FontAwesomeIcons.arrowsRotate,
        'Sending',
        palette.sentBubbleText.withValues(alpha: 0.85),
      ),
      'failed' => (
        FontAwesomeIcons.circleExclamation,
        'Failed · Retry',
        const Color(0xFFFEE2E2),
      ),
      _ => (
        FontAwesomeIcons.circleCheck,
        'Sent',
        palette.sentBubbleText.withValues(alpha: 0.85),
      ),
    };

    final canRetry = deliveryStatus == 'pending' || deliveryStatus == 'failed';

    return InkWell(
      onTap: canRetry ? onRetry : null,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(scale: animation, child: child),
        ),
        child: Row(
          key: ValueKey(deliveryStatus),
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: TextStyle(fontSize: 10, color: color)),
            const SizedBox(width: 4),
            FaIcon(icon, size: 12, color: color),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final timeLabel = formatMessageTime(createdAt);

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: onLongPress,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.78,
          ),
          margin: EdgeInsets.only(top: compactTop ? 3 : 8, bottom: 2),
          padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
          decoration: BoxDecoration(
            gradient: isMe
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                  )
                : null,
            color: isMe ? null : palette.receivedBubble,
            border: isMe ? null : Border.all(color: palette.border),
            boxShadow: [
              BoxShadow(
                color: isMe
                    ? palette.accent.withValues(
                        alpha: palette.isDark ? 0.16 : 0.22,
                      )
                    : Colors.black.withValues(
                        alpha: palette.isDark ? 0.18 : 0.04,
                      ),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(isMe ? 18 : 5),
              bottomRight: Radius.circular(isMe ? 5 : 18),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (showSender) ...[
                Text(
                  sender,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: palette.accentStrong,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                messageText,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.38,
                  color: isMe
                      ? palette.sentBubbleText
                      : palette.receivedBubbleText,
                ),
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (timeLabel.isNotEmpty)
                    Text(
                      timeLabel,
                      style: TextStyle(
                        color: isMe
                            ? palette.sentBubbleText.withValues(alpha: 0.78)
                            : palette.textSecondary,
                        fontSize: 10.5,
                      ),
                    ),
                  if (isMe) ...[
                    const SizedBox(width: 6),
                    _buildDeliveryStatus(palette),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
