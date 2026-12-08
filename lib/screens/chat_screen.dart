import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/empty_state_view.dart';
import '../components/gradient_avatar.dart';
import '../components/message_bubble.dart';
import '../constants.dart';
import '../database/chat_data.dart';
import '../network.dart';
import '../theme/app_theme.dart';
import '../utils/message_utils.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool _isSending = false;
  bool _hasText = false;
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _loadingOlderRequest = false;
  bool _routeInitialized = false;
  bool _hasPerformedInitialScroll = false;
  bool _showScrollToBottom = false;

  int? _currentUserId;
  int? _currentRoomId;
  ChatData? _chatData;
  String? _loadError;
  String? _roomTitle;

  int _lastMessageCount = 0;
  String? _lastNewestMessageKey;
  List<Map<String, dynamic>>? _lastSourceMessages;
  List<Map<String, dynamic>> _sortedMessages = const [];

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chatData ??= context.read<ChatData>();

    if (_routeInitialized) return;
    _routeInitialized = true;

    final arguments = ModalRoute.of(context)?.settings.arguments;
    final routeNetwork = arguments is Map ? arguments['net'] : null;
    final routeRoom = arguments is Map ? arguments['room'] : null;
    final routeRoomTitle = arguments is Map ? arguments['roomName'] : null;

    if (routeNetwork is! Network ||
        routeRoom is! int ||
        routeRoom <= 0 ||
        routeNetwork.getUser() == null) {
      _isLoading = false;
      _loadError = 'Chat opened without an authenticated session.';
      return;
    }

    _currentRoomId = routeRoom;
    _roomTitle = routeRoomTitle is String ? routeRoomTitle : null;
    _currentUserId = routeNetwork.getUser();

    _chatData!.enterRoom(_currentRoomId!);
    _loadMessages(showLoading: false);
  }

  @override
  void dispose() {
    final roomId = _currentRoomId;
    if (roomId != null) {
      _chatData?.leaveRoom(roomId);
    }
    _scrollController.removeListener(_handleScroll);
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;

    if (!_loadingOlderRequest && position.pixels <= 100) {
      _loadOlderMessages();
    }

    final shouldShowJump = position.extentAfter > 220;
    if (shouldShowJump != _showScrollToBottom) {
      setState(() => _showScrollToBottom = shouldShowJump);
    }
  }

  Future<void> _loadOlderMessages() async {
    final roomId = _currentRoomId;
    if (roomId == null || !_scrollController.hasClients) return;

    final chatData = context.read<ChatData>();
    if (!chatData.hasMoreMessages || chatData.isLoadingOlder) return;

    _loadingOlderRequest = true;
    final oldPixels = _scrollController.position.pixels;
    final oldMaxExtent = _scrollController.position.maxScrollExtent;

    try {
      await chatData.loadOlderMessages(roomId);
      if (!mounted) {
        _loadingOlderRequest = false;
        return;
      }

      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (!mounted || !_scrollController.hasClients) return;
          final newMaxExtent = _scrollController.position.maxScrollExtent;
          final newPosition = oldPixels + (newMaxExtent - oldMaxExtent);
          _scrollController.jumpTo(
            newPosition
                .clamp(
                  _scrollController.position.minScrollExtent,
                  _scrollController.position.maxScrollExtent,
                )
                .toDouble(),
          );
        } finally {
          _loadingOlderRequest = false;
        }
      });
    } catch (error) {
      _loadingOlderRequest = false;
      debugPrint('Loading older messages failed: $error');
    }
  }

  Future<void> _loadMessages({bool showLoading = true}) async {
    final roomId = _currentRoomId;
    if (roomId == null) return;

    final chatData = context.read<ChatData>();

    setState(() {
      if (showLoading && _sortedMessages.isEmpty) {
        _isLoading = true;
      }
      _isRefreshing = true;
      _loadError = null;
    });

    try {
      await chatData.loadCachedMessages(roomId);
      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _loadError = null;
      });

      if (!showLoading && chatData.hasInternet == false) {
        return;
      }

      await chatData.syncMessages(roomId);
      if (!mounted) return;

      setState(() => _loadError = null);
    } catch (error) {
      debugPrint('Message synchronization failed: $error');
      if (!mounted) return;

      if (chatData.messages.isEmpty) {
        setState(() => _loadError = 'Unable to load messages.');
      } else if (showLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sync latest messages.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _sendMessage() async {
    final roomId = _currentRoomId;
    final text = _messageController.text.trim();
    if (_isSending || roomId == null || text.isEmpty) return;

    setState(() => _isSending = true);

    try {
      await context.read<ChatData>().queueMessage(roomId, text);
      if (!mounted) return;

      _messageController.clear();
      setState(() => _hasText = false);

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });
    } catch (error) {
      if (!mounted) return;
      debugPrint('Queueing message failed: $error');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your message locally.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  void _jumpToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  List<Map<String, dynamic>> _getSortedMessages(
    List<Map<String, dynamic>> source,
  ) {
    if (identical(source, _lastSourceMessages)) {
      return _sortedMessages;
    }
    _lastSourceMessages = source;
    _sortedMessages = [...source]..sort(compareMessagesChronologically);
    return _sortedMessages;
  }

  String _messageKey(Map<String, dynamic> msg) =>
      (msg['client_message_id'] ?? msg['id']).toString();

  bool _isSameCalendarDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _scheduleAutoScrollIfNeeded(List<Map<String, dynamic>> messages) {
    final newestKey = _messageKey(messages.last);
    final countIncreased = messages.length > _lastMessageCount;
    final newestChanged = newestKey != _lastNewestMessageKey;

    if (!_hasPerformedInitialScroll) {
      _hasPerformedInitialScroll = true;
      _lastMessageCount = messages.length;
      _lastNewestMessageKey = newestKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToBottom();
      });
      return;
    }

    _lastMessageCount = messages.length;
    _lastNewestMessageKey = newestKey;

    if (!_loadingOlderRequest && countIncreased && newestChanged) {
      final wasNearBottom =
          !_scrollController.hasClients ||
          _scrollController.position.extentAfter <= 180;
      if (wasNearBottom) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToBottom();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          icon: const FaIcon(FontAwesomeIcons.arrowLeft, size: 18),
          onPressed: () => Navigator.of(context).pop(),
        ),
        titleSpacing: 0,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: AnimatedRotation(
              turns: (_isLoading || _isRefreshing) ? 1 : 0,
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
              child: const FaIcon(FontAwesomeIcons.arrowsRotate, size: 17),
            ),
            onPressed: (_isLoading || _isRefreshing) ? null : _loadMessages,
          ),
        ],
        title: _ChatRoomHeader(
          roomId: _currentRoomId,
          explicitTitle: _roomTitle,
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.divider),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const _ConnectivityBanner(),
            if (_isRefreshing)
              LinearProgressIndicator(
                minHeight: 2.5,
                color: palette.accent,
                backgroundColor: palette.accentSoft,
              ),
            Expanded(
              child: Stack(
                children: [
                  _buildMessageArea(palette),
                  Positioned(
                    right: 16,
                    bottom: 14,
                    child: AnimatedScale(
                      scale: _showScrollToBottom ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      child: AnimatedOpacity(
                        opacity: _showScrollToBottom ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: FloatingActionButton.small(
                          heroTag: 'jump_to_bottom',
                          tooltip: 'Jump to latest',
                          onPressed: _scrollToBottom,
                          backgroundColor: palette.surfaceElevated,
                          foregroundColor: palette.accentStrong,
                          elevation: 4,
                          child: const Icon(Icons.keyboard_arrow_down_rounded),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _MessageComposer(
              controller: _messageController,
              isSending: _isSending,
              hasText: _hasText,
              onChanged: (value) {
                final nowHasText = value.trim().isNotEmpty;
                if (nowHasText != _hasText) {
                  setState(() => _hasText = nowHasText);
                }
              },
              onSend: _sendMessage,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageArea(AppPalette palette) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_loadError != null) {
      return EmptyStateView(
        icon: FontAwesomeIcons.circleExclamation,
        title: 'Unable to load chat',
        subtitle: _loadError!,
        action: FilledButton(
          onPressed: _loadMessages,
          child: const Text('Retry'),
        ),
      );
    }

    return Selector<
      ChatData,
      ({List<Map<String, dynamic>> messages, bool isLoadingOlder})
    >(
      selector: (_, data) =>
          (messages: data.messages, isLoadingOlder: data.isLoadingOlder),
      builder: (context, slice, _) {
        final messages = _getSortedMessages(slice.messages);
        final isLoadingOlder = slice.isLoadingOlder;

        if (messages.isEmpty) {
          if (_isRefreshing) {
            return const Center(child: CircularProgressIndicator());
          }
          return const EmptyStateView(
            icon: FontAwesomeIcons.comments,
            title: 'No messages yet',
            subtitle: 'Say hello to start the conversation.',
          );
        }

        _scheduleAutoScrollIfNeeded(messages);

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          itemCount: messages.length + (isLoadingOlder ? 1 : 0),
          itemBuilder: (context, index) {
            if (isLoadingOlder && index == 0) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }
            final messageIndex = isLoadingOlder ? index - 1 : index;
            return _buildMessageItem(
              context,
              messages[messageIndex],
              messageIndex > 0 ? messages[messageIndex - 1] : null,
            );
          },
        );
      },
    );
  }

  Widget _buildMessageItem(
    BuildContext context,
    Map<String, dynamic> chatMessage,
    Map<String, dynamic>? previousMessage,
  ) {
    final currentLocalDate = parseServerDateTime(
      chatMessage['created_at'],
    )?.toLocal();
    final previousLocalDate = previousMessage == null
        ? null
        : parseServerDateTime(previousMessage['created_at'])?.toLocal();

    final showDateHeader =
        currentLocalDate != null &&
        (previousLocalDate == null ||
            !_isSameCalendarDay(currentLocalDate, previousLocalDate));

    final authorId = parseIntId(
      chatMessage['author_id'] ?? chatMessage['sender_id'],
    );
    final prevAuthorId = previousMessage == null
        ? null
        : parseIntId(
            previousMessage['author_id'] ?? previousMessage['sender_id'],
          );
    final isMe = authorId != null && authorId == _currentUserId;
    final isGroupedWithPrevious =
        !showDateHeader &&
        previousMessage != null &&
        authorId != null &&
        authorId == prevAuthorId;

    final clientMessageId = chatMessage['client_message_id']?.toString();
    final text = chatMessage['message']?.toString() ?? '';

    return RepaintBoundary(
      key: ValueKey(_messageKey(chatMessage)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showDateHeader)
            DateSeparatorChip(label: formatMessageDayLabel(currentLocalDate)),
          MessageBubble(
            messageText: text,
            sender: chatMessage['author']?.toString() ?? 'Unknown',
            createdAt: chatMessage['created_at']?.toString() ?? '',
            isMe: isMe,
            showSender: !isMe && !isGroupedWithPrevious,
            compactTop: isGroupedWithPrevious,
            deliveryStatus:
                chatMessage['delivery_status']?.toString() ?? 'sent',
            onLongPress: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Message copied'),
                  duration: Duration(seconds: 1),
                ),
              );
            },
            onRetry: clientMessageId == null
                ? null
                : () => context.read<ChatData>().retryMessage(clientMessageId),
          ),
        ],
      ),
    );
  }
}

