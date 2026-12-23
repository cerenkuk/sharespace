import 'dart:async';
import 'admin_analytics_page.dart';
import 'admin_test_payments_page.dart';
import 'notification_page.dart';
import '../services/api_client.dart';
import 'package:flutter/material.dart';
import 'admin_activity_charts.dart';
import 'admin_distribution_charts.dart';
import 'admin_directory_page.dart';

import 'community_api.dart';
import 'community_chat.dart';

class CommunityEntry extends StatefulWidget {
  const CommunityEntry({this.api, this.session, super.key});
  final CommunityApi? api;
  final ApiClient? session;
  @override
  State<CommunityEntry> createState() => _CommunityEntryState();
}

class _CommunityEntryState extends State<CommunityEntry> {
  late final CommunityApi _api =
      widget.api ?? CommunityApi(session: widget.session);
  late Future<Json> _me;
  @override
  void initState() {
    super.initState();
    _me = _api.object('me');
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
      future: _me,
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return CommunityHome(api: _api, me: snapshot.data!);
        }
        return Scaffold(
            appBar: AppBar(title: const Text('Güven ve iletişim')),
            body: Center(
                child: snapshot.hasError
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(communityError(snapshot.error!)),
                        TextButton(
                            onPressed: () => setState(() {
                                  _me = _api.object('me');
                                }),
                            child: const Text('Yeniden dene'))
                      ])
                    : const CircularProgressIndicator()));
      });
}

class CommunityHome extends StatefulWidget {
  const CommunityHome({required this.api, required this.me, super.key});
  final CommunityApi api;
  final Json me;

  @override
  State<CommunityHome> createState() => _CommunityHomeState();
}

