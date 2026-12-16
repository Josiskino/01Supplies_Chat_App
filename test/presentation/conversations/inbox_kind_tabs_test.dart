import 'package:flutter/cupertino.dart' show CupertinoSlidingSegmentedControl;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supplies_chat_app/config/theme/app_colors.dart';
import 'package:supplies_chat_app/core/l10n/generated/app_localizations.dart';
import 'package:supplies_chat_app/data/models/messaging/conversation_model.dart';
import 'package:supplies_chat_app/domain/entity/messaging/conversation_list_entry.dart';
import 'package:supplies_chat_app/presentation/pages/conversations/widgets/inbox_kind_tabs.dart';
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

  for (final dark in [false, true]) {
    testWidgets(
      'the inactive segment stands out against the page (dark: $dark)',
      (tester) async {
        final page = dark
            ? AppColors.backgroundColorDark
            : AppColors.backgroundColorLight;
        final colors = dark
            ? const ColorScheme.dark(
                surface: AppColors.surfaceColorDark,
                onSurface: AppColors.onSurfaceColorDark,
              )
            : const ColorScheme.light(
                surface: AppColors.surfaceColorLight,
                onSurface: AppColors.onSurfaceColorLight,
              );
        for (final selected in [true, false, null]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                scaffoldBackgroundColor: page,
                colorScheme: colors,
              ),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: Scaffold(
                body: InboxKindTabs(
                  supportSelected: selected,
                  supportUnread: false,
                  directUnread: false,
                  onChanged: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final tabs = tester.widget<CupertinoSlidingSegmentedControl<bool>>(
            find.byType(CupertinoSlidingSegmentedControl<bool>),
          );
          final track = Color.alphaBlend(tabs.backgroundColor, page);
          final label = tester.widget<Text>(
            find.text(selected == true ? 'Direct' : 'Support'),
          );
          final background = page.computeLuminance() + 0.05;
          final fill = track.computeLuminance() + 0.05;
          final ink = label.style!.color!.computeLuminance() + 0.05;
          expect(
            dark ? fill / background : background / fill,
            greaterThanOrEqualTo(1.25),
          );
          expect(dark ? ink / fill : fill / ink, greaterThanOrEqualTo(4.5));
          expect(tabs.thumbColor, colors.primary);
        }
      },
    );
  }

  testWidgets('unread dots belong to each tab including hidden tab', (
    tester,
  ) async {
    bool? selected;
    Future<void> pump(bool supportUnread, bool directUnread) =>
        tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: InboxKindTabs(
                supportSelected: true,
                supportUnread: supportUnread,
                directUnread: directUnread,
                onChanged: (value) => selected = value,
              ),
            ),
          ),
        );
    await pump(true, false);
    expect(find.byKey(const ValueKey('support-unread')), findsOneWidget);
    expect(find.byKey(const ValueKey('direct-unread')), findsNothing);
    await tester.tap(find.text('Direct'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(selected, false);
    await pump(false, true);
    expect(find.byKey(const ValueKey('support-unread')), findsNothing);
    expect(find.byKey(const ValueKey('direct-unread')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
