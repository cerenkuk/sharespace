import 'package:flutter/material.dart';
import 'community_api.dart';

class AdminDirectoryPage extends StatefulWidget {
  const AdminDirectoryPage(
      {required this.api, required this.listings, super.key});
  final CommunityApi api;
  final bool listings;
  @override
  State<AdminDirectoryPage> createState() => _AdminDirectoryPageState();
}

class _AdminDirectoryPageState extends State<AdminDirectoryPage> {
  final _search = TextEditingController();
  String _query = '', _filter = 'all';
  late Future<Json> _data = widget.api.object('admin');
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final next = widget.api.object('admin');
    setState(() => _data = next);
    try {
      await next;
    } catch (_) {/* Rendered by FutureBuilder. */}
  }

  Future<void> _remove(Json row) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: const Text('İlan yayından kaldırılsın mı?'),
                content: Text('${row['name']}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog, false),
                      child: const Text('Vazgeç')),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: const Text('Kaldır')),
                ]));
    if (confirmed != true || !mounted) return;
    try {
      await widget.api
          .request('admin/listings/${row['id']}/remove', method: 'PUT');
      await _refresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(communityError(error))));
      }
    }
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll('ı', 'i').replaceAll('i̇', 'i');
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title:
                Text(widget.listings ? 'İlan yönetimi' : 'Kullanıcı yönetimi'),
            actions: [
              IconButton(
                  tooltip: 'Yenile',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh)),
            ]),
        body: FutureBuilder<Json>(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                    child: SingleChildScrollView(
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(communityError(snapshot.error!)),
                  TextButton(
                      onPressed: _refresh, child: const Text('Tekrar dene')),
                ])));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.requireData;
              final users = (data['users'] as List).cast<Json>();
              final names = {
                for (final user in users) '${user['id']}': '${user['name']}'
              };
              final rows = (widget.listings
                      ? (data['listings'] as List).cast<Json>()
                      : users)
                  .where((row) {
                final text =
                    '${row['name']} ${widget.listings ? names[row['ownerId']] ?? '' : ''}';
                final match = _normalize(text).contains(_normalize(_query));
                final active =
                    row['isActive'] != false && row['removed'] != true;
                return match &&
                    (_filter == 'all' ||
                        _filter == 'active' && active ||
                        _filter == 'inactive' && !active ||
                        _filter == 'moderated' && row['removed'] == true);
              }).toList();
              return RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    TextField(
                        controller: _search,
                        key: const ValueKey('admin-directory-search'),
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                            labelText: widget.listings
                                ? 'İlan veya ilan sahibi ara'
                                : 'Kullanıcı adı ara',
                            prefixIcon: const Icon(Icons.search))),
                    const SizedBox(height: 12),
                    if (widget.listings)
                      Wrap(spacing: 8, runSpacing: 4, children: [
                        for (final entry in {
                          'all': 'Tümü',
                          'active': 'Aktif',
                          'inactive': 'Pasif',
                          'moderated': 'Kaldırılan'
                        }.entries)
                          ChoiceChip(
                              label: Text(entry.value),
                              selected: _filter == entry.key,
                              onSelected: (_) =>
                                  setState(() => _filter = entry.key)),
                      ]),
                    Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text('${rows.length} kayıt gösteriliyor')),
                    if (rows.isEmpty)
                      const Card(
                          child: Padding(
                              padding: EdgeInsets.all(24),
                              child:
                                  Text('Bu arama ve filtrelerde kayıt yok.'))),
                    for (final row in rows)
                      Card(
                          child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text('${row['name']}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    const SizedBox(height: 8),
                                    if (widget.listings) ...[
                                      Text(
                                          'İlan sahibi: ${names[row['ownerId']] ?? 'Kullanıcı'}'),
                                      Text(row['removed'] == true
                                          ? 'Yönetici tarafından kaldırılmış'
                                          : row['isActive'] == false
                                              ? 'Pasif ilan'
                                              : 'Aktif ilan'),
                                      if (row['removed'] != true)
                                        TextButton.icon(
                                            onPressed: () => _remove(row),
                                            icon: const Icon(
                                                Icons.visibility_off_outlined),
                                            label:
                                                const Text('Yayından kaldır')),
                                    ] else ...[
                                      Text(row['isAdmin'] == true
                                          ? 'Yönetici'
                                          : 'Üye'),
                                      SelectableText(
                                          'Kullanıcı no: ${row['id']}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall),
                                    ],
                                  ]))),
                  ]));
            }),
      );
}
