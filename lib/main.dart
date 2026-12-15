import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/auth_flow.dart';
import 'services/auth_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const EsterahtiApp());
}

class EsterahtiApp extends StatefulWidget {
  const EsterahtiApp({super.key});
  @override
  State<EsterahtiApp> createState() => _EsterahtiAppState();
}

class _EsterahtiAppState extends State<EsterahtiApp> {
  ThemeMode _themeMode = ThemeMode.system;
  Locale _locale = const Locale('ar');
  AuthSession? _session;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      final theme = prefs.getString('app_theme_mode') ?? 'system';
      _themeMode = theme == 'dark' ? ThemeMode.dark : theme == 'light' ? ThemeMode.light : ThemeMode.system;
      _locale = Locale(prefs.getString('app_locale') ?? 'ar');
    });
  }

  Future<void> _setTheme(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_theme_mode', mode == ThemeMode.dark ? 'dark' : mode == ThemeMode.light ? 'light' : 'system');
  }

  Future<void> _setLocale(Locale locale) async {
    setState(() => _locale = locale);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('app_locale', locale.languageCode);
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF087F73);
    return MaterialApp(
      title: 'استراحتي',
      debugShowCheckedModeBanner: false,
      locale: _locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF5F7F6),
        appBarTheme: const AppBarTheme(centerTitle: true),
        cardTheme: CardThemeData(
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        appBarTheme: const AppBarTheme(centerTitle: true),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      home: _session == null
          ? WelcomeScreen(
              onAuthenticated: (session) => setState(() => _session = session),
              onSettingsTap: _showSettings,
            )
          : _session!.isAdmin
              ? AdminDashboard(session: _session!, onLogout: _logout)
              : MemberHomeScreen(session: _session!, onLogout: _logout),
    );
  }

  void _logout() => setState(() => _session = null);

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('المظهر واللغة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            const Text('المظهر'),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('تلقائي'), selected: _themeMode == ThemeMode.system,
                onSelected: (_) { _setTheme(ThemeMode.system); Navigator.pop(sheetContext); }),
              ChoiceChip(label: const Text('نهاري'), selected: _themeMode == ThemeMode.light,
                onSelected: (_) { _setTheme(ThemeMode.light); Navigator.pop(sheetContext); }),
              ChoiceChip(label: const Text('ليلي'), selected: _themeMode == ThemeMode.dark,
                onSelected: (_) { _setTheme(ThemeMode.dark); Navigator.pop(sheetContext); }),
            ]),
            const SizedBox(height: 16),
            const Text('لغة الواجهة'),
            Wrap(spacing: 8, children: [
              ChoiceChip(label: const Text('العربية'), selected: _locale.languageCode == 'ar',
                onSelected: (_) { _setLocale(const Locale('ar')); Navigator.pop(sheetContext); }),
              ChoiceChip(label: const Text('English'), selected: _locale.languageCode == 'en',
                onSelected: (_) { _setLocale(const Locale('en')); Navigator.pop(sheetContext); }),
            ]),
            if (_locale.languageCode == 'en')
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('English translations for the account screens will be completed in a later interface pass.'),
              ),
          ],
        ),
      ),
    );
  }
}
