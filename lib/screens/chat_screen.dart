import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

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
  bool _isSending = false;
  bool _hasText = false;

  int? _currentUserId;
  int? _currentRoomId;
  ChatData? _chatData;
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String? _loadError;
  bool _isLoading = true;
  bool _loadingOlderRequest = false;
  bool _routeInitialized = false;
  bool _hasPerformedInitialScroll = false;
  bool _showScrollToBottom = false;
  int _lastMessageCount = 0;
  String? _lastNewestMessageKey;
  String? _roomTitle;
  List<Map<String, dynamic>>? _lastSourceMessages;
  List<Map<String, dynamic>> _sortedMessages = const [];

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

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_handleScroll);
  }

  void _handleScroll() {
    if (!_scrollController.hasClients) return;

    final position = _scrollController.position;

    if (!_loadingOlderRequest && position.pixels <= 100) {
      _loadOlderMessages();
    }

    final shouldShowJump = position.extentAfter > 220;
    if (shouldShowJump != _showScrollToBottom) {
      setState(() {
        _showScrollToBottom = shouldShowJump;
      });
    }
  }

  Future<void> _loadOlderMessages() async {
    final roomId = _currentRoomId;

    if (roomId == null || !_scrollController.hasClients) {
      return;
    }

    final chatData = context.read<ChatData>();

    if (!chatData.hasMoreMessages || chatData.isLoadingOlder) {
      return;
    }

    _loadingOlderRequest = true;

    final oldPixels = _scrollController.position.pixels;
    final oldMaxExtent = _scrollController.position.maxScrollExtent;

    try {
      await chatData.loadOlderMessages(roomId);

      if (!mounted) return;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scrollController.hasClients) return;

        final newMaxExtent = _scrollController.position.maxScrollExtent;
        final heightDifference = newMaxExtent - oldMaxExtent;
        final newPosition = oldPixels + heightDifference;

        _scrollController.jumpTo(
          newPosition
              .clamp(
                _scrollController.position.minScrollExtent,
                _scrollController.position.maxScrollExtent,
              )
              .toDouble(),
        );
      });
    } catch (error) {
      debugPrint('Loading older messages failed: $error');
    } finally {
      _loadingOlderRequest = false;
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

  String _messageKey(Map<String, dynamic> msg) {
    return (msg['client_message_id'] ?? msg['id']).toString();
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

  Future<void> _loadMessages({bool showLoading = true}) async {
    final roomId = _currentRoomId;

    if (roomId == null) return;

    final chatData = context.read<ChatData>();

    if (showLoading) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }

    try {
      // Display cached messages first.
      await chatData.loadCachedMessages(roomId);

      if (!mounted) return;

      setState(() {
        _isLoading = false;
        _loadError = null;
      });

      // Fetch fresh messages without blocking cached UI.
      await chatData.syncMessages(roomId);

      if (!mounted) return;

      setState(() {
        _loadError = null;
      });
    } catch (error) {
      debugPrint('Message synchronization failed: $error');

      if (!mounted) return;

      if (chatData.messages.isEmpty) {
        setState(() {
          _loadError = 'Unable to load messages.';
        });
      } else if (showLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not sync latest messages.')),
        );
      }
    }
  }

  Future<void> _sendMessage() async {
    final roomId = _currentRoomId;
    final text = _messageController.text.trim();

    if (_isSending || roomId == null || text.isEmpty) {
      return;
    }

    setState(() {
      _isSending = true;
    });

    try {
      await context.read<ChatData>().queueMessage(roomId, text);

      if (!mounted) return;

      _messageController.clear();
      setState(() {
        _hasText = false;
      });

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
        setState(() {
          _isSending = false;
        });
      }
    }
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

  bool _isSameCalendarDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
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
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            icon: AnimatedRotation(
              turns: _isLoading ? 1 : 0,
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeInOut,
              child: const FaIcon(FontAwesomeIcons.arrowsRotate, size: 17),
            ),
            onPressed: _loadMessages,
          ),
        ],
        title: Consumer<ChatData>(
          builder: (context, chatData, child) {
            final room = chatData.rooms.where(
              (room) => room['id'] == _currentRoomId,
            );
            final cachedTitle = room.isEmpty
                ? null
                : room.first['name']?.toString();
            final title = _roomTitle ?? cachedTitle ?? 'Chat';
            final initial = title.trim().isEmpty
                ? '?'
                : title.trim()[0].toUpperCase();

            final statusText = chatData.hasInternet == false
                ? 'Offline'
                : chatData.isSocketConnected
                ? 'Connected'
                : 'Connecting...';
            final statusColor = chatData.hasInternet == false
                ? const Color(0xFFEF4444)
                : chatData.isSocketConnected
                ? const Color(0xFF10B981)
                : const Color(0xFFF59E0B);

            return Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                    ),
                  ),
                  child: Center(
                    child: Text(
                      initial,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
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
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.divider),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Consumer<ChatData>(
              builder: (context, chatData, child) {
                String? statusMessage;
                Color statusColor = Colors.grey;

                if (chatData.hasInternet == null) {
                  statusMessage = 'Checking internet connection...';
                  statusColor = const Color(0xFFF59E0B);
                } else if (!chatData.hasInternet!) {
                  statusMessage = 'Offline · Messages will send when reconnected';
                  statusColor = const Color(0xFFEF4444);
                } else if (!chatData.isSocketConnected) {
                  statusMessage = 'Connecting to chat server...';
                  statusColor = const Color(0xFFF59E0B);
                }

                if (statusMessage == null) {
                  return const SizedBox.shrink();
                }

                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  color: statusColor.withValues(alpha: 0.9),
                  child: Text(
                    statusMessage,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
              },
            ),
            Expanded(
              child: Stack(
                children: [
                  _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _loadError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FaIcon(
                                  FontAwesomeIcons.circleExclamation,
                                  size: 40,
                                  color: palette.textSecondary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _loadError!,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FilledButton(
                                  onPressed: _loadMessages,
                                  child: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : Selector<
                          ChatData,
                          ({
                            List<Map<String, dynamic>> messages,
                            bool isLoadingOlder,
                          })
                        >(
                          selector: (_, data) => (
                            messages: data.messages,
                            isLoadingOlder: data.isLoadingOlder,
                          ),
                          builder: (context, slice, child) {
                            final messages = _getSortedMessages(slice.messages);
                            final isLoadingOlder = slice.isLoadingOlder;

                            if (messages.isEmpty) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 78,
                                        height: 78,
                                        decoration: BoxDecoration(
                                          color: palette.accentSoft,
                                          shape: BoxShape.circle,
                                        ),
                                        child: Center(
                                          child: FaIcon(
                                            FontAwesomeIcons.comments,
                                            size: 32,
                                            color: palette.accentStrong,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        'No messages yet',
                                        style: TextStyle(
                                          color: palette.textPrimary,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Say hello to start the conversation.',
                                        style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            final newestKey = _messageKey(messages.last);
                            final countIncreased =
                                messages.length > _lastMessageCount;
                            final newestChanged =
                                newestKey != _lastNewestMessageKey;

                            if (!_hasPerformedInitialScroll) {
                              _hasPerformedInitialScroll = true;
                              _lastMessageCount = messages.length;
                              _lastNewestMessageKey = newestKey;
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (mounted) _jumpToBottom();
                              });
                            } else if (!_loadingOlderRequest &&
                                countIncreased &&
                                newestChanged) {
                              final wasNearBottom =
                                  !_scrollController.hasClients ||
                                  _scrollController.position.extentAfter <= 180;
                              _lastMessageCount = messages.length;
                              _lastNewestMessageKey = newestKey;
                              if (wasNearBottom) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (mounted) _scrollToBottom();
                                });
                              }
                            } else {
                              _lastMessageCount = messages.length;
                              _lastNewestMessageKey = newestKey;
                            }

                            return ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                12,
                                12,
                                18,
                              ),
                              itemCount:
                                  messages.length + (isLoadingOlder ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (isLoadingOlder && index == 0) {
                                  return const Padding(
                                    padding: EdgeInsets.all(16),
                                    child: Center(
                                      child: SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final messageIndex = isLoadingOlder
                                    ? index - 1
                                    : index;
                                final chatMessage = messages[messageIndex];
                                final previousMessage = messageIndex > 0
                                    ? messages[messageIndex - 1]
                                    : null;

                                final currentLocalDate = parseServerDateTime(
                                  chatMessage['created_at'],
                                )?.toLocal();
                                final previousLocalDate =
                                    previousMessage == null
                                    ? null
                                    : parseServerDateTime(
                                        previousMessage['created_at'],
                                      )?.toLocal();

                                final showDateHeader =
                                    currentLocalDate != null &&
                                    (previousLocalDate == null ||
                                        !_isSameCalendarDay(
                                          currentLocalDate,
                                          previousLocalDate,
                                        ));

                                final authorId = parseIntId(
                                  chatMessage['author_id'] ??
                                      chatMessage['sender_id'],
                                );
                                final prevAuthorId = previousMessage == null
                                    ? null
                                    : parseIntId(
                                        previousMessage['author_id'] ??
                                            previousMessage['sender_id'],
                                      );
                                final isMe = authorId == _currentUserId;
                                final isGroupedWithPrevious =
                                    !showDateHeader &&
                                    previousMessage != null &&
                                    authorId != null &&
                                    authorId == prevAuthorId;

                                final clientMessageId =
                                    chatMessage['client_message_id']
                                        ?.toString();
                                final text =
                                    chatMessage['message']?.toString() ?? '';

                                return RepaintBoundary(
                                  key: ValueKey(_messageKey(chatMessage)),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (showDateHeader)
                                        _DateSeparatorChip(
                                          label: formatMessageDayLabel(
                                            currentLocalDate,
                                          ),
                                          palette: palette,
                                        ),
                                      MessageBubble(
                                        messageText: text,
                                        sender:
                                            chatMessage['author']?.toString() ??
                                            'Unknown',
                                        createdAt:
                                            chatMessage['created_at']
                                                ?.toString() ??
                                            '',
                                        isMe: isMe,
                                        showSender:
                                            !isMe && !isGroupedWithPrevious,
                                        compactTop: isGroupedWithPrevious,
                                        deliveryStatus:
                                            chatMessage['delivery_status']
                                                ?.toString() ??
                                            'sent',
                                        onLongPress: () async {
                                          await Clipboard.setData(
                                            ClipboardData(text: text),
                                          );
                                          if (!context.mounted) return;
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            const SnackBar(
                                              content: Text('Message copied'),
                                              duration: Duration(seconds: 1),
                                            ),
                                          );
                                        },
                                        onRetry: clientMessageId == null
                                            ? null
                                            : () {
                                                context
                                                    .read<ChatData>()
                                                    .retryMessage(
                                                      clientMessageId,
                                                    );
                                              },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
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
            Container(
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
                        controller: _messageController,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                        ),
                        onSubmitted: (_) => _sendMessage(),
                        onChanged: (value) {
                          final nowHasText = value.trim().isNotEmpty;
                          if (nowHasText != _hasText) {
                            setState(() => _hasText = nowHasText);
                          }
                        },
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
                      gradient: _hasText && !_isSending
                          ? LinearGradient(
                              colors: [
                                palette.sentBubbleStart,
                                palette.sentBubbleEnd,
                              ],
                            )
                          : null,
                      color: _hasText && !_isSending
                          ? null
                          : palette.accentSoft,
                    ),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: (_isSending || !_hasText) ? null : _sendMessage,
                        child: Center(
                          child: _isSending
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
                                  color: _hasText
                                      ? Colors.white
                                      : palette.accentStrong.withValues(
                                          alpha: 0.6,
                                        ),
                                ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateSeparatorChip extends StatelessWidget {
  final String label;
  final AppPalette palette;

  const _DateSeparatorChip({required this.label, required this.palette});

  @override
  Widget build(BuildContext context) {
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
    FaIconData icon;
    String label;
    Color color = palette.sentBubbleText.withValues(alpha: 0.85);

    switch (deliveryStatus) {
      case 'pending':
        icon = FontAwesomeIcons.clock;
        label = 'Pending';
      case 'sending':
        icon = FontAwesomeIcons.arrowsRotate;
        label = 'Sending';
      case 'failed':
        icon = FontAwesomeIcons.circleExclamation;
        label = 'Failed · Retry';
        color = const Color(0xFFFEE2E2);
      default:
        icon = FontAwesomeIcons.circleCheck;
        label = 'Sent';
    }

    return InkWell(
      onTap: const {'pending', 'failed'}.contains(deliveryStatus)
          ? onRetry
          : null,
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
