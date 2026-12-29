import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/connect_screen.dart';
import 'screens/explorer_screen.dart';
import 'state/app_state.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ChangeNotifierProvider(
      create: (_) => AppState()..init(),
      child: const OpenPsgApp(),
    ),
  );
}

class OpenPsgApp extends StatelessWidget {
  const OpenPsgApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pmtOpen',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.light,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
        brightness: Brightness.dark,
      ),
      home: Consumer<AppState>(
        builder: (context, state, _) {
          return state.isConnectedToDb
              ? const ExplorerScreen()
              : const ConnectScreen();
        },
      ),
    );
  }
}
