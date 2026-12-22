import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';

import 'community_api.dart';
import 'community_pages.dart';

class ConversationEntryPage extends StatefulWidget {
  const ConversationEntryPage({required this.api, this.userId, super.key});
  final CommunityApi api;
  final String? userId;
  @override
  State<ConversationEntryPage> createState() => _ConversationEntryPageState();
}

class _ConversationEntryPageState extends State<ConversationEntryPage> {
  late Future<String> _identity = _loadIdentity();
  Future<String> _loadIdentity() async {
    final known = widget.userId ?? await widget.api.session.accountId();
    if (known != null && known.isNotEmpty) return known;
    return (await widget.api.object('me'))['id'] as String;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
      future: _identity,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return ConversationPage(api: widget.api, userId: snapshot.data!);
        }
        return Scaffold(
            appBar: AppBar(title: const Text('Sohbetler')),
            body: Center(
                child: snapshot.hasError
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        const Text(
                            'Sohbetler yüklenemedi. Bağlantını kontrol et.'),
                        TextButton.icon(
                            onPressed: () => setState(() {
                                  _identity = _loadIdentity();
                                }),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tekrar dene')),
                      ])
                    : const CircularProgressIndicator()));
      });
}

class ConversationPage extends StatefulWidget {
  const ConversationPage({required this.api, required this.userId, super.key});
  final CommunityApi api;
  final String userId;
  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  String _query = '';
  bool _starting = false;
  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).take(2);
    return parts.isEmpty ? '?' : parts.map((x) => x[0]).join().toUpperCase();
  }

  String _time(BuildContext context, Json? message) {
    final date =
        DateTime.tryParse(message?['createdAt'] as String? ?? '')?.toLocal();
    if (date == null) return 'Yeni';
    final now = DateTime.now();
    return DateUtils.isSameDay(date, now)
        ? MaterialLocalizations.of(context).formatTimeOfDay(
            TimeOfDay.fromDateTime(date),
            alwaysUse24HourFormat: true)
        : MaterialLocalizations.of(context).formatShortDate(date);
  }

  Future<void> _newChat(VoidCallback refresh) async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      final people = await widget.api.list('people');
      if (!mounted) return;
      String query = '';
      final selected = await showDialog<Json>(
          context: context,
          builder: (dialog) => StatefulBuilder(builder: (dialog, update) {
                final matches = people
                    .where((u) => (u['name'] as String)
                        .toLowerCase()
                        .contains(query.toLowerCase()))
                    .toList();
                return AlertDialog(
                    title: const Text('Yeni sohbet'),
                    content: SizedBox(
                        width: 420,
                        height: max(
                            180.0,
                            min(
                                420.0,
                                (MediaQuery.sizeOf(dialog).height -
                                        MediaQuery.viewInsetsOf(dialog)
                                            .bottom) *
                                    .5)),
                        child: Column(children: [
                          TextField(
                              onChanged: (v) => update(() => query = v),
                              decoration: const InputDecoration(
                                  hintText: 'Kişi ara',
                                  prefixIcon: Icon(Icons.search))),
                          const SizedBox(height: 12),
                          Expanded(
                              child: matches.isEmpty
                                  ? const Center(
                                      child: Text('Kişi bulunamadı.'))
                                  : ListView.builder(
                                      itemCount: matches.length,
                                      itemBuilder: (context, index) {
                                        final user = matches[index];
                                        return ListTile(
                                            leading: CircleAvatar(
                                                child: Text(_initials(
                                                    user['name'] as String))),
                                            title: Text(user['name'] as String),
                                            onTap: () =>
                                                Navigator.pop(dialog, user));
                                      })),
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: const Text('Kapat'))
                    ]);
              }));
      if (selected == null) return;
      final row = await widget.api.request('conversations',
          method: 'POST', body: {'peerId': selected['id']}) as Json;
      if (mounted) {
        await _open(row['id'] as String, selected['name'] as String, refresh);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Sohbet başlatılamadı. Tekrar dene.')));
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) => CommunityDataPage<List<Json>>(
        title: 'Sohbetler',
        refreshEvents:
            CommunityApi.readChanges.where((url) => url == widget.api.baseUrl),
        load: () => widget.api.list('conversations'),
        content: (context, rows, refresh) {
          final visible = rows
              .where((r) =>
                  ('${r['peerName']} ${(r['lastMessage'] as Json?)?['body'] ?? ''}')
                      .toLowerCase()
                      .contains(_query.toLowerCase()))
              .toList();
          return [
            TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                    hintText: 'Sohbetlerinde ara',
                    prefixIcon: Icon(Icons.search_rounded))),
            FilledButton.icon(
                onPressed: _starting ? null : () => _newChat(refresh),
                icon: const Icon(Icons.edit_square),
                label: Text(_starting ? 'Açılıyor…' : 'Yeni sohbet başlat')),
            if (visible.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(children: [
                    Icon(Icons.forum_outlined, size: 40),
                    SizedBox(height: 12),
                    Text(
                        'Burada henüz sohbet yok. Bir ilan sahibine mesaj göndererek başlayabilirsin.',
                        textAlign: TextAlign.center)
                  ])),
            for (final row in visible)
              Builder(builder: (context) {
                final last = row['lastMessage'] as Json?;
                final count = row['unreadCount'] as int? ?? 0;
                final name = row['peerName'] as String? ?? 'Kullanıcı';
                return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    leading: Badge.count(
                        count: count,
                        isLabelVisible: count > 0,
                        child: CircleAvatar(
                            radius: 25,
                            backgroundColor: const Color(0xffe2dcfa),
                            child: Text(_initials(name),
                                style: const TextStyle(
                                    color: Color(0xff5556a3),
                                    fontWeight: FontWeight.w800)))),
                    title: Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight:
                                count > 0 ? FontWeight.w800 : FontWeight.w600)),
                    subtitle: Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(
                            last == null
                                ? 'İlk mesajı gönder'
                                : '${last['senderId'] == widget.userId ? 'Sen: ' : ''}${last['body']}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontWeight: count > 0
                                    ? FontWeight.w600
                                    : FontWeight.normal))),
                    trailing: Text(_time(context, last),
                        style: Theme.of(context).textTheme.labelSmall),
                    onTap: () => _open(row['id'] as String, name, refresh));
              }),
          ];
        },
      );
  Future<void> _open(String id, String name, VoidCallback refresh) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => CommunityChat(
            api: widget.api, id: id, name: name, userId: widget.userId)));
    if (mounted) refresh();
  }
}

