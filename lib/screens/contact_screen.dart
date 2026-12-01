import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';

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
    if (chatData.hasInternet == false) return;

    setState(() {
      _isRefreshing = true;
      _loadError = null;
    });

    try {
      await chatData.syncContacts();
    } catch (error) {
      debugPrint('Refreshing contacts failed: $error');

      if (!mounted) return;

      setState(() {
        _loadError = 'Unable to refresh contacts.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isRefreshing = false;
        });
      }
    }
  }

  Future<void> _createContact() async {
    final result =
        await Navigator.pushNamed(context, '/create_contact') as bool?;

    if (!mounted) return;

    if (result == true) {
      await context.read<ChatData>().syncContacts();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final allContacts = context.select<ChatData, List<Map<String, dynamic>>>(
      (data) => data.contacts,
    );
    final query = _searchQuery.trim().toLowerCase();
    final contacts = query.isEmpty
        ? allContacts
        : allContacts.where((contact) {
            final name = (contact['name'] ?? '').toString().toLowerCase();
            final email = (contact['email'] ?? '').toString().toLowerCase();
            return name.contains(query) || email.contains(query);
          }).toList();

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
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _searchQuery = value),
                style: TextStyle(color: palette.textPrimary, fontSize: 14.5),
                decoration: InputDecoration(
                  hintText: 'Search contacts...',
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
              child: contacts.isEmpty
                  ? Center(
                      child: _isRefreshing && allContacts.isEmpty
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
                                        FontAwesomeIcons.addressBook,
                                        size: 30,
                                        color: palette.accentStrong,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    query.isNotEmpty
                                        ? 'No matching contacts'
                                        : 'No contacts yet',
                                    style: TextStyle(
                                      color: palette.textPrimary,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    query.isNotEmpty
                                        ? 'Try a different name or email.'
                                        : 'Add someone by email to start chatting.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: palette.textSecondary,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                    )
                  : RefreshIndicator(
                      onRefresh: _refreshContacts,
                      child: ListView.separated(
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

  Future<void> _openChat() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);

    final chatData = context.read<ChatData>();
    final network = chatData.network;

    try {
      final exists = await network.userExist(widget.email);

      if (!mounted) return;

      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('User with email ${widget.email} does not exist.'),
          ),
        );
        return;
      }

      final roomId = await network.createOrGetRoom(widget.email);

      if (!mounted) return;

      if (roomId < 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to create or find chat room.')),
        );
        return;
      }

      await chatData.cacheRoom({
        'id': roomId,
        'name': widget.name,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

      if (!mounted) return;

      Navigator.pushNamed(
        context,
        '/chat',
        arguments: {
          'net': network,
          'room': roomId,
          'roomName': widget.name,
        },
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error opening chat: $error')));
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
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [palette.sentBubbleStart, palette.sentBubbleEnd],
                  ),
                ),
                child: Center(
                  child: Text(
                    displayName[0].toUpperCase(),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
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
