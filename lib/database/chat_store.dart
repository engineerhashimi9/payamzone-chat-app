import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

import '../utils/message_utils.dart';

abstract interface class ChatStore {
  Future<Map<String, dynamic>?> getUser();
  Future<int> insertUser(Map<String, dynamic> user);
  Future<Map<String, dynamic>?> getUserAccessToken();
  Future<Map<String, dynamic>?> getUserRefreshToken();
  Future<int> updateUser(Map<String, dynamic> user);
  Future<int> deleteUser();
  Future<void> logoutUser();
  Future<void> clearUserTokens();

  Future<Map<String, dynamic>?> getContact(int id);
  Future<Map<String, dynamic>?> getContactByEmail(String email);
  Future<List<Map<String, dynamic>>> getContacts();
  Future<List<Map<String, dynamic>>> getPendingContacts();
  Future<int> insertContact(Map<String, dynamic> contact);
  Future<int> updateContact(Map<String, dynamic> contact);
  Future<void> markContactSynced(String email);

  Future<Map<String, dynamic>?> getRoom(int id);
  Future<List<Map<String, dynamic>>> getRooms();
  Future<int> insertRoom(Map<String, dynamic> room);
  Future<int> updateRoom(Map<String, dynamic> room);
  Future<void> updateRoomLastMessage(
    int roomId,
    String lastMessage, {
    String? updatedAt,
  });

  Future<Map<String, dynamic>?> getMessage(int id);
  Future<List<Map<String, dynamic>>> getMessages(int roomId);
  Future<int> insertMessage(Map<String, dynamic> message);
  Future<List<Map<String, dynamic>>> getAllMessage();
  Future<int> upsertMessage(Map<String, dynamic> message);
  Future<void> upsertMessages(List<Map<String, dynamic>> messages);
  Future<List<Map<String, dynamic>>> getPendingMessages();

  Future<void> recoverSendingMessages();

  Future<int> markMessageSending(String clientMessageId);

  Future<int> updateMessageDelivery(
    String clientMessageId,
    String status, {
    String? error,
  });
  Future<int> upsertRoom(Map<String, dynamic> room);
  Future<void> upsertRooms(
    List<Map<String, dynamic>> rooms, {
    bool pruneMissing = false,
    Set<int> protectedRoomIds = const {},
  });

  Future<int> upsertContact(Map<String, dynamic> contact);
  Future<void> upsertContacts(
    List<Map<String, dynamic>> contacts, {
    bool pruneMissing = false,
  });

  Future<String?> getSetting(String key);
  Future<void> setSetting(String key, String value);
}

class ChatDatabase implements ChatStore {
  static final ChatDatabase instance = ChatDatabase._init();

  Database? _database;
  Future<Database>? _initFuture;
  final String? _customPath;

  ChatDatabase._init([this._customPath]);

  factory ChatDatabase.forTest([String path = inMemoryDatabasePath]) {
    return ChatDatabase._init(path);
  }

  Future<Database> get database {
    if (_database != null) return Future.value(_database!);
    final existingInit = _initFuture;
    if (existingInit != null) return existingInit;

    final future = _initDB().then((db) {
      _database = db;
      return db;
    });
    _initFuture = future.whenComplete(() {
      if (identical(_initFuture, future)) {
        _initFuture = null;
      }
    });
    return future;
  }

  Future<void> close() async {
    final pendingInit = _initFuture;
    if (pendingInit != null) {
      try {
        await pendingInit;
      } catch (_) {}
    }
    final db = _database;
    _database = null;
    _initFuture = null;
    await db?.close();
  }

