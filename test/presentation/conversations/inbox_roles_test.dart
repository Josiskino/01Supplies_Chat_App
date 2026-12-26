import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/data/models/messaging/conversation_model.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/shared/models/conversation_view_data.dart';

void main() {
  test('roles use populated API users, never conversation kind', () {
    for (final (role, label) in [
      ('client', 'Client'),
      ('delivery', 'Livreur'),
      ('vendor', 'Vendeur'),
      ('admin', null),
      ('unknown', null),
      (null, null),
    ]) {
      final entry = ConversationListEntry.fromConversation(
        ConversationModel.fromJson({
          'id': 'direct',
          'updatedAt': '2026-01-01',
          'participants': [
            {
              'user': {'id': 'me', 'name': 'Agent', 'role': 'admin'},
            },
            {
              'user': {'id': 'peer', 'name': 'Peer', 'role': role},
            },
          ],
        }).toEntity(),
        me: 'me',
      );
      expect(entry.peerRoleLabel, label);
      expect(
        ConversationListItemData.fromEntry(
          entry,
          timeLabel: '',
          showPeerRole: true,
        ).kindLabel,
        label,
      );
      expect(
        ConversationListItemData.fromEntry(entry, timeLabel: '').kindLabel,
        label == null ? 'Direct' : 'Direct · $label',
      );
    }
  });
}
