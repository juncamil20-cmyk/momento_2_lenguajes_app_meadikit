import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../core/theme/app_theme.dart';
import '../core/widgets/media_widgets.dart';
import '../features/library/screens/library_screen.dart';
import '../features/auth/screens/auth_screen.dart';

class MediaKitApp extends StatelessWidget {
  const MediaKitApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'MediaKit · Biblioteca de recursos creativos',
    debugShowCheckedModeBanner: false,
    locale: const Locale('es', 'ES'),
    supportedLocales: const [Locale('es', 'ES')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    theme: AppTheme.dark,
    home: const _AuthenticationGate(),
  );
}

class _AuthenticationGate extends StatelessWidget {
  const _AuthenticationGate();

  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: FirebaseAuth.instance.authStateChanges(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return snapshot.data == null ? const AuthScreen() : const MediaKitShell();
    },
  );
}

class MediaKitShell extends StatefulWidget {
  const MediaKitShell({super.key});
  @override
  State<MediaKitShell> createState() => _MediaKitShellState();
}

class _MediaKitShellState extends State<MediaKitShell> {
  int _section = 0;

  void _selectSection(int section) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    if (mounted) setState(() => _section = section);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LibraryScreen(
        key: ValueKey(_section),
        section: _section,
        onSectionSelected: _selectSection,
      ),
    ),
    bottomNavigationBar: MediaBottomNavigation(
      currentIndex: _section,
      onTap: _selectSection,
    ),
  );
}