class _CommunityHomeState extends State<CommunityHome> {
  late final _push = CommunityPush(widget.api, () {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Yeni bildiriminiz var.')),
      );
    }
  });
  int unread = 0;
  int messages = 0;
  Timer? _badgeTimer;
  @override
  void initState() {
    super.initState();
    _refreshBadges();
    _badgeTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshBadges());
  }

  Future<void> _refreshBadges() async {
    try {
      final counts = await widget.api.object('notifications/unread');
      if (mounted) {
        setState(() {
          unread = counts['total'] as int? ?? 0;
          messages = counts['messages'] as int? ?? 0;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _badgeTimer?.cancel();
    unawaited(_push.close());
    super.dispose();
  }

  bool _closed = false;
  bool _closing = false;

  Future<void> _leave() async {
    if (_closing) return;
    setState(() => _closing = true);
    try {
      await _push.close();
    } catch (_) {
      // A disconnected client can still leave the local session.
    }
    if (!mounted) return;
    setState(() => _closed = true);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.api;
    return PopScope(
      canPop: _closed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Güven ve iletişim'), actions: [
          IconButton(
              tooltip: 'Ana sayfaya dön',
              icon: const Icon(Icons.arrow_back),
              onPressed: _closing ? null : _leave)
        ]),
        body: ListView(children: [
          _link(Icons.forum_outlined, 'Sohbetler',
              ConversationPage(api: api, userId: widget.me['id'] as String)),
          _link(Icons.notifications_outlined, 'Bildirimler', _notifications()),
          _link(Icons.star_outline, 'Değerlendirmeler', _reviews()),
          _link(Icons.verified_user_outlined, 'Güven puanım', _trust()),
          _link(Icons.flag_outlined, 'Şikâyetlerim', _complaints()),
          _link(Icons.eco_outlined, 'Sürdürülebilirlik raporu',
              _sustainability()),
          if (widget.me['isAdmin'] == true)
            _link(Icons.admin_panel_settings_outlined, 'Yönetici paneli',
                _admin()),
        ]),
      ),
    );
  }

  Widget _link(IconData icon, String title, Widget page) => Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: const BorderSide(color: Color(0xffccc5eb))),
      child: ListTile(
        leading: Badge.count(
            count: title == 'Bildirimler' ? unread : messages,
            isLabelVisible: (title == 'Bildirimler'
                    ? unread
                    : title == 'Sohbetler'
                        ? messages
                        : 0) >
                0,
            child: Icon(icon)),
        title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: _closing
            ? null
            : () async {
                await Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => page));
                await _refreshBadges();
              },
      ));

  Widget _notifications() => NotificationsPage(api: widget.api);

  Widget _reviews() => CommunityDataPage<(List<Json>, List<Json>)>(
        title: 'Değerlendirmeler',
        load: () async => (
          await widget.api.list('reviews/eligible'),
          await widget.api.list('reviews')
        ),
        content: (context, data, refresh) => [
          if (data.$1.isEmpty && data.$2.isEmpty)
            const ListTile(
                title: Text('Değerlendirilecek tamamlanmış kiralama yok.')),
          for (final rental in data.$1)
            ListTile(
              title: Text(rental['itemName'] as String),
              subtitle: Text('İade günü: ${rental['endDate']}'),
              trailing: const Icon(Icons.rate_review_outlined),
              onTap: () => communityForm(context,
                  title: 'Kiralama değerlendirmesi',
                  options: {for (var i = 1; i <= 5; i++) '$i': '$i yıldız'},
                  field: 'Yorum',
                  requiredText: false,
                  submit: (stars, text) => widget.api.request('reviews',
                          method: 'POST',
                          body: {
                            'reservationId': rental['id'],
                            'stars': int.parse(stars),
                            'comment': text
                          }),
                  saved: refresh),
            ),
          for (final row in data.$2)
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: Text(
                  '${row['stars']} / 5 · ${row['authorId'] == widget.me['id'] ? 'Verdiğim' : 'Aldığım'}'),
              subtitle: Text(row['comment'] as String),
            ),
        ],
      );

  Widget _trust() => CommunityDataPage<Json>(
        title: 'Güven puanım',
        load: () => widget.api.object('trust'),
        content: (context, data, _) {
          final score = data['score'] as int?;
          final inputs = data['inputs'] as Json;
          final weights = data['weights'] as Json;
          return [
            Text(
                score == null
                    ? data['label'] as String
                    : '$score / 100 · ${data['label']}',
                style: Theme.of(context).textTheme.headlineSmall),
            if (score == null)
              Text(
                  'En az ${weights['minimumCompleted']} tamamlanmış kiralama gerekir.'),
            ListTile(
                title: Text('Zamanında iade (%${weights['onTime']})'),
                subtitle: Text(
                    '${inputs['onTime']} / ${inputs['returns']} kayıtlı iade')),
            ListTile(
                title:
                    Text('Tamamlanan kiralamalar (%${weights['completed']})'),
                subtitle: Text('${inputs['completed']} tamamlandı')),
            ListTile(
                title: Text('Değerlendirmeler (%${weights['reviews']})'),
                subtitle: Text(
                    'Ortalama: ${(inputs['averageStars'] as num?)?.toStringAsFixed(1) ?? 'Veri yok'}')),
            ListTile(
                title:
                    Text('İptal ve anlaşmazlık (%${weights['incidentFree']})'),
                subtitle: Text(
                    '${inputs['cancelled']} iptal · ${inputs['disputed']} haklı bulunan anlaşmazlık')),
            ListTile(
                title: Text('Doğrulanan işlemler (%${weights['verified']})'),
                subtitle:
                    Text('${inputs['verified']} teslim ve iade doğrulandı')),
          ];
        },
      );

  Widget _complaints() => CommunityDataPage<(List<Json>, Json)>(
        title: 'Şikâyetlerim',
        load: () async => (
          await widget.api.list('complaints'),
          await widget.api.object('complaint-targets')
        ),
        content: (context, data, refresh) {
          final targets = {
            for (final category in {
              'listings': 'listing',
              'users': 'user',
              'rentals': 'rental'
            }.entries)
              for (final target in (data.$2[category.key] as List).cast<Json>())
                '${category.value}/${target['id']}':
                    '${_targetLabel(category.value)} · ${target['name']}',
          };
          return [
            FilledButton(
                onPressed: targets.isEmpty
                    ? null
                    : () => communityForm(context,
                            title: 'Şikâyet oluştur',
                            options: targets,
                            field: 'Şikâyet açıklaması',
                            submit: (target, description) {
                          final parts = target.split('/');
                          return widget.api.request('complaints',
                              method: 'POST',
                              body: {
                                'targetType': parts.first,
                                'targetId': parts.last,
                                'description': description
                              });
                        }, saved: refresh),
                child: const Text('Şikâyet oluştur')),
            if (data.$1.isEmpty)
              const ListTile(title: Text('Henüz şikâyet yok.')),
            for (final row in data.$1)
              ListTile(
                title: Text(row['description'] as String),
                subtitle: Text(
                    '${_targetLabel(row['targetType'])} · ${_status(row['status'])}'
                    '${(row['resolution'] as String).isEmpty ? '' : '\n${row['resolution']}'}'),
              ),
          ];
        },
      );

  Widget _sustainability() => CommunityDataPage<Json>(
        title: 'Sürdürülebilirlik raporu',
        load: () => widget.api.object('sustainability'),
        content: (context, data, _) => [
          ListTile(
              leading: const Icon(Icons.check_circle_outline),
              title: const Text('Tamamlanan kiralamalar'),
              trailing: Text('${data['completedRentals']}')),
          ListTile(
              leading: const Icon(Icons.recycling),
              title: const Text('Yeniden kullanılan farklı eşyalar'),
              trailing: Text('${data['reusedItems']}')),
          Padding(
              padding: const EdgeInsets.all(12),
              child: Text(data['methodology'] as String)),
        ],
      );

  Widget _admin() => adminPanel(widget.api);
}

