import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/auth_flow.dart';
import 'ui/polished_page_transitions.dart';
import 'screens/conversations.dart';
import 'services/auth_service.dart';

bool _firebaseReady = false;
final GlobalKey<NavigatorState> _appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Firebase.initializeApp();
    _firebaseReady = true;
  } catch (_) {
    // Firebase is optional until the project-specific Android config is supplied.
  }
  runApp(const EsterahtiApp());
}

class _ReleaseNoteItem extends StatelessWidget {
  const _ReleaseNoteItem({required this.icon, required this.title, required this.description});
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 21, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 10),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(description),
      ])),
    ]),
  );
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
  StreamSubscription<String>? _pushTokenRefresh;
  StreamSubscription<RemoteMessage>? _pushOpenSubscription;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _showWhatsNew(); });
  }

  @override
  void dispose() {
    unawaited(_pushTokenRefresh?.cancel());
    unawaited(_pushOpenSubscription?.cancel());
    super.dispose();
  }

  Future<void> _showWhatsNew({bool force = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final info = await PackageInfo.fromPlatform();
    final buildKey = 'whats_new_seen_build';
    final seenBuild = prefs.getString(buildKey);
    if (!force && seenBuild == info.buildNumber) return;
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.auto_awesome_rounded, size: 34),
        title: const Text('ما الجديد في دردشتى؟'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('الإصدار ${info.version} (${info.buildNumber})',
                style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 14),
              const Text('أهم المزايا والتحديثات',
                style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 10),
              const _ReleaseNoteItem(
                icon: Icons.chat_bubble_outline,
                title: 'تجربة دردشة محسّنة',
                description: 'تحسينات على تجربة المحادثات والتنقل داخل التطبيق.',
              ),
              const _ReleaseNoteItem(
                icon: Icons.wifi_tethering,
                title: 'حالة اتصال الخادم',
                description: 'عرض حالة الاتصال بوضوح مع تحديث تلقائي وإمكانية إعادة الفحص.',
              ),
              const _ReleaseNoteItem(
                icon: Icons.palette_outlined,
                title: 'هوية دردشتى',
                description: 'تحديث اسم التطبيق وأيقونته.',
              ),
              const _ReleaseNoteItem(
                icon: Icons.build_circle_outlined,
                title: 'تحسينات عامة',
                description: 'إصلاحات وتحسينات للاستقرار وسهولة الاستخدام.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await prefs.setString(buildKey, info.buildNumber);
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('حسنًا، فهمت'),
          ),
        ],
      ),
    );
    // A dismissed dialog is considered seen too, so it will not interrupt again.
    await prefs.setString(buildKey, info.buildNumber);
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

  void _toggleTheme() {
    final systemIsDark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    final currentlyDark = _themeMode == ThemeMode.dark || (_themeMode == ThemeMode.system && systemIsDark);
    unawaited(_setTheme(currentlyDark ? ThemeMode.light : ThemeMode.dark));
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
      title: 'دردشتى',
      navigatorKey: _appNavigatorKey,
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
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: PolishedPageTransitionsBuilder(),
            TargetPlatform.iOS: PolishedPageTransitionsBuilder(),
            TargetPlatform.linux: PolishedPageTransitionsBuilder(),
            TargetPlatform.macOS: PolishedPageTransitionsBuilder(),
            TargetPlatform.windows: PolishedPageTransitionsBuilder(),
            TargetPlatform.fuchsia: PolishedPageTransitionsBuilder(),
          },
        ),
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
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: PolishedPageTransitionsBuilder(),
            TargetPlatform.iOS: PolishedPageTransitionsBuilder(),
            TargetPlatform.linux: PolishedPageTransitionsBuilder(),
            TargetPlatform.macOS: PolishedPageTransitionsBuilder(),
            TargetPlatform.windows: PolishedPageTransitionsBuilder(),
            TargetPlatform.fuchsia: PolishedPageTransitionsBuilder(),
          },
        ),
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
              onAuthenticated: _onAuthenticated,
              onSettingsTap: _showSettings,
            )
          : _session!.isAdmin
              ? AdminDashboard(session: _session!, onLogout: _logout, onSettingsTap: _showSettings, onThemeToggle: _toggleTheme)
              : MemberHomeScreen(session: _session!, onLogout: _logout, onSettingsTap: _showSettings, onThemeToggle: _toggleTheme),
    );
  }

  void _onAuthenticated(AuthSession session) {
    setState(() => _session = session);
    unawaited(_configurePush(session));
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkForAppUpdate(session));
  }

  Future<void> _configurePush(AuthSession session) async {
    if (!_firebaseReady) return;
    try {
      await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      final pushToken = await FirebaseMessaging.instance.getToken();
      if (pushToken != null) {
        await AuthService().registerPushToken(session.token, pushToken,
          platform: Platform.isIOS ? 'IOS' : 'ANDROID');
      }
      await _pushTokenRefresh?.cancel();
      _pushTokenRefresh = FirebaseMessaging.instance.onTokenRefresh.listen((value) {
        unawaited(AuthService().registerPushToken(session.token, value,
          platform: Platform.isIOS ? 'IOS' : 'ANDROID'));
      });
      await _pushOpenSubscription?.cancel();
      _pushOpenSubscription = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        unawaited(_openPushTarget(message, session));
      });
      final initial = await FirebaseMessaging.instance.getInitialMessage();
      if (initial != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          unawaited(_openPushTarget(initial, session));
        });
      }
    } catch (_) {
      // Missing Firebase project configuration must not block sign-in.
    }
  }

  Future<void> _openPushTarget(RemoteMessage message, AuthSession session) async {
    final type = message.data['type'];
    if (type == 'ANNOUNCEMENT') {
      _appNavigatorKey.currentState?.push(MaterialPageRoute(
        builder: (_) => AnnouncementsScreen(
          session: session,
          initialAnnouncementId: message.data['announcementId'],
        ),
      ));
      return;
    }
    if (type == 'AUDIO_ANNOUNCEMENT' || type == 'MENTION') {
      final conversationId = message.data['conversationId'];
      if (conversationId == null) return;
      try {
        final conversations = await AuthService().conversations(session.token);
        Map<String, dynamic>? target;
        for (final item in conversations) {
          if (item is Map && item['id'] == conversationId) {
            target = Map<String, dynamic>.from(item);
            break;
          }
        }
        if (target == null || target['type'] != 'GROUP' || !mounted) return;
        _appNavigatorKey.currentState?.push(MaterialPageRoute(
          builder: (_) => ChatRoomScreen(
            session: session,
            conversationId: conversationId,
            title: target?['title']?.toString() ?? 'مجموعة',
            isGroup: true,
            myRole: target?['role']?.toString() ?? 'MEMBER',
            canPin: target?['canPin'] == true,
          ),
        ));
      } catch (_) {
        // A notification for a group the member can no longer access is ignored.
      }
    }
  }

  Future<void> _checkForAppUpdate(AuthSession session) async {
    try {
      final info = await PackageInfo.fromPlatform();
      final currentCode = int.tryParse(info.buildNumber) ?? 0;
      final update = await AuthService().appVersion(session.token, currentCode);
      if (update['updateAvailable'] != true || !mounted) return;
      final forced = update['forceUpdate'] == true;
      final url = update['downloadUrl'] as String? ?? '';
      await showDialog<void>(
        context: context,
        barrierDismissible: !forced,
        builder: (ctx) => PopScope(
          canPop: !forced,
          child: AlertDialog(
            title: Text(forced ? 'تحديث إلزامي' : 'يتوفر تحديث جديد'),
            content: Text('الإصدار ${update['versionName']}\n\n${update['changelog'] ?? ''}'),
            actions: [
              if (!forced) TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('لاحقاً')),
              FilledButton(
                onPressed: url.isEmpty ? null : () async {
                  final uri = Uri.tryParse(url);
                  if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                child: const Text('تحميل التحديث'),
              ),
            ],
          ),
        ),
      );
    } catch (_) {
      // Version checks must never prevent the user from opening the app.
    }
  }

  void _logout() {
    final session = _session;
    if (session != null && _firebaseReady) {
      unawaited(() async {
        try {
          final token = await FirebaseMessaging.instance.getToken();
          if (token != null) await AuthService().removePushToken(session.token, token);
        } catch (_) {}
      }());
    }
    unawaited(_pushTokenRefresh?.cancel());
    unawaited(_pushOpenSubscription?.cancel());
    setState(() => _session = null);
  }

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
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.new_releases_outlined),
              title: const Text('ما الجديد؟'),
              subtitle: const Text('عرض مزايا وتحديثات الإصدار الحالي'),
              onTap: () { Navigator.pop(sheetContext); _showWhatsNew(force: true); },
            ),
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
