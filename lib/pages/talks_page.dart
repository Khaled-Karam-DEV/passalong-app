import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/deals.dart';
import '../data/models.dart';
import '../l10n/made/texts.dart';
import '../parts/deal_text.dart';
import '../parts/format.dart';
import '../parts/live_list.dart';
import '../parts/look.dart';
import '../parts/small.dart';
import 'sign_in_page.dart';
import 'talk_page.dart';

/// Every talk of the reader, the newest message first.
class TalksPage extends StatelessWidget {
  const TalksPage({super.key, required this.deals});

  final Deals deals;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final session = deals.shop.session;
    final title = Text(
      texts.navTalks,
      style: Theme.of(context).textTheme.headlineMedium,
    );
    return ListenableBuilder(
      listenable: session,
      builder: (BuildContext context, Widget? child) {
        final member = session.member;
        if (member == null) {
          return ListView(
            padding: const EdgeInsetsDirectional.all(16),
            children: <Widget>[
              title,
              const SizedBox(height: 12),
              Sheet(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      texts.talksSignIn,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => unawaited(
                        openPage<bool>(
                          context,
                          SignInPage(session: session, shop: deals.shop),
                        ),
                      ),
                      child: Text(texts.signIn),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return LiveList<Talk>(
          key: ValueKey<String>(member.id),
          deals: deals,
          load: (String? cursor) => deals.talks(cursor: cursor),
          idOf: (Talk talk) => talk.id,
          empty: texts.talkListEmpty,
          header: <Widget>[title, const SizedBox(height: 12)],
          row: (BuildContext context, Talk talk) => _TalkRow(
            talk: talk,
            onTap: () =>
                openPageLater(context, TalkPage(deals: deals, talkId: talk.id)),
          ),
        );
      },
    );
  }
}

class _TalkRow extends StatelessWidget {
  const _TalkRow({required this.talk, required this.onTap});

  final Talk talk;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final theme = Theme.of(context);
    final ink = Look.of(context).ink;
    final isNew = talk.unread > 0;
    return Sheet(
      onTap: onTap,
      padding: const EdgeInsetsDirectional.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  talk.item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
              ),
              if (isNew)
                Semantics(
                  label: texts.talkUnread(talk.unread),
                  excludeSemantics: true,
                  child: CountMark(count: talk.unread),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            lastLine(talk, texts),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isNew ? ink.ink : ink.ink2,
              fontWeight: isNew ? FontWeight.w500 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${texts.talkWith(nameOf(talk.other, texts))} · '
            '${formatMoment(talk.lastAt, Localizations.localeOf(context))}',
            style: theme.textTheme.bodySmall?.copyWith(color: ink.ink2),
          ),
        ],
      ),
    );
  }
}