class CommunityChat extends StatefulWidget {
  const CommunityChat(
      {required this.api,
      required this.id,
      required this.name,
      required this.userId,
      this.focusMessageId,
      this.initialDraft,
      super.key});
  final CommunityApi api;
  final String id;
  final String name;
  final String? focusMessageId;
  final String? initialDraft;
  final String userId;

  @override
  State<CommunityChat> createState() => _CommunityChatState();
}

class _CommunityChatState extends State<CommunityChat> {
  final _text = TextEditingController();
  final _focusKey = GlobalKey();
  bool _focused = false;
  String? _pendingRead;
  bool _reading = false;
  Timer? _readRetry;
  Future<void> _markRead(String id) async {
    _pendingRead = id;
    await _flushRead();
  }

  Future<void> _flushRead() async {
    if (!mounted || _pendingRead == null || _reading) return;
    _readRetry?.cancel();
    if (ModalRoute.of(context)?.isCurrent != true) {
      _readRetry = Timer(const Duration(seconds: 2), _flushRead);
      return;
    }
    _reading = true;
    final id = _pendingRead!;
    try {
      await widget.api.request('conversations/${widget.id}/read',
          method: 'PUT', body: {'lastMessageId': id});
      if (_pendingRead == id) _pendingRead = null;
    } catch (_) {
      // Keep the cursor until the server acknowledges the read.
      if (mounted) _readRetry = Timer(const Duration(seconds: 2), _flushRead);
    } finally {
      _reading = false;
    }
    if (mounted && _pendingRead != null && _readRetry?.isActive != true) {
      unawaited(_flushRead());
    }
  }

  final _messages = <String, Json>{};
  WebSocket? _socket;
  Timer? _retry;
  bool _live = false;
  bool _connecting = false;
  bool _loading = true;
  bool _olderLoading = false;
  bool _hasOlder = false;
  bool _sending = false;
  String? _draftId;
  String? _submittedBody;
  String? _error;
  String? _historyError;
  Json? _oldestPageMessage;

  String get _path => 'conversations/${widget.id}/messages';

  @override
  void initState() {
    super.initState();
    _text.text = widget.initialDraft ?? '';
    unawaited(_loadRecent());
    unawaited(_connect());
  }

  void _merge(Iterable<Json> items) {
    for (final item in items) {
      _messages[item['id'] as String] = item;
    }
  }