Widget adminPanel(CommunityApi api, {bool embedded = false}) {
  var page = 0;
  DateTime? refreshedAt;
  return CommunityDataPage<Json>(
    embedded: embedded,
    title: 'Yönetici paneli',
    load: () async {
      final data = await api.object('admin?page=$page');
      refreshedAt = DateTime.now();
      return data;
    },
    content: (context, data, refresh) {
      final stats = data['stats'] as Json;
      final complaints = (data['complaints'] as List).cast<Json>();
      return [
        Text(
            '${stats['users']} kullanıcı · ${stats['listings']} ilan · ${stats['rentals']} kiralama'),
        Text(
            '${stats['completedRentals']} tamamlanan kiralama · ${stats['openComplaints']} açık şikâyet'),
        if (refreshedAt != null)
          Text(
              'Son yenileme: ${communityDate(context, refreshedAt!.toIso8601String())}'),
        AdminDashboardCharts(api: api, key: ObjectKey(data)),
        Wrap(spacing: 8, runSpacing: 8, children: [
          OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) =>
                          AdminDirectoryPage(api: api, listings: true))),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('İlanları ara / yönet')),
          OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                      builder: (_) =>
                          AdminDirectoryPage(api: api, listings: false))),
              icon: const Icon(Icons.people_outline),
              label: const Text('Kullanıcıları ara')),
        ]),
        if (data['categoryDistribution'] is List)
          AdminCategoryChart(
              rows: (data['categoryDistribution'] as List).cast<Json>()),
        if (data['cityDistribution'] is List)
          AdminCityChart(rows: (data['cityDistribution'] as List).cast<Json>()),
        if (data['popularListings'] is List) ...[
          const Text('En çok kiralanan ilanlar',
              style: TextStyle(fontWeight: FontWeight.w700)),
          const Text('Tamamlanmış kiralama sayısına göre ilk 5'),
          if ((data['popularListings'] as List).isEmpty)
            const Text('Henüz tamamlanmış kiralama yok.'),
          for (final row in (data['popularListings'] as List).cast<Json>())
            ListTile(
                title: Text('${row['name']}'),
                subtitle: Text('${row['count']} tamamlanmış kiralama')),
        ],
        Text(
            'İşlem bekleyenler: ${(stats['rentalStatuses'] as List? ?? []).cast<Json>().where((r) => r['status'] == 'Pending').fold<int>(0, (sum, r) => sum + (r['count'] as int))} kiralama talebi · ${stats['openComplaints']} açık şikâyet'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in {
              'Toplam kullanıcı': stats['users'],
              'Toplam ilan': stats['listings'],
              'Toplam kiralama': stats['rentals'],
              if (stats.containsKey('activeListings'))
                'Aktif ilan': stats['activeListings'],
              if (stats.containsKey('inactiveListings'))
                'Pasif ilan': stats['inactiveListings'],
            }.entries)
              SizedBox(
                width: 160,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.key),
                        Text('${entry.value}',
                            style: Theme.of(context).textTheme.headlineSmall),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (stats['rentalStatuses'] is List) ...[
          const SizedBox(height: 12),
          const Text('Kiralama durumları'),
          for (final row in (stats['rentalStatuses'] as List).cast<Json>())
            ListTile(
              title: Text({
                    'Pending': 'Onay bekliyor',
                    'Approved': 'Onaylandı',
                    'Active': 'Devam ediyor',
                    'Completed': 'Tamamlandı',
                    'Rejected': 'Reddedildi',
                    'Cancelled': 'İptal edildi',
                  }[row['status']] ??
                  '${row['status']}'),
              trailing: Text('${row['count']}'),
            ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => AdminAnalyticsPage(api: api))),
          icon: const Icon(Icons.bar_chart),
          label: const Text('Günlük / aylık grafikler ve tarih filtresi'),
        ),
        const Text('Şikâyetler'),
        OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => AdminTestPaymentsPage(api: api))),
            icon: const Icon(Icons.science_outlined),
            label: const Text('Test ödeme kayıtları ve iadeler')),
        if (complaints.isEmpty)
          const ListTile(title: Text('Bu sayfada şikâyet yok.')),
        for (final row in complaints)
          ListTile(
            title: Text(row['description'] as String),
            subtitle: Text(
                '${_targetLabel(row['targetType'])} · ${_status(row['status'])}\n'
                'Bildiren: ${row['reporterId']}\nHedef: ${row['targetId']}\n${row['resolution']}'),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => communityForm(context,
                title: 'Şikâyeti güncelle',
                options: _statuses,
                field: 'Çözüm açıklaması',
                initialText: row['resolution'] as String,
                initialSelection: row['status'] as String,
                requiredText: false, submit: (status, resolution) {
              if ((status == 'upheld' || status == 'dismissed') &&
                  resolution.isEmpty) {
                throw const CommunityException(
                    'Karar için çözüm açıklaması girin.');
              }
              return api.request('admin/complaints/${row['id']}',
                  method: 'PATCH',
                  body: {'status': status, 'resolution': resolution});
            }, saved: refresh),
          ),
        Row(children: [
          if (page > 0)
            TextButton(
                onPressed: () {
                  page--;
                  refresh();
                },
                child: const Text('Önceki')),
          if (complaints.length == 50)
            TextButton(
                onPressed: () {
                  page++;
                  refresh();
                },
                child: const Text('Sonraki')),
        ]),
        const Text('İlanlar'),
        for (final listing in (data['listings'] as List).cast<Json>())
          ListTile(
            title: Text(listing['name'] as String),
            subtitle:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Sahip: ${listing['ownerId']}'),
              listing['removed'] == true
                  ? const Text('Yayından kaldırıldı')
                  : TextButton(
                      child: const Text('Yayından kaldır'),
                      onPressed: () async {
                        final confirm = await showDialog<bool>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                                  title: const Text(
                                      'İlan yayından kaldırılsın mı?'),
                                  content: Text(listing['name'] as String),
                                  actions: [
                                    TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, false),
                                        child: const Text('Vazgeç')),
                                    FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, true),
                                        child: const Text('Kaldır')),
                                  ],
                                ));
                        if (confirm == true && context.mounted) {
                          await communityAction(context, () async {
                            await api.request(
                                'admin/listings/${listing['id']}/remove',
                                method: 'PUT');
                            refresh();
                          });
                        }
                      }),
            ]),
          ),
        const Text('Kullanıcılar'),
        for (final user in (data['users'] as List).cast<Json>())
          ListTile(
            title: Text(user['name'] as String),
            subtitle: Text(user['id'] as String),
            trailing: Text(user['isAdmin'] == true ? 'Yönetici' : 'Üye'),
          ),
      ];
    },
  );
}

