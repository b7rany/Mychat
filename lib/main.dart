import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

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

  void _setTheme(ThemeMode mode) => setState(() => _themeMode = mode);
  void _setLocale(Locale locale) => setState(() => _locale = locale);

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
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        appBarTheme: const AppBarTheme(centerTitle: true),
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
      ),
      home: HomeScreen(
        themeMode: _themeMode,
        locale: _locale,
        onThemeChanged: _setTheme,
        onLocaleChanged: _setLocale,
      ),
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.themeMode,
    required this.locale,
    required this.onThemeChanged,
    required this.onLocaleChanged,
  });

  final ThemeMode themeMode;
  final Locale locale;
  final ValueChanged<ThemeMode> onThemeChanged;
  final ValueChanged<Locale> onLocaleChanged;

  bool get isArabic => locale.languageCode == 'ar';

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final title = isArabic ? 'استراحتي' : 'Esterahti';
    final subtitle = isArabic
        ? 'مساحتك للتواصل والمحادثات الجماعية'
        : 'Your space for conversations and communities';

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          actions: [
            IconButton(
              tooltip: isArabic ? 'الإعدادات' : 'Settings',
              onPressed: () => _openSettings(context),
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const SizedBox(height: 28),
              Center(
                child: Container(
                  width: 92,
                  height: 92,
                  decoration: BoxDecoration(
                    color: color.primaryContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(Icons.forum_rounded, size: 48, color: color.primary, semanticLabel: title),
                ),
              ),
              const SizedBox(height: 22),
              Text(title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      )),
              const SizedBox(height: 8),
              Text(subtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: color.onSurfaceVariant,
                      )),
              const SizedBox(height: 36),
              _ActionTile(
                icon: Icons.login_rounded,
                title: isArabic ? 'تسجيل الدخول' : 'Sign in',
                subtitle: isArabic ? 'ادخل باستخدام المعرف الرقمي وكلمة المرور' : 'Use your numeric ID and password',
                onTap: () => _showInfo(context, isArabic
                    ? 'سيتم ربط تسجيل الدخول الآمن بالخادم في المرحلة التالية.'
                    : 'Secure sign-in will be connected to the backend in the next phase.'),
              ),
              const SizedBox(height: 12),
              _ActionTile(
                icon: Icons.person_add_alt_1_rounded,
                title: isArabic ? 'إنشاء حساب' : 'Create account',
                subtitle: isArabic ? 'انضم إلى استراحتي بدون رقم هاتف' : 'Join Esterahti without a phone number',
                onTap: () => _showInfo(context, isArabic
                    ? 'سيتم تجهيز التسجيل والتحقق من المعرف الفريد في المرحلة التالية.'
                    : 'Registration and unique ID validation are planned for the next phase.'),
              ),
              const SizedBox(height: 12),
              _ActionTile(
                icon: Icons.lock_reset_rounded,
                title: isArabic ? 'نسيت كلمة المرور؟' : 'Forgot password?',
                subtitle: isArabic ? 'استعد حسابك باستخدام سؤال الأمان' : 'Recover your account with your security question',
                onTap: () => _showInfo(context, isArabic
                    ? 'استعادة الحساب ستعمل بعد ربط خدمة الحسابات بالخادم.'
                    : 'Account recovery will work after the account service is connected.'),
              ),
              const SizedBox(height: 28),
              Text(
                isArabic ? 'الإصدار التجريبي الأول' : 'First development preview',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color.outline),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openSettings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(isArabic ? 'المظهر واللغة' : 'Appearance & language',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Text(isArabic ? 'المظهر' : 'Theme'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _ChoiceChip(label: isArabic ? 'تلقائي' : 'System', selected: themeMode == ThemeMode.system, onTap: () { onThemeChanged(ThemeMode.system); Navigator.pop(context); }),
                  _ChoiceChip(label: isArabic ? 'نهاري' : 'Light', selected: themeMode == ThemeMode.light, onTap: () { onThemeChanged(ThemeMode.light); Navigator.pop(context); }),
                  _ChoiceChip(label: isArabic ? 'ليلي' : 'Dark', selected: themeMode == ThemeMode.dark, onTap: () { onThemeChanged(ThemeMode.dark); Navigator.pop(context); }),
                ],
              ),
              const SizedBox(height: 18),
              Text(isArabic ? 'اللغة' : 'Language'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  _ChoiceChip(label: 'العربية', selected: isArabic, onTap: () { onLocaleChanged(const Locale('ar')); Navigator.pop(context); }),
                  _ChoiceChip(label: 'English', selected: !isArabic, onTap: () { onLocaleChanged(const Locale('en')); Navigator.pop(context); }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfo(BuildContext context, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(isArabic ? 'حسناً' : 'OK'),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        leading: CircleAvatar(child: Icon(icon)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap());
  }
}
