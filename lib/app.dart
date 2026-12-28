import 'package:flutter/material.dart';

import 'data/api.dart';
import 'data/choices.dart';
import 'data/deals.dart';
import 'data/local_cache.dart';
import 'data/photo_picker.dart';
import 'data/session.dart';
import 'data/shop.dart';
import 'data/token_store.dart';
import 'demo/demo.dart';
import 'demo/demo_scope.dart';
import 'l10n/made/texts.dart';
import 'pages/start_page.dart';
import 'parts/calm.dart';
import 'parts/deals_scope.dart';
import 'parts/focus_ring.dart';
import 'parts/look.dart';
import 'parts/phone_frame.dart';

class App extends StatefulWidget {
  const App({
    super.key,
    this.choices,
    this.api,
    this.tokenStore,
    this.cache,
    this.session,
    this.shop,
    this.photoPicker,
    this.demo,
  });

  final Choices? choices;
  final Api? api;
  final TokenStore? tokenStore;
  final LocalCache? cache;
  final Session? session;
  final Shop? shop;
  final PhotoPicker? photoPicker;

  /// Set when the shop runs inside the app.
  final Demo? demo;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  late final Choices _choices;
  late final Api _api;
  late final LocalCache _cache;
  late final Session _session;
  late final Shop _shop;
  late final Deals _deals;
  late final PhotoPicker _photoPicker;
  final PageChanges _changes = PageChanges();
  late final bool _ownsChoices;
  late final bool _ownsApi;
  late final bool _ownsSession;
  late final bool _ownsShop;

  @override
  void initState() {
    super.initState();
    _ownsChoices = widget.choices == null;
    _ownsApi = widget.api == null;
    _ownsSession = widget.session == null;
    _ownsShop = widget.shop == null;
    _choices = widget.choices ?? Choices();
    _api = widget.api ?? Api();
    _cache = widget.cache ?? widget.demo?.cache ?? LocalCache();
    _session =
        widget.session ??
        Session(api: _api, tokenStore: widget.tokenStore, cache: _cache);
    _shop = widget.shop ?? Shop(api: _api, session: _session, cache: _cache);
    _deals = Deals(shop: _shop);
    _photoPicker = widget.photoPicker ?? DevicePhotoPicker();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Somebody edits the address in the browser while the app is open. It has
  /// no other addresses, so it stays where it is.
  @override
  Future<bool> didPushRouteInformation(RouteInformation _) async => true;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Inactive is also a dialog of the phone over the app. The line stays then.
    if (state == AppLifecycleState.resumed) {
      _deals.setInFront(true);
    } else if (state == AppLifecycleState.paused) {
      _deals.setInFront(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deals.dispose();
    if (_ownsShop) {
      _shop.dispose();
    }
    if (_ownsSession) {
      _session.dispose();
    }
    if (_ownsChoices) {
      _choices.dispose();
    }
    if (_ownsApi) {
      _api.close();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _choices,
      builder: (BuildContext context, Widget? child) {
        return MaterialApp(
          title: 'Passalong',
          debugShowCheckedModeBanner: false,
          theme: lightTheme(),
          darkTheme: darkTheme(),
          themeMode: _choices.themeMode,
          locale: _choices.locale,
          localizationsDelegates: Texts.localizationsDelegates,
          supportedLocales: Texts.supportedLocales,
          navigatorObservers: <NavigatorObserver>[_changes],
          builder: (BuildContext context, Widget? child) {
            final app = DealsScope(
              deals: _deals,
              child: PhoneFrame(
                child: Calm(
                  changes: _changes,
                  child: FocusRing(child: child!),
                ),
              ),
            );
            final demo = widget.demo;
            return demo == null
                ? app
                : DemoScope(
                    demo: demo,
                    session: _session,
                    shop: _shop,
                    child: app,
                  );
          },
          home: StartPage(
            deals: _deals,
            shop: _shop,
            session: _session,
            choices: _choices,
            photoPicker: _photoPicker,
          ),
        );
      },
    );
  }
}