const _statuses = {
  'open': 'Açık',
  'reviewing': 'İnceleniyor',
  'upheld': 'Haklı bulundu',
  'dismissed': 'Reddedildi'
};
String _status(dynamic status) => _statuses[status] ?? '$status';
String _targetLabel(dynamic type) => switch (type) {
      'listing' => 'İlan',
      'user' => 'Kullanıcı',
      _ => 'Kiralama',
    };

String communityDate(BuildContext context, dynamic value) {
  final date = DateTime.tryParse('$value')?.toLocal();
  if (date == null) return '';
  final localizations = MaterialLocalizations.of(context);
  return '${localizations.formatCompactDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
}

Future<void> communityAction(
    BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(communityError(error))));
    }
  }
}

class CommunityDataPage<T> extends StatefulWidget {
  const CommunityDataPage(
      {required this.title,
      required this.load,
      required this.content,
      this.embedded = false,
      this.refreshEvents,
      super.key});
  final String title;
  final bool embedded;
  final Stream<Object?>? refreshEvents;
  final Future<T> Function() load;
  final List<Widget> Function(BuildContext, T, VoidCallback) content;

  @override
  State<CommunityDataPage<T>> createState() => _CommunityDataPageState<T>();
}

class _CommunityDataPageState<T> extends State<CommunityDataPage<T>> {
  late Future<T> _data = widget.load();
  StreamSubscription<Object?>? _updates;

