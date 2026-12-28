import 'dart:async';

import 'package:flutter/material.dart' hide Ink;

import '../data/choices.dart';
import '../data/deals.dart';
import '../data/photo_picker.dart';
import '../data/session.dart';
import '../data/shop.dart';
import '../demo/demo_bar.dart';
import '../l10n/made/texts.dart';
import '../parts/look.dart';
import '../parts/top_choices.dart';
import 'look_around_page.dart';
import 'mine_page.dart';
import 'put_up_page.dart';
import 'sign_in_page.dart';
import 'talks_page.dart';

class StartPage extends StatefulWidget {
  const StartPage({
    super.key,
    required this.deals,
    required this.shop,
    required this.session,
    required this.choices,
    required this.photoPicker,
  });

  final Deals deals;
  final Shop shop;
  final Session session;
  final Choices choices;
  final PhotoPicker photoPicker;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final ValueNotifier<List<PickedPhoto>> _recoveredPhotos =
      ValueNotifier<List<PickedPhoto>>(const <PickedPhoto>[]);
  int _tab = 0;
  bool _showingSignIn = false;
  Timer? _again;
  int _tries = 0;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_onSessionChanged);
    unawaited(_boot());
  }

  Future<void> _boot() async {
    unawaited(
      widget.shop.loadRules().catchError((Object _) => widget.shop.rules),
    );
    unawaited(
      widget.shop.loadCategories().catchError(
        (Object _) => widget.shop.categories,
      ),
    );
    await widget.session.restore();
    _restoreLater();
    final lost = await widget.photoPicker.retrieveLostData();
    if (!mounted) {
      return;
    }
    if (lost.isNotEmpty) {
      _recoveredPhotos.value = lost;
      setState(() => _tab = 1);
    }
  }

  /// Opened without a net: ask again after 5, 10, 20 … 60 seconds, so nobody
  /// stays signed out until the next start.
  void _restoreLater() {
    if (!mounted || !widget.session.canRestoreAgain) {
      return;
    }
    final seconds = (5 << _tries).clamp(5, 60);
    _tries = _tries < 4 ? _tries + 1 : _tries;
    _again?.cancel();
    _again = Timer(Duration(seconds: seconds), () async {
      if (widget.session.canRestoreAgain) {
        await widget.session.restore();
        _restoreLater();
      }
    });
  }

  void _onSessionChanged() {
    if (!mounted || _showingSignIn || !widget.session.needsSignIn) {
      return;
    }
    widget.session.consumeSignInPrompt();
    _showingSignIn = true;
    unawaited(
      Navigator.of(context)
          .push<bool>(
            MaterialPageRoute<bool>(
              builder: (BuildContext context) =>
                  SignInPage(session: widget.session, shop: widget.shop),
            ),
          )
          .whenComplete(() {
            _showingSignIn = false;
          }),
    );
  }

  @override
  void dispose() {
    _again?.cancel();
    widget.session.removeListener(_onSessionChanged);
    _recoveredPhotos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = Texts.of(context);
    final ink = Look.of(context).ink;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            const DemoBar(),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: <Widget>[
                  LookAroundPage(
                    shop: widget.shop,
                    photoPicker: widget.photoPicker,
                    top: TopChoices(
                      session: widget.session,
                      choices: widget.choices,
                    ),
                  ),
                  PutUpPage(
                    shop: widget.shop,
                    photoPicker: widget.photoPicker,
                    isTab: true,
                    recoveredPhotos: _recoveredPhotos,
                  ),
                  TalksPage(deals: widget.deals),
                  MinePage(
                    deals: widget.deals,
                    shop: widget.shop,
                    session: widget.session,
                    choices: widget.choices,
                    photoPicker: widget.photoPicker,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: ink.card,
          border: Border(top: BorderSide(color: ink.line)),
        ),
        child: SafeArea(
          top: false,
          child: ListenableBuilder(
            listenable: widget.deals,
            builder: (BuildContext context, Widget? child) => Row(
              children: <Widget>[
                _NavButton(
                  label: texts.navLookAround,
                  icon: _tab == 0
                      ? Icons.storefront
                      : Icons.storefront_outlined,
                  selected: _tab == 0,
                  onTap: () => setState(() => _tab = 0),
                ),
                _NavButton(
                  label: texts.navPutUp,
                  icon: _tab == 1 ? Icons.add_box : Icons.add_box_outlined,
                  selected: _tab == 1,
                  onTap: () => setState(() => _tab = 1),
                ),
                _NavButton(
                  label: texts.navTalks,
                  icon: _tab == 2
                      ? Icons.chat_bubble
                      : Icons.chat_bubble_outline,
                  selected: _tab == 2,
                  count: widget.deals.talksNew,
                  onTap: () => setState(() => _tab = 2),
                ),
                _NavButton(
                  label: texts.navMine,
                  icon: _tab == 3 ? Icons.person : Icons.person_outline,
                  selected: _tab == 3,
                  count: widget.deals.newsNew,
                  onTap: () => setState(() => _tab = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.count = 0,
  });

  final int count;
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = Look.of(context).ink;
    final color = selected ? ink.stamp : ink.ink;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: 4,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: selected ? ink.stamp : ink.card.withAlpha(0),
                  width: 2,
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Badge(
                  isLabelVisible: count > 0,
                  backgroundColor: ink.stamp,
                  textColor: Theme.of(context).colorScheme.onPrimary,
                  label: Semantics(
                    label: Texts.of(context).countNew(count),
                    excludeSemantics: true,
                    child: Text(count > 99 ? '99+' : '$count'),
                  ),
                  child: Icon(icon, color: color, size: 22),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
