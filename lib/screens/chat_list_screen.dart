import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../database/chat_data.dart';
import '../theme/app_theme.dart';

class ChatListScreen extends StatefulWidget {
  final bool showAppBar;
  final VoidCallback? onOpenContacts;

  const ChatListScreen({
    super.key,
    this.showAppBar = true,
    this.onOpenContacts,
  });

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  bool _isRefreshing = false;
  bool _refreshStarted = false;
  String? _loadError;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Refresh only once when this screen opens.
    if (_refreshStarted) return;

    _refreshStarted = true;
    _refreshRooms();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshRooms() async {
    final chatData = context.read<ChatData>();

    setState(() {
      _isRefreshing = true;
      _loadError = null;
    });

    try {
      await chatData.refreshRooms();
    } catch (error) {
      debugPrint('Refreshing rooms failed: $error');

      if (!mounted) return;

      setState(() {
        _loadError = 'Unable to refresh chats.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final allRooms = context.select<ChatData, List<Map<String, dynamic>>>(
      (data) => data.rooms,
    );
    final query = _searchQuery.trim().toLowerCase();
    final rooms = query.isEmpty
        ? allRooms
        : allRooms.where((room) {
            final name = (room['name'] ?? '').toString().toLowerCase();
            final last = (room['last_message'] ?? '').toString().toLowerCase();
            return name.contains(query) || last.contains(query);
          }).toList();

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('Chats'),
              actions: [
                IconButton(
                  onPressed: _isRefreshing ? null : _refreshRooms,
                  tooltip: 'Refresh',
                  icon: AnimatedRotation(
                    turns: _isRefreshing ? 1 : 0,
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeInOut,
                    child: const FaIcon(
                      FontAwesomeIcons.arrowsRotate,
                      size: 18,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    Navigator.pushNamed(context, '/contact_list');
                  },
                  tooltip: 'Contacts',
                  icon: const FaIcon(FontAwesomeIcons.userPlus, size: 18),
                ),
              ],
            )
          : null,
      body: SafeArea(
        top: widget.showAppBar,
        child: Column(
          children: [
            if (_isRefreshing)
              LinearProgressIndicator(
                minHeight: 2.5,
                color: palette.accent,
                backgroundColor: palette.accentSoft,
              ),
            if (_loadError != null)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Color(0xFFD97706),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _loadError!,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _refreshRooms,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _searchQuery = value),
                style: TextStyle(color: palette.textPrimary, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: 'Search chats...',
                  hintStyle: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 14.5,
                  ),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: palette.textSecondary,
                    size: 20,
                  ),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                          icon: Icon(
                            Icons.close_rounded,
                            color: palette.textSecondary,
                            size: 18,
                          ),
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  filled: true,
                  fillColor: palette.surfaceCard,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: palette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: palette.border),
                  ),
                ),
              ),
            ),
            Expanded(
              child: rooms.isEmpty
                  ? Center(
                      child: _isRefreshing && allRooms.isEmpty
                          ? const CircularProgressIndicator()
                          : Padding(
                              padding: const EdgeInsets.all(28),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 76,
                                    height: 76,
                                    decoration: BoxDecoration(
                                      color: palette.accentSoft,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: FaIcon(
                                        FontAwesomeIcons.comments,
                                        size: 30,
                                        color: palette.accentStrong,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    query.isNotEmpty
                                        ? 'No matching chats'
                                        : 'No conversations yet',
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    query.isNotEmpty
                                        ? 'Try a different name or keyword.'
                                        : 'Pick a contact to start a real-time chat.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (query.isEmpty) ...[
                                    const SizedBox(height: 18),
                                    FilledButton.icon(
                                      onPressed:
                                          widget.onOpenContacts ??
                                          () => Navigator.pushNamed(
                                            context,
                                            '/contact_list',
                                          ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: palette.accent,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 12,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: const FaIcon(
                                        FontAwesomeIcons.userPlus,
                                        size: 15,
                                      ),
                                      label: const Text('Start a Chat'),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(
                      onRefresh: _refreshRooms,
                      child: ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: rooms.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final room = rooms[index];
                          final roomId = room['id'];
                          final name = (room['name'] ?? 'Unnamed chat')
                              .toString();
                          final lastMessage =
                              (room['last_message'] ?? '').toString().trim();
                          final initial = name.trim().isEmpty
                              ? '?'
                              : name.trim()[0].toUpperCase();

                          return RepaintBoundary(
                            key: ValueKey(roomId),
                            child: Material(
                              color: palette.surfaceCard,
                              borderRadius: BorderRadius.circular(18),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: () {
                                  if (roomId is! int) return;
                                  Navigator.pushNamed(
                                    context,
                                    '/chat',
                                    arguments: {
                                      'net': context.read<ChatData>().network,
                                      'room': roomId,
                                      'roomName': name,
                                    },
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: palette.border),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 50,
                                        height: 50,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              palette.sentBubbleStart,
                                              palette.sentBubbleEnd,
                                            ],
                                          ),
                                        ),
                                        child: Center(
                                          child: Text(
                                            initial,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: palette.textPrimary,
                                                fontSize: 16,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              lastMessage.isEmpty
                                                  ? 'Tap to start messaging'
                                                  : lastMessage,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: palette.textSecondary,
                                                fontSize: 13.5,
                                                fontStyle: lastMessage.isEmpty
                                                    ? FontStyle.italic
                                                    : FontStyle.normal,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      FaIcon(
                                        FontAwesomeIcons.chevronRight,
                                        size: 13,
                                        color: palette.textSecondary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
