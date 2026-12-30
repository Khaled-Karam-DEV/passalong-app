import 'package:flutter/material.dart';

import 'app.dart';
import 'data/api.dart';
import 'data/choices.dart';
import 'demo/demo.dart';
import 'l10n/made/texts.dart';
import 'parts/look.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Without a server the app is a demo, and it says so on every tab.
  if (configuredServerUrl.isEmpty) {
    final (demo, choices) = await (Demo.open(), Choices.load()).wait;
    runApp(
      App(choices: choices, api: demo.api, tokenStore: demo.tokens, demo: demo),
    );
    return;
  }
  final String serverUrl;
  try {
    serverUrl = resolveServerUrl();
  } on Object catch (error) {
    runApp(ServerConfigErrorApp(message: error.toString()));
    return;
  }
  final choices = await Choices.load();
  final api = Api(baseUrl: serverUrl);
  runApp(App(choices: choices, api: api));
}

class ServerConfigErrorApp extends StatelessWidget {
  const ServerConfigErrorApp({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Passalong',
      debugShowCheckedModeBanner: false,
      localizationsDelegates: Texts.localizationsDelegates,
      supportedLocales: Texts.supportedLocales,
      theme: lightTheme(),
      darkTheme: darkTheme(),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsetsDirectional.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    Texts.of(context).serverMissing,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),
                  // For whoever builds the app, always in English.
                  Text(
                    message,
                    textDirection: TextDirection.ltr,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
