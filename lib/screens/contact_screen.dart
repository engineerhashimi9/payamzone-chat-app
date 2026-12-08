import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

import '../components/app_search_bar.dart';
import '../components/empty_state_view.dart';
import '../components/gradient_avatar.dart';
import '../database/chat_data.dart';
import '../theme/app_theme.dart';

class ContactScreen extends StatefulWidget {
  final bool showAppBar;

  const ContactScreen({super.key, this.showAppBar = true});

  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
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
    _refreshContacts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshContacts() async {
    final chatData = context.read<ChatData>();
    if (chatData.hasInternet == false) {
      setState(() {
        _loadError = 'Offline · Connect to the internet to sync contacts.';
      });
      return;
    }

    setState(() {
      _isRefreshing = true;
      _loadError = null;
    });

    try {
      await chatData.syncContacts(rethrowOnError: true);
    } catch (error) {
      debugPrint('Refreshing contacts failed: $error');
      if (!mounted) return;
      setState(() => _loadError = 'Unable to refresh contacts.');
    } finally {
      if (mounted) {
        setState(() => _isRefreshing = false);
      }
    }
  }

  Future<void> _createContact() async {
    final created =
        await Navigator.pushNamed(context, '/create_contact') as bool?;
    if (!mounted || created != true) return;
    await context.read<ChatData>().syncContacts();
  }

  List<Map<String, dynamic>> _filterContacts(
    List<Map<String, dynamic>> allContacts,
    String query,
  ) {
    if (query.isEmpty) return allContacts;
    return allContacts.where((contact) {
      final name = (contact['name'] ?? '').toString().toLowerCase();
      final email = (contact['email'] ?? '').toString().toLowerCase();
      return name.contains(query) || email.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final allContacts = context.select<ChatData, List<Map<String, dynamic>>>(
      (data) => data.contacts,
    );
    final query = _searchQuery.trim().toLowerCase();
    final contacts = _filterContacts(allContacts, query);

    return Scaffold(
      backgroundColor: palette.canvas,
      appBar: widget.showAppBar
          ? AppBar(
              title: const Text('Contacts'),
              actions: [
                IconButton(
                  onPressed: _isRefreshing ? null : _refreshContacts,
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
              ],
            )
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createContact,
        backgroundColor: palette.accent,
        foregroundColor: Colors.white,
        tooltip: 'New contact',
        icon: const FaIcon(FontAwesomeIcons.userPlus, size: 16),
        label: const Text(
          'Add Contact',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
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
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _loadError!,
                        style: TextStyle(color: palette.textPrimary),
                      ),
                    ),
                    TextButton(
                      onPressed: _refreshContacts,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            AppSearchBar(
              controller: _searchController,
              hintText: 'Search contacts...',
              query: _searchQuery,
              onChanged: (value) => setState(() => _searchQuery = value),
              onClear: () {
                _searchController.clear();
                setState(() => _searchQuery = '');
              },
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refreshContacts,
                child: contacts.isEmpty
                    ? CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: (_isRefreshing && allContacts.isEmpty)
                                ? const Center(
                                    child: CircularProgressIndicator(),
                                  )
                                : EmptyStateView(
                                    icon: FontAwesomeIcons.addressBook,
                                    title: query.isNotEmpty
                                        ? 'No matching contacts'
                                        : 'No contacts yet',
                                    subtitle: query.isNotEmpty
                                        ? 'Try a different name or email.'
                                        : 'Add someone by email to start chatting.',
                                  ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                        itemCount: contacts.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final contact = contacts[index];
                          return RepaintBoundary(
                            key: ValueKey(contact['id'] ?? contact['email']),
                            child: ContactTile(
                              name: (contact['name'] ?? '').toString(),
                              email: (contact['email'] ?? '').toString(),
                              isPendingSync:
                                  contact['sync_status'] == 'pending',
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

class ContactTile extends StatefulWidget {
  final String name;
  final String email;
  final bool isPendingSync;

  const ContactTile({
    super.key,
    required this.name,
    required this.email,
    this.isPendingSync = false,
  });

  @override
  State<ContactTile> createState() => _ContactTileState();
}

class _ContactTileState extends State<ContactTile> {
  bool _isOpening = false;

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openChat() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);

    final chatData = context.read<ChatData>();
    final network = chatData.network;

    try {
      final targetEmail = widget.email.trim().toLowerCase();
      if (chatData.hasInternet == false) {
        final targetName = widget.name.trim().toLowerCase();
        var cachedRoom = chatData.rooms.where(
          (r) =>
              r['peer_email']?.toString().trim().toLowerCase() == targetEmail,
        );
        if (cachedRoom.isEmpty) {
          cachedRoom = chatData.rooms.where(
            (r) =>
                r['is_group'] != 1 &&
                r['peer_email'] == null &&
                r['name']?.toString().trim().toLowerCase() == targetName,
          );
        }
        if (cachedRoom.isNotEmpty && cachedRoom.first['id'] is int) {
          await Navigator.pushNamed(
            context,
            '/chat',
            arguments: {
              'net': network,
              'room': cachedRoom.first['id'],
              'roomName': widget.name,
            },
          );
          return;
        }
        _showError('You appear to be offline. Connect to start a new chat.');
        return;
      }

      final exists = await network.userExist(widget.email);
      if (!mounted) return;

      if (!exists) {
        _showError('User with email ${widget.email} does not exist.');
        return;
      }

      final roomId = await network.createOrGetRoom(widget.email);
      if (!mounted) return;

      if (roomId < 0) {
        _showError('Unable to create or find chat room.');
        return;
      }

      await chatData.cacheRoom({
        'id': roomId,
        'name': widget.name,
        'peer_email': widget.email.trim(),
      });
      if (!mounted) return;

      await Navigator.pushNamed(
        context,
        '/chat',
        arguments: {'net': network, 'room': roomId, 'roomName': widget.name},
      );
    } catch (error) {
      debugPrint('Error opening chat: $error');
      if (mounted) {
        _showError('Unable to open chat right now. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final displayName = widget.name.trim().isEmpty
        ? 'Unknown'
        : widget.name.trim();

    return Material(
      color: palette.surfaceCard,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: _isOpening ? null : _openChat,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              GradientAvatar(name: displayName, size: 48, fontSize: 19),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.isPendingSync
                          ? '${widget.email} · Waiting to sync'
                          : widget.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.textSecondary,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              if (_isOpening)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: palette.accent,
                  ),
                )
              else
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: palette.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: FaIcon(
                      widget.isPendingSync
                          ? FontAwesomeIcons.cloudArrowUp
                          : FontAwesomeIcons.commentDots,
                      size: 15,
                      color: palette.accentStrong,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