  Future<void> _loadRecent() async {
    try {
      final rows = await widget.api.list(_path);
      if (widget.focusMessageId != null && !_focused) {
        final targetRows =
            await widget.api.list('$_path?aroundId=${widget.focusMessageId}');
        _merge(targetRows);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final targetContext = _focusKey.currentContext;
          if (mounted && targetContext != null) {
            _focused = true;
            Scrollable.ensureVisible(targetContext,
                alignment: .5, duration: const Duration(milliseconds: 300));
          }
        });
      }
      if (rows.isNotEmpty) unawaited(_markRead(rows.last['id'] as String));
      if (!mounted) return;
      setState(() {
        _merge(rows);
        if (_oldestPageMessage == null && rows.isNotEmpty) {
          _oldestPageMessage = rows.first;
          _hasOlder = rows.length == 50;
        }
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = communityError(error);
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadEarlier() async {
    final cursor = _oldestPageMessage;
    if (cursor == null || _olderLoading) return;
    setState(() {
      _olderLoading = true;
      _historyError = null;
    });
    try {
      final query = Uri(queryParameters: {
        'before': '${cursor['createdAt']}',
        'beforeId': '${cursor['id']}'
      });
      final rows = await widget.api.list('$_path?${query.query}');
      if (!mounted) return;
      setState(() {
        _merge(rows);
        if (rows.isNotEmpty) _oldestPageMessage = rows.first;
        _hasOlder = rows.length == 50;
        _olderLoading = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _historyError = communityError(error);
          _olderLoading = false;
        });
      }
    }
  }

  Future<void> _connect() async {
    if (_connecting || !mounted) return;
    _connecting = true;
    Timer? heartbeat;
    try {
      final socket = await widget.api.connect();
      if (!mounted) {
        await socket.close();
        return;
      }
      _socket = socket;
      socket.pingInterval = const Duration(seconds: 15);
      socket.add('{"protocol":"json","version":1}\x1e');
      heartbeat = Timer.periodic(const Duration(seconds: 10), (_) {
        if (socket.readyState == WebSocket.open) socket.add('{"type":6}\x1e');
      });
      var handshake = false;
      await for (final frame in socket) {
        if (!mounted) break;
        for (final part in (frame as String)
            .split('\x1e')
            .where((line) => line.isNotEmpty)) {
          final event = jsonDecode(part) as Json;
          if (!handshake) {
            if (event.containsKey('error')) {
              throw const CommunityException('Canlı bağlantı kurulamadı.');
            }
            handshake = true;
            setState(() => _live = true);
            unawaited(_loadRecent());
          } else if (event['type'] == 7) {
            await socket.close();
            break;
          } else if (event['target'] == 'MessageAdded') {
            final message = (event['arguments'] as List).first as Json;
            if (message['conversationId'] == widget.id) {
              setState(() => _merge([message]));
              unawaited(_markRead(message['id'] as String));
            }
          }
        }
      }
    } catch (_) {
      // REST remains available while the live connection reconnects.
    } finally {
      heartbeat?.cancel();
      await _socket?.close();
      _socket = null;
      _connecting = false;
      if (mounted) {
        setState(() => _live = false);
        _retry = Timer(const Duration(seconds: 5), _connect);
      }
    }
  }

  String _newMessageId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex =
        bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    if (_submittedBody != body) {
      _submittedBody = body;
      _draftId = _newMessageId();
    }
    setState(() => _sending = true);
    try {
      final row = await widget.api.request(_path,
          method: 'POST', body: {'body': body, 'messageId': _draftId}) as Json;
      if (!mounted) return;
      _draftId = null;
      _submittedBody = null;
      _text.clear();
      setState(() => _merge([row]));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(communityError(error))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    _readRetry?.cancel();
    _socket?.close();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _messages.values.toList()
      ..sort((a, b) {
        final date = DateTime.parse(a['createdAt'] as String)
            .compareTo(DateTime.parse(b['createdAt'] as String));
        return date == 0
            ? (a['id'] as String).compareTo(b['id'] as String)
            : date;
      });
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(widget.name), actions: [
        IconButton(
            tooltip: 'Mesajları yenile',
            icon: const Icon(Icons.refresh),
            onPressed: _loadRecent),
      ]),
      body: SafeArea(
          child: Column(children: [
        if (!_live)
          const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Canlı bağlantı bekleniyor…')),
        if (_error != null)
          TextButton(onPressed: _loadRecent, child: Text('$_error · Yenile')),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : rows.isEmpty
                  ? Center(
                      child: Text(_error == null
                          ? 'İlk mesajınızı yazın.'
                          : 'Mesajlar yüklenemedi.'))
                  : SingleChildScrollView(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      child: Column(children: [
                        if (_historyError != null) Text(_historyError!),
                        if (_hasOlder)
                          TextButton(
                              onPressed: _olderLoading ? null : _loadEarlier,
                              child: Text(_olderLoading
                                  ? 'Yükleniyor…'
                                  : 'Önceki mesajları yükle')),
                        for (final row in rows)
                          Align(
                            key: row['id'] == widget.focusMessageId
                                ? _focusKey
                                : null,
                            alignment: row['senderId'] == widget.userId
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(12),
                              constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.sizeOf(context).width * 0.8),
                              decoration: BoxDecoration(
                                color: row['id'] == widget.focusMessageId
                                    ? colors.tertiaryContainer
                                    : row['senderId'] == widget.userId
                                        ? colors.primaryContainer
                                        : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(20),
                                border:
                                    Border.all(color: const Color(0xffc7c1e5)),
                              ),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(row['body'] as String),
                                    Text(
                                        communityDate(
                                            context, row['createdAt']),
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall),
                                  ]),
                            ),
                          ),
                      ]),
                    ),
        ),
        Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: _text,
                      enabled: !_sending,
                      maxLength: 2000,
                      maxLines: 3,
                      minLines: 1,
                      decoration: const InputDecoration(
                          hintText: 'Mesaj yazın', counterText: ''))),
              IconButton.filled(
                  tooltip: 'Gönder',
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send)),
            ])),
      ])),
    );
  }
}