  @override
  void initState() {
    super.initState();
    _updates = widget.refreshEvents?.listen((_) => _refresh());
  }

  @override
  void dispose() {
    unawaited(_updates?.cancel());
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted) return;
    final next = widget.load();
    setState(() {
      _data = next;
    });
    try {
      await next;
    } catch (_) {/* FutureBuilder shows the error. */}
  }

  @override
  Widget build(BuildContext context) => widget.embedded
      ? Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: Row(children: [
                Expanded(
                    child: Text(widget.title,
                        style: Theme.of(context).textTheme.headlineSmall)),
                IconButton(
                    tooltip: 'Yönetimi yenile',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh)),
              ])),
          Expanded(child: _body()),
        ])
      : Scaffold(
          appBar: AppBar(title: Text(widget.title), actions: [
            IconButton(
                tooltip: 'Yenile',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh))
          ]),
          body: _body(),
        );

  Widget _body() => FutureBuilder<T>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
                child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(communityError(snapshot.error!)),
                TextButton(
                    onPressed: _refresh, child: const Text('Tekrar dene'))
              ],
            ));
          }
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: widget
                  .content(context, snapshot.requireData, _refresh)
                  .map((child) => Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.symmetric(
                            vertical: 7, horizontal: 4),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .87),
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xffcec0e4)),
                            boxShadow: [
                              BoxShadow(
                                  color: const Color(0xff685486)
                                      .withValues(alpha: .06),
                                  blurRadius: 16,
                                  offset: const Offset(0, 5))
                            ]),
                        child:
                            Material(color: Colors.transparent, child: child),
                      ))
                  .toList(),
            ),
          );
        },
      );
}

Future<void> communityForm(
  BuildContext context, {
  required String title,
  required Map<String, String> options,
  required String field,
  required Future<dynamic> Function(String, String) submit,
  required VoidCallback saved,
  bool requiredText = true,
  String initialText = '',
  String? initialSelection,
}) async {
  final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CommunityForm(
            title: title,
            options: options,
            field: field,
            submit: submit,
            requiredText: requiredText,
            initialText: initialText,
            initialSelection: initialSelection,
          ));
  if (result == true && context.mounted) saved();
}

class _CommunityForm extends StatefulWidget {
  const _CommunityForm({
    required this.title,
    required this.options,
    required this.field,
    required this.submit,
    required this.requiredText,
    required this.initialText,
    required this.initialSelection,
  });
  final String title;
  final Map<String, String> options;
  final String field;
  final Future<dynamic> Function(String, String) submit;
  final bool requiredText;
  final String initialText;
  final String? initialSelection;

  @override
  State<_CommunityForm> createState() => _CommunityFormState();
}

class _CommunityFormState extends State<_CommunityForm> {
  late final _text = TextEditingController(text: widget.initialText);
  late var _selection = widget.initialSelection ?? widget.options.keys.first;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final text = _text.text.trim();
    if (widget.requiredText && text.isEmpty) {
      setState(() => _error = 'Açıklama girin.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.submit(_selection, text);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = communityError(error);
          _busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: AlertDialog(
          title: Text(widget.title),
          content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButton<String>(
              value: _selection,
              isExpanded: true,
              items: [
                for (final entry in widget.options.entries)
                  DropdownMenuItem(
                      value: entry.key,
                      child: Text(entry.value, overflow: TextOverflow.ellipsis))
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value != null) setState(() => _selection = value);
                    },
            ),
            TextField(
                controller: _text,
                enabled: !_busy,
                maxLength: 2000,
                maxLines: 3,
                decoration: InputDecoration(
                    labelText: widget.field, errorText: _error)),
          ])),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Kaydediliyor…' : 'Kaydet')),
          ],
        ),
      );
}