class _ChatRoomHeader extends StatelessWidget {
  final int? roomId;
  final String? explicitTitle;

  const _ChatRoomHeader({required this.roomId, required this.explicitTitle});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;

    return Selector<
      ChatData,
      ({String title, bool? hasInternet, bool isSocketConnected})
    >(
      selector: (_, data) {
        final room = data.rooms.where((r) => r['id'] == roomId);
        final cachedTitle = room.isEmpty
            ? null
            : room.first['name']?.toString().trim();
        final hasRealCachedTitle =
            cachedTitle != null &&
            cachedTitle.isNotEmpty &&
            !cachedTitle.startsWith('Chat #');
        final title = hasRealCachedTitle
            ? cachedTitle
            : (explicitTitle?.trim().isNotEmpty == true
                  ? explicitTitle!.trim()
                  : (cachedTitle?.isNotEmpty == true ? cachedTitle! : 'Chat'));
        return (
          title: title,
          hasInternet: data.hasInternet,
          isSocketConnected: data.isSocketConnected,
        );
      },
      builder: (context, info, _) {
        final (String statusText, Color statusColor) = info.hasInternet == false
            ? ('Offline', const Color(0xFFEF4444))
            : info.isSocketConnected
            ? ('Connected', const Color(0xFF10B981))
            : ('Connecting...', const Color(0xFFF59E0B));

        return Row(
          children: [
            GradientAvatar(name: info.title, size: 38, fontSize: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    info.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ConnectivityBanner extends StatelessWidget {
  const _ConnectivityBanner();

  @override
  Widget build(BuildContext context) {
    return Selector<ChatData, ({bool? hasInternet, bool isSocketConnected})>(
      selector: (_, data) => (
        hasInternet: data.hasInternet,
        isSocketConnected: data.isSocketConnected,
      ),
      builder: (context, status, _) {
        final (String? message, Color color) = status.hasInternet == null
            ? ('Checking internet connection...', const Color(0xFFF59E0B))
            : !status.hasInternet!
            ? (
                'Offline · Messages will send when reconnected',
                const Color(0xFFEF4444),
              )
            : !status.isSocketConnected
            ? ('Connecting to chat server...', const Color(0xFFF59E0B))
            : (null, Colors.transparent);

        if (message == null) return const SizedBox.shrink();

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          color: color.withValues(alpha: 0.9),
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      },
    );
  }
}

class _MessageComposer extends StatelessWidget {
  final TextEditingController controller;
  final bool isSending;
  final bool hasText;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  const _MessageComposer({
    required this.controller,
    required this.isSending,
    required this.hasText,
    required this.onChanged,
    required this.onSend,
  });

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final canSend = hasText && !isSending;

    return Container(
      decoration: BoxDecoration(
        color: palette.surfaceElevated,
        border: Border(top: BorderSide(color: palette.divider)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: palette.canvas,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: palette.border),
              ),
              child: TextField(
                controller: controller,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.send,
                style: TextStyle(color: palette.textPrimary, fontSize: 15),
                onSubmitted: (_) => onSend(),
                onChanged: onChanged,
                decoration: kMessageTextFieldDecoration.copyWith(
                  hintStyle: TextStyle(color: palette.textSecondary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: canSend
                  ? LinearGradient(
                      colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                    )
                  : null,
              color: canSend ? null : palette.accentSoft,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: canSend ? onSend : null,
                child: Center(
                  child: isSending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : FaIcon(
                          FontAwesomeIcons.paperPlane,
                          size: 17,
                          color: hasText
                              ? Colors.white
                              : palette.accentStrong.withValues(alpha: 0.6),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
