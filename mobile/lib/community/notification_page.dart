import 'notification_preferences_page.dart';
import 'package:flutter/material.dart';
import 'community_api.dart';
import 'community_chat.dart';
import 'community_pages.dart';
import '../rental_detail_page.dart';

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({required this.api, super.key});
  final CommunityApi api;

  Future<void> _open(
      BuildContext context, Json row, VoidCallback refresh) async {
    await communityAction(context, () async {
      if (row['readAt'] == null) {
        await api.request('notifications/${row['id']}/read', method: 'PUT');
      }
      if (!context.mounted) return;
      final rental = row['reservationId'] as String?;
      final conversation = row['conversationId'] as String?;
      if (rental != null) {
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    RentalDetailPage(id: rental, session: api.session)));
      } else if (conversation != null) {
        final me = await api.object('me');
        final rows = await api.list('conversations');
        final match = rows.where((x) => x['id'] == conversation).firstOrNull;
        if (!context.mounted) return;
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => CommunityChat(
                    api: api,
                    id: conversation,
                    name: match?['peerName'] as String? ?? 'Sohbet',
                    userId: me['id'] as String,
                    focusMessageId: row['messageId'] as String?)));
      } else if (row['kind'] == 'message') {
        final me = await api.object('me');
        if (!context.mounted) return;
        await Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    ConversationPage(api: api, userId: me['id'] as String)));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Bu eski bildirim için bağlantı bulunmuyor.')));
      }
      if (context.mounted) refresh();
    });
  }

  @override
  Widget build(BuildContext context) => CommunityDataPage<List<Json>>(
        title: 'Bildirimler',
        refreshEvents:
            CommunityApi.readChanges.where((url) => url == api.baseUrl),
        load: () => api.list('notifications'),
        content: (context, rows, refresh) => [
          OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => NotificationPreferencesPage(api: api))),
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Bildirim tercihleri')),
          OutlinedButton(
              onPressed: () => communityAction(context, () async {
                    final push = CommunityPush(api, () {});
                    try {
                      await push.enable();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Telefon bildirimleri etkinleştirildi.')));
                      }
                    } finally {
                      await push.close();
                    }
                  }),
              child: const Text('Telefon bildirimlerini etkinleştir')),
          if (rows.isEmpty) const ListTile(title: Text('Henüz bildirim yok.')),
          for (final row in rows)
            ListTile(
              leading: Badge(
                  isLabelVisible: row['readAt'] == null,
                  child: Icon(row['readAt'] == null
                      ? Icons.mark_email_unread_outlined
                      : Icons.drafts_outlined)),
              title: Text(row['title'] as String,
                  style: TextStyle(
                      fontWeight: row['readAt'] == null
                          ? FontWeight.w800
                          : FontWeight.normal)),
              subtitle: Text(communityDate(context, row['createdAt'])),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, row, refresh),
            ),
        ],
      );
}
