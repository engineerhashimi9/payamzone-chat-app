import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/app_search_bar.dart';
import '../components/empty_state_view.dart';
import '../components/gradient_avatar.dart';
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
      if (!mounted || chatData.sessionExpired) return;
      setState(() => _loadError = 'Unable to refresh chats.');
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  List<Map<String, dynamic>> _filterRooms(
    List<Map<String, dynamic>> allRooms,
    String query,
  ) {
    if (query.isEmpty) return allRooms;
    return allRooms.where((room) {
      final name = (room['name'] ?? '').toString().toLowerCase();
      final last = (room['last_message'] ?? '').toString().toLowerCase();
      return name.contains(query) || last.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final allRooms = context.select<ChatData, List<Map<String, dynamic>>>(
      (data) => data.rooms,
    );
    final query = _searchQuery.trim().toLowerCase();
    final rooms = _filterRooms(allRooms, query);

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
                  onPressed: () =>
                      Navigator.pushNamed(context, '/contact_list'),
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
            if (_loadError != null) _buildErrorBanner(palette),
            AppSearchBar(
              controller: _searchController,
              hintText: 'Search chats...',
              query: _searchQuery,
              onChanged: (value) => setState(() => _searchQuery = value),
              onClear: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refreshRooms,
                child: rooms.isEmpty
                    ? CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: _buildEmptyState(
                              palette,
                              allRooms.isEmpty,
                              query.isNotEmpty,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                        itemCount: rooms.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) => RepaintBoundary(
                          key: ValueKey(rooms[index]['id']),
                          child: _RoomTile(room: rooms[index]),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorBanner(AppPalette palette) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
          TextButton(onPressed: _refreshRooms, child: const Text('Retry')),
        ],
      ),
    );
  }

  Widget _buildEmptyState(
    AppPalette palette,
    bool noRoomsAtAll,
    bool hasSearchQuery,
  ) {
    if (_isRefreshing && noRoomsAtAll) {
      return const Center(child: CircularProgressIndicator());
    }

    return EmptyStateView(
      icon: FontAwesomeIcons.comments,
      title: hasSearchQuery ? 'No matching chats' : 'No conversations yet',
      subtitle: hasSearchQuery
          ? 'Try a different name or keyword.'
          : 'Pick a contact to start a real-time chat.',
      action: hasSearchQuery
          ? null
          : FilledButton.icon(
              onPressed:
                  widget.onOpenContacts ??
                  () => Navigator.pushNamed(context, '/contact_list'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const FaIcon(FontAwesomeIcons.userPlus, size: 15),
              label: const Text('Start a Chat'),
            ),
    );
  }
}

class _RoomTile extends StatefulWidget {
  final Map<String, dynamic> room;

  const _RoomTile({required this.room});

  @override
  State<_RoomTile> createState() => _RoomTileState();
}

class _RoomTileState extends State<_RoomTile> {
  bool _isOpening = false;

  Future<void> _openRoom() async {
    final roomId = widget.room['id'];
    if (_isOpening || roomId is! int) return;

    final name = (widget.room['name'] ?? 'Unnamed chat').toString();
    setState(() => _isOpening = true);
    try {
      await Navigator.pushNamed(
        context,
        '/chat',
        arguments: {
          'net': context.read<ChatData>().network,
          'room': roomId,
          'roomName': name,
        },
      );
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final name = (widget.room['name'] ?? 'Unnamed chat').toString();
    final lastMessage = (widget.room['last_message'] ?? '').toString().trim();

    return Material(
      color: palette.surfaceCard,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _isOpening ? null : _openRoom,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              GradientAvatar(name: name, size: 50, fontSize: 20),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
    );
  }
}