  Future<Database> _initDB() async {
    final path = _customPath ?? join(await getDatabasesPath(), 'chats.db');

    return openDatabase(
      path,
      version: 6,
      singleInstance: _customPath == null,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        await db.execute('PRAGMA busy_timeout = 5000');
        try {
          await db.rawQuery('PRAGMA journal_mode = WAL');
        } catch (_) {}
      },
      onCreate: _createDB,
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE user (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        refresh_token VARCHAR(250) DEFAULT NULL,
        access_token VARCHAR(250) DEFAULT NULL,
        name VARCHAR(250) DEFAULT NULL,
        email VARCHAR(250) DEFAULT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name VARCHAR(250) NOT NULL,
        email VARCHAR(250) NOT NULL,
        is_contact INTEGER NOT NULL DEFAULT 0,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE rooms (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name VARCHAR(250) NOT NULL,
        is_group INTEGER NOT NULL DEFAULT 0,
        last_message TEXT DEFAULT NULL,
        updated_at TEXT DEFAULT NULL,
        peer_email TEXT DEFAULT NULL,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
      )
    ''');

    await db.execute('''
      CREATE TABLE messages (
        id INTEGER PRIMARY KEY,
        room_id INTEGER NOT NULL,
        author_id INTEGER,
        author VARCHAR(250) NOT NULL,
        content TEXT NOT NULL,
        delivery_status TEXT NOT NULL DEFAULT 'sent',
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        client_message_id varchar(250) DEFAULT NULL,

        FOREIGN KEY (room_id)
          REFERENCES rooms (id)
          ON DELETE CASCADE
  
        )
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX IF NOT EXISTS
      index_messages_client_message_id
      ON messages(client_message_id)
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    await _createPerformanceIndexes(db);
  }

  Future<void> _createPerformanceIndexes(Database db) async {
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_messages_room_created_id
      ON messages(room_id, created_at, id)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_messages_delivery_status
      ON messages(delivery_status)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_contacts_sync_status
      ON contacts(sync_status)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_rooms_updated_id
      ON rooms(updated_at, id)
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS index_contacts_email_nocase
      ON contacts(email COLLATE NOCASE)
    ''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute(
        "ALTER TABLE contacts ADD COLUMN sync_status TEXT NOT NULL DEFAULT 'synced'",
      );
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS app_settings (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL
        )
      ''');
    }
    if (oldVersion < 4) {
      await db.execute(
        'ALTER TABLE rooms ADD COLUMN updated_at TEXT DEFAULT NULL',
      );
      await _createPerformanceIndexes(db);
    }
    if (oldVersion < 5) {
      // sqflite already runs onUpgrade inside an active transaction; nested
      // db.transaction() calls would deadlock waiting on the outer transaction.
      // Remove any orphaned messages before enabling ON DELETE CASCADE.
      await db.execute(
        'DELETE FROM messages WHERE room_id NOT IN (SELECT id FROM rooms)',
      );
      await db.execute('''
        CREATE TABLE messages_v5 (
          id INTEGER PRIMARY KEY,
          room_id INTEGER NOT NULL,
          author_id INTEGER,
          author VARCHAR(250) NOT NULL,
          content TEXT NOT NULL,
          delivery_status TEXT NOT NULL DEFAULT 'sent',
          created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
          retry_count INTEGER NOT NULL DEFAULT 0,
          last_error TEXT,
          client_message_id varchar(250) DEFAULT NULL,
          FOREIGN KEY (room_id) REFERENCES rooms (id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        INSERT INTO messages_v5 (
          id, room_id, author_id, author, content,
          delivery_status, created_at, retry_count, last_error, client_message_id
        )
        SELECT
          id, room_id, author_id, author, content,
          delivery_status, created_at, retry_count, last_error,
          NULLIF(TRIM(client_message_id), '')
        FROM messages
      ''');
      await db.execute('DROP TABLE messages');
      await db.execute('ALTER TABLE messages_v5 RENAME TO messages');
      await db.execute('''
        CREATE UNIQUE INDEX IF NOT EXISTS index_messages_client_message_id
        ON messages(client_message_id)
      ''');
      await _createPerformanceIndexes(db);
    }
    if (oldVersion < 6) {
      final roomColumns = await db.rawQuery('PRAGMA table_info(rooms)');
      final hasPeerEmail = roomColumns.any(
        (col) => col['name']?.toString() == 'peer_email',
      );
      if (!hasPeerEmail) {
        await db.execute(
          'ALTER TABLE rooms ADD COLUMN peer_email TEXT DEFAULT NULL',
        );
      }
    }
  }

  Future<int> _insertRecord(String table, Map<String, dynamic> data) async {
    final db = await database;

    final values = Map<String, dynamic>.from(data);

    return db.insert(table, values);
  }

  Future<int> _updateRecord(String table, Map<String, dynamic> data) async {
    final db = await database;

    final id = data['id'];
    if (id is! int) {
      throw ArgumentError('A valid integer ID is required to update $table.');
    }

    final values = Map<String, dynamic>.from(data);
    values.remove('id');

    if (values.isEmpty) {
      throw ArgumentError('No fields provided for update.');
    }

    final updated = await db.update(
      table,
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    return updated == 0 ? -1 : id;
  }
  // --------------------------------------------------
  // ###### USER METHODS
  // --------------------------------------------------

  @override
  Future<Map<String, dynamic>?> getUser() async {
    final db = await database;

    final result = await db.query('user', orderBy: 'id DESC', limit: 1);

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<int> insertUser(Map<String, dynamic> user) {
    return _insertRecord('user', user);
  }

  @override
  Future<Map<String, dynamic>?> getUserAccessToken() async {
    final db = await database;

    final result = await db.query(
      'user',
      columns: ['access_token'],
      orderBy: 'id DESC',
      limit: 1,
    );

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<Map<String, dynamic>?> getUserRefreshToken() async {
    final db = await database;

    final result = await db.query(
      'user',
      columns: ['refresh_token'],
      orderBy: 'id DESC',
      limit: 1,
    );

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<int> updateUser(Map<String, dynamic> user) {
    return _updateRecord('user', user);
  }

  @override
  Future<int> deleteUser() async {
    final db = await database;

    return db.delete('user');
  }

  @override
  Future<void> logoutUser() async {
    final db = await database;

    // Messages reference rooms with a foreign key, so delete children first.
    // Keep the whole cleanup atomic to avoid leaving a half-logged-out cache
    // if any delete fails.
    await db.transaction((txn) async {
      await txn.delete('messages');
      await txn.delete('rooms');
      await txn.delete('contacts');
      await txn.delete('user');
    });
  }

  @override
  Future<void> clearUserTokens() async {
    final db = await database;

    await db.update('user', {'access_token': null, 'refresh_token': null});
  }

  // --------------------------------------------------
  // CONTACT METHODS
  // --------------------------------------------------

  @override
  Future<Map<String, dynamic>?> getContact(int id) async {
    final db = await database;

    final result = await db.query(
      'contacts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<Map<String, dynamic>?> getContactByEmail(String email) async {
    final db = await database;
    final result = await db.query(
      'contacts',
      where: 'email = ? COLLATE NOCASE',
      whereArgs: [email.trim()],
      limit: 1,
    );
    return result.isEmpty ? null : result.first;
  }

  @override
  Future<List<Map<String, dynamic>>> getContacts() async {
    final db = await database;

    return db.query('contacts', orderBy: 'created_at DESC, id DESC');
  }

  @override
  Future<List<Map<String, dynamic>>> getPendingContacts() async {
    final db = await database;
    return db.query(
      'contacts',
      where: "sync_status = 'pending'",
      orderBy: 'created_at ASC, id ASC',
    );
  }

  @override
  Future<int> insertContact(Map<String, dynamic> contact) {
    return _insertRecord('contacts', contact);
  }

  @override
  Future<int> updateContact(Map<String, dynamic> contact) {
    return _updateRecord('contacts', contact);
  }

  Future<int> _upsertContactTxn(
    Transaction txn,
    Map<String, dynamic> contact,
  ) async {
    final id = parseIntId(contact['id']);

    if (id == null) {
      throw ArgumentError('Contact must have a valid server ID.');
    }

    final email = contact['email']?.toString().trim();
    final values = <String, dynamic>{
      'name': contact['name'],
      'email': email,
      'is_contact': contact['is_contact'],
      'sync_status': 'synced',
      'created_at': contact['created_at'],
    };

    if (values['name'] == null || email == null || email.isEmpty) {
      throw ArgumentError('Contact name and email are required.');
    }

    values.removeWhere((key, value) => value == null);

    final byId = await txn.query(
      'contacts',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (byId.isNotEmpty) {
      await txn.update('contacts', values, where: 'id = ?', whereArgs: [id]);
      return id;
    }

    final byEmail = await txn.query(
      'contacts',
      where: 'email = ? COLLATE NOCASE',
      whereArgs: [email],
      limit: 1,
    );

    if (byEmail.isNotEmpty) {
      final localId = byEmail.first['id'];
      await txn.delete('contacts', where: 'id = ?', whereArgs: [localId]);
    }

    await txn.insert('contacts', {'id': id, ...values});
    return id;
  }

  @override
  Future<int> upsertContact(Map<String, dynamic> contact) async {
    final db = await database;
    return db.transaction((txn) => _upsertContactTxn(txn, contact));
  }

  static const int _maxSqlInBatch = 500;

  Future<void> _pruneMissingIds(
    Transaction txn,
    String table,
    Set<int> keepIds, {
    String? whereClause,
  }) async {
    final rows = await txn.query(table, columns: ['id'], where: whereClause);
    final idsToDelete = <int>[];
    for (final row in rows) {
      final id = parseIntId(row['id']);
      if (id != null && !keepIds.contains(id)) {
        idsToDelete.add(id);
      }
    }
    if (idsToDelete.isEmpty) return;

    for (var start = 0; start < idsToDelete.length; start += _maxSqlInBatch) {
      final end = (start + _maxSqlInBatch < idsToDelete.length)
          ? start + _maxSqlInBatch
          : idsToDelete.length;
      final batch = idsToDelete.sublist(start, end);
      final placeholders = List.filled(batch.length, '?').join(', ');
      await txn.delete(table, where: 'id IN ($placeholders)', whereArgs: batch);
    }
  }

  @override
  Future<void> upsertContacts(
    List<Map<String, dynamic>> contacts, {
    bool pruneMissing = false,
  }) async {
    if (contacts.isEmpty && !pruneMissing) return;
    final db = await database;
    await db.transaction((txn) async {
      final remoteIds = <int>{};
      for (final contact in contacts) {
        final id = await _upsertContactTxn(txn, contact);
        remoteIds.add(id);
      }
      if (pruneMissing) {
        await _pruneMissingIds(
          txn,
          'contacts',
          remoteIds,
          whereClause: "sync_status != 'pending'",
        );
      }
    });
  }

  @override
  Future<void> markContactSynced(String email) async {
    final db = await database;
    await db.update(
      'contacts',
      {'sync_status': 'synced'},
      where: 'email = ? COLLATE NOCASE',
      whereArgs: [email.trim()],
    );
  }

  // --------------------------------------------------
  // ROOM METHODS
  // --------------------------------------------------

  @override
  Future<Map<String, dynamic>?> getRoom(int id) async {
    final db = await database;

    final result = await db.query(
      'rooms',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<List<Map<String, dynamic>>> getRooms() async {
    final db = await database;

    final rows = await db.query(
      'rooms',
      orderBy: 'COALESCE(updated_at, created_at) DESC, id DESC',
    );
    final sorted = rows.map((row) => Map<String, dynamic>.from(row)).toList()
      ..sort((a, b) {
        final aTime = parseServerDateTime(a['updated_at'] ?? a['created_at']);
        final bTime = parseServerDateTime(b['updated_at'] ?? b['created_at']);
        if (aTime != null && bTime != null) {
          final order = bTime.compareTo(aTime);
          if (order != 0) return order;
        } else if (aTime != null || bTime != null) {
          return bTime != null ? 1 : -1;
        }
        final aId = parseIntId(a['id']) ?? 0;
        final bId = parseIntId(b['id']) ?? 0;
        return bId.compareTo(aId);
      });
    return sorted;
  }

  @override
  Future<int> insertRoom(Map<String, dynamic> room) {
    return _insertRecord('rooms', room);
  }

  @override
  Future<int> updateRoom(Map<String, dynamic> room) {
    return _updateRecord('rooms', room);
  }

  Future<int> _upsertRoomTxn(
    DatabaseExecutor db,
    Map<String, dynamic> room,
  ) async {
    final id = parseIntId(room['id']);

    if (id == null) {
      throw ArgumentError('Room must have a valid server ID.');
    }

    final rawCreatedAt = room['created_at'];
    final rawUpdatedAt = room['updated_at'] ?? room['last_message_at'];
    final normalizedCreatedAt = rawCreatedAt != null
        ? normalizeTimestampString(rawCreatedAt)
        : null;
    final normalizedUpdatedAt = rawUpdatedAt != null
        ? normalizeTimestampString(rawUpdatedAt)
        : normalizedCreatedAt;

    final rawPeerEmail = room['peer_email']?.toString().trim();
    final peerEmail = (rawPeerEmail == null || rawPeerEmail.isEmpty)
        ? null
        : rawPeerEmail;

    final values = <String, dynamic>{
      'name': room['name'],
      'is_group': room['is_group'],
      'last_message': room['last_message'],
      'created_at': normalizedCreatedAt,
      'updated_at': normalizedUpdatedAt,
      'peer_email': peerEmail,
    };

    if (values['name'] == null) {
      throw ArgumentError('Room name is required.');
    }

    final existing = await db.query(
      'rooms',
      columns: ['updated_at', 'last_message'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      final storedLastMessage =
          existing.first['last_message']?.toString().trim() ?? '';
      final storedTime = parseServerDateTime(existing.first['updated_at']);
      final incomingTime = parseServerDateTime(values['updated_at']);

      // Preserve fresher local activity when an older snapshot (or a
      // timestamp-less stub) arrives after a newer preview is already stored.
      if (storedLastMessage.isNotEmpty &&
          ((storedTime != null && incomingTime == null) ||
              (storedTime != null &&
                  incomingTime != null &&
                  incomingTime.isBefore(storedTime)))) {
        values.remove('last_message');
        values.remove('updated_at');
      }
    }

    // Remove optional null fields so SQLite defaults and existing values remain.
    values.removeWhere((key, value) => value == null);

    final updated = await db.update(
      'rooms',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );

    if (updated == 0) {
      await db.insert('rooms', {'id': id, ...values});
    }

    return id;
  }

  @override
  Future<int> upsertRoom(Map<String, dynamic> room) async {
    final db = await database;
    return _upsertRoomTxn(db, room);
  }

  @override
  Future<void> upsertRooms(
    List<Map<String, dynamic>> rooms, {
    bool pruneMissing = false,
    Set<int> protectedRoomIds = const {},
  }) async {
    if (rooms.isEmpty && !pruneMissing) return;
    final db = await database;
    await db.transaction((txn) async {
      final keepIds = <int>{...protectedRoomIds};
      for (final room in rooms) {
        final id = await _upsertRoomTxn(txn, room);
        keepIds.add(id);
      }
      if (pruneMissing) {
        // Never prune rooms that still hold unsent local messages.
        final pendingRooms = await txn.rawQuery(
          "SELECT DISTINCT room_id FROM messages WHERE delivery_status != 'sent'",
        );
        for (final row in pendingRooms) {
          final pendingRoomId = parseIntId(row['room_id']);
          if (pendingRoomId != null) {
            keepIds.add(pendingRoomId);
          }
        }
        await _pruneMissingIds(txn, 'rooms', keepIds);
      }
    });
  }

  @override
  Future<void> updateRoomLastMessage(
    int roomId,
    String lastMessage, {
    String? updatedAt,
  }) async {
    final db = await database;
    final normalizedUpdatedAt = normalizeTimestampString(updatedAt);
    final incomingTime = parseServerDateTime(normalizedUpdatedAt);

    await db.transaction((txn) async {
      final existing = await txn.query(
        'rooms',
        columns: ['updated_at'],
        where: 'id = ?',
        whereArgs: [roomId],
        limit: 1,
      );
      if (existing.isEmpty) return;

      final storedTime = parseServerDateTime(existing.first['updated_at']);
      if (storedTime != null &&
          incomingTime != null &&
          incomingTime.isBefore(storedTime)) {
        // Socket events can arrive late or be replayed after reconnect. Do not
        // let an older message move the room preview backwards in time.
        return;
      }

      await txn.update(
        'rooms',
        {'last_message': lastMessage, 'updated_at': normalizedUpdatedAt},
        where: 'id = ?',
        whereArgs: [roomId],
      );
    });
  }
  // --------------------------------------------------
  // MESSAGE METHODS
  // --------------------------------------------------

  @override
  Future<Map<String, dynamic>?> getMessage(int id) async {
    final db = await database;

    final result = await db.query(
      'messages',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    return result.isNotEmpty ? result.first : null;
  }

  @override
  Future<List<Map<String, dynamic>>> getAllMessage() async {
    final db = await database;

    final result = await db.query('messages');

    return result;
  }

  @override
  Future<List<Map<String, dynamic>>> getMessages(int roomId) async {
    final db = await database;

    final rows = await db.query(
      'messages',
      where: 'room_id = ?',
      whereArgs: [roomId],
      orderBy: 'created_at ASC, id ASC',
    );

    final sorted = rows.map((row) => Map<String, dynamic>.from(row)).toList()
      ..sort(compareMessagesChronologically);
    return sorted;
  }

  @override
  Future<int> insertMessage(Map<String, dynamic> message) {
    return _insertRecord('messages', message);
  }

  Future<int> _upsertMessageTxn(
    Transaction txn,
    Map<String, dynamic> message,
  ) async {
    final id = parseIntId(message['id']);
    final roomId = parseIntId(message['room_id']);

    final author = message['author']?.toString();
    final content = (message['content'] ?? message['message'])?.toString();

    if (id == null ||
        roomId == null ||
        author == null ||
        author.isEmpty ||
        content == null) {
      throw ArgumentError(
        'Message ID, room ID, author and content are required.',
      );
    }

    final normalizedCreatedAt = normalizeTimestampString(message['created_at']);
    final rawClientId = message['client_message_id']?.toString().trim();
    final clientMessageId = (rawClientId == null || rawClientId.isEmpty)
        ? null
        : rawClientId;

    final values = <String, dynamic>{
      'id': id,
      'room_id': roomId,
      'author_id': parseIntId(message['author_id'] ?? message['sender_id']),
      'author': author,
      'content': content,
      'created_at': normalizedCreatedAt,
      'client_message_id': clientMessageId,
      'delivery_status': message['delivery_status'] ?? 'sent',
      'retry_count': message['retry_count'] ?? 0,
      'last_error': message['last_error'],
    };

    // Ensure the referenced room exists so real-time incoming messages
    // never fail a foreign-key constraint before rooms finish syncing.
    await txn.insert('rooms', {
      'id': roomId,
      'name': message['room_name']?.toString() ?? 'Chat #$roomId',
      'created_at': normalizedCreatedAt,
      'updated_at': normalizedCreatedAt,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);

    if (clientMessageId != null && clientMessageId.isNotEmpty && id > 0) {
      final queuedMessage = await txn.query(
        'messages',
        columns: ['created_at'],
        where: 'client_message_id = ?',
        whereArgs: [clientMessageId],
        limit: 1,
      );
      if (queuedMessage.isNotEmpty) {
        values['created_at'] = queuedMessage.first['created_at'];
      }

      await txn.delete(
        'messages',
        where: 'client_message_id = ? AND id != ?',
        whereArgs: [clientMessageId, id],
      );
    }

    await txn.insert(
      'messages',
      values,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    return id;
  }

  @override
  Future<int> upsertMessage(Map<String, dynamic> message) async {
    final db = await database;
    return db.transaction((txn) => _upsertMessageTxn(txn, message));
  }

  @override
  Future<void> upsertMessages(List<Map<String, dynamic>> messages) async {
    if (messages.isEmpty) return;
    final db = await database;
    await db.transaction((txn) async {
      for (final message in messages) {
        await _upsertMessageTxn(txn, message);
      }
    });
  }

  @override
  Future<List<Map<String, dynamic>>> getPendingMessages() async {
    final db = await database;

    final rows = await db.query(
      'messages',
      where: "delivery_status = 'pending'",
      orderBy: 'created_at ASC, id ASC',
    );
    return rows.map((row) => Map<String, dynamic>.from(row)).toList()
      ..sort(compareMessagesChronologically);
  }

  @override
  Future<void> recoverSendingMessages() async {
    final db = await database;

    // Messages interrupted by an application shutdown
    // must be eligible for sending again.
    await db.update('messages', {
      'delivery_status': 'pending',
      'last_error': null,
    }, where: "delivery_status = 'sending'");
  }

  @override
  Future<int> markMessageSending(String clientMessageId) async {
    final db = await database;

    return db.rawUpdate(
      '''
    UPDATE messages
    SET delivery_status = 'sending',
        retry_count = retry_count + 1,
        last_error = NULL
    WHERE client_message_id = ?
      AND delivery_status != 'sent'
    ''',
      [clientMessageId],
    );
  }

  @override
  Future<int> updateMessageDelivery(
    String clientMessageId,
    String status, {
    String? error,
  }) async {
    final db = await database;

    return db.update(
      'messages',
      {'delivery_status': status, 'last_error': error},
      where: "client_message_id = ? AND delivery_status != 'sent'",
      whereArgs: [clientMessageId],
    );
  }

  // --------------------------------------------------
  // APP SETTINGS METHODS
  // --------------------------------------------------

  @override
  Future<String?> getSetting(String key) async {
    final db = await database;
    final rows = await db.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value']?.toString();
  }

  @override
  Future<void> setSetting(String key, String value) async {
    final db = await database;
    await db.insert('app_settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
