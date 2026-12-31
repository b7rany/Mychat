import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/realtime_service.dart';
import 'conversations.dart';

typedef SessionCallback = void Function(AuthSession session);

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key, required this.onAuthenticated, required this.onSettingsTap});
  final SessionCallback onAuthenticated;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('استراحتي'), actions: [IconButton(onPressed: onSettingsTap, icon: const Icon(Icons.settings_outlined))]),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 440), child: Column(
        children: [
          const SizedBox(height: 30),
          Icon(Icons.forum_rounded, size: 76, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 18),
          Text('استراحتي', style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
          const Text('مساحتك للتواصل والمحادثات الجماعية'),
          const SizedBox(height: 32),
          _MenuButton(icon: Icons.login, title: 'تسجيل الدخول', subtitle: 'ادخل بمعرفك الرقمي أو اسم المدير',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LoginScreen(onAuthenticated: onAuthenticated)))),
          _MenuButton(icon: Icons.person_add_alt_1, title: 'إنشاء حساب جديد', subtitle: 'انضم دون الحاجة إلى رقم هاتف',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen()))),
          _MenuButton(icon: Icons.lock_reset, title: 'نسيت كلمة المرور؟', subtitle: 'استعد حسابك بسؤال الأمان',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecoveryScreen()))),
          const SizedBox(height: 20),
          Text('نسخة التطوير الأولى', style: Theme.of(context).textTheme.labelSmall),
        ],
      )),
    ))),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onAuthenticated});
  final SessionCallback onAuthenticated;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;

  @override
  void dispose() { _username.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      final session = await AuthService().login(_username.text, _password.text);
      if (!mounted) return;
      var authenticatedSession = session;
      if (session.mustChangePassword) {
        final ok = await Navigator.push<bool>(context, MaterialPageRoute(
          builder: (_) => ChangePasswordScreen(session: session, initialPassword: _password.text)));
        if (ok != true || !mounted) return;
        authenticatedSession = AuthSession(token: session.token, userId: session.userId, username: session.username,
          displayName: session.displayName, role: session.role, publicId: session.publicId, mustChangePassword: false);
      }
      if (!mounted) return;
      // LoginScreen was pushed over WelcomeScreen. Remove it before switching
      // the app's root home to the authenticated dashboard.
      Navigator.of(context).popUntil((route) => route.isFirst);
      widget.onAuthenticated(authenticatedSession);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'تسجيل الدخول', child: Form(
    key: _form,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: _username, decoration: const InputDecoration(labelText: 'المعرف الرقمي أو اسم المستخدم', prefixIcon: Icon(Icons.badge_outlined)),
        validator: (v) => v == null || v.trim().isEmpty ? 'أدخل المعرف أو اسم المستخدم' : null),
      const SizedBox(height: 14),
      TextFormField(controller: _password, obscureText: _hide, decoration: InputDecoration(labelText: 'كلمة المرور',
        prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility : Icons.visibility_off))),
        validator: (v) => v == null || v.isEmpty ? 'أدخل كلمة المرور' : null,
        onFieldSubmitted: (_) => _submit()),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 20),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الدخول...' : 'دخول')),
      TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RecoveryScreen())), child: const Text('نسيت كلمة المرور؟')),
    ]),
  ));
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _id = TextEditingController(), _name = TextEditingController(), _password = TextEditingController();
  final _question = TextEditingController(text: 'ما اسم مدرستك الأولى؟'), _answer = TextEditingController();
  bool _busy = false;
  String? _error;
  @override
  void dispose() { _id.dispose(); _name.dispose(); _password.dispose(); _question.dispose(); _answer.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().register(publicId: _id.text.trim(), displayName: _name.text.trim(),
        password: _password.text, securityQuestion: _question.text.trim(), securityAnswer: _answer.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء الحساب. يمكنك تسجيل الدخول الآن.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'إنشاء حساب جديد', child: Form(
    key: _form,
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextFormField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي (3 أرقام)', prefixIcon: Icon(Icons.numbers)),
        validator: (v) => v == null || !RegExp(r'^\d{3}$').hasMatch(v.trim()) ? 'المعرف يجب أن يتكون من ثلاثة أرقام' : null),
      TextFormField(controller: _name, maxLength: 40, decoration: const InputDecoration(labelText: 'اسم العرض', prefixIcon: Icon(Icons.person_outline)),
        validator: (v) => v == null || v.trim().isEmpty ? 'أدخل اسم العرض' : null),
      TextFormField(controller: _password, obscureText: true, keyboardType: TextInputType.number, maxLength: 10,
        decoration: const InputDecoration(labelText: 'كلمة المرور (4 إلى 10 أرقام)', prefixIcon: Icon(Icons.lock_outline)),
        validator: (v) => v == null || !RegExp(r'^\d{4,10}
      TextFormField(controller: _question, decoration: const InputDecoration(labelText: 'سؤال الأمان', prefixIcon: Icon(Icons.help_outline)),
        validator: (v) => v == null || v.trim().length < 5 ? 'أدخل سؤال أمان واضحاً' : null),
      TextFormField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان', prefixIcon: Icon(Icons.key_outlined)),
        validator: (v) => v == null || v.trim().length < 2 ? 'أدخل إجابة سؤال الأمان' : null),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
      const SizedBox(height: 8),
      const Text('احتفظ بإجابة سؤال الأمان؛ ستحتاج إليها عند استعادة حسابك.'),
    ]),
  ));
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _id = TextEditingController(), _answer = TextEditingController(), _password = TextEditingController();
  String? _question, _error;
  bool _busy = false;
  @override
  void dispose() { _id.dispose(); _answer.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    if (_id.text.trim().isEmpty || _id.text.trim().length > 40) {
      setState(() => _error = 'أدخل المعرف الرقمي أو اسم المستخدم.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final q = await AuthService().recoveryQuestion(_id.text.trim());
      if (mounted) setState(() => _question = q);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || !RegExp(r'^\d{4,10}

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 40,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي أو اسم المستخدم', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, keyboardType: TextInputType.number, maxLength: 10,
          decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (4 إلى 10 أرقام)')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (!RegExp(r'^\d{4,10}

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, keyboardType: TextInputType.number, maxLength: 10, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة (4 إلى 10 أرقام)')),
        TextField(controller: _confirm, obscureText: true, keyboardType: TextInputType.number, maxLength: 10, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(v) ? 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام' : null),
      TextFormField(controller: _question, decoration: const InputDecoration(labelText: 'سؤال الأمان', prefixIcon: Icon(Icons.help_outline)),
        validator: (v) => v == null || v.trim().length < 5 ? 'أدخل سؤال أمان واضحاً' : null),
      TextFormField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان', prefixIcon: Icon(Icons.key_outlined)),
        validator: (v) => v == null || v.trim().length < 2 ? 'أدخل إجابة سؤال الأمان' : null),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
      const SizedBox(height: 8),
      const Text('احتفظ بإجابة سؤال الأمان؛ ستحتاج إليها عند استعادة حسابك.'),
    ]),
  ));
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _id = TextEditingController(), _answer = TextEditingController(), _password = TextEditingController();
  String? _question, _error;
  bool _busy = false;
  @override
  void dispose() { _id.dispose(); _answer.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    if (!RegExp(r'^\d{3}$').hasMatch(_id.text.trim())) { setState(() => _error = 'أدخل المعرف المكوّن من ثلاثة أرقام.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final q = await AuthService().recoveryQuestion(_id.text.trim());
      if (mounted) setState(() => _question = q);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(_password.text)) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 4 إلى 10 أرقام.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(identifier: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(v) ? 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام' : null),
      TextFormField(controller: _question, decoration: const InputDecoration(labelText: 'سؤال الأمان', prefixIcon: Icon(Icons.help_outline)),
        validator: (v) => v == null || v.trim().length < 5 ? 'أدخل سؤال أمان واضحاً' : null),
      TextFormField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان', prefixIcon: Icon(Icons.key_outlined)),
        validator: (v) => v == null || v.trim().length < 2 ? 'أدخل إجابة سؤال الأمان' : null),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
      const SizedBox(height: 8),
      const Text('احتفظ بإجابة سؤال الأمان؛ ستحتاج إليها عند استعادة حسابك.'),
    ]),
  ));
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _id = TextEditingController(), _answer = TextEditingController(), _password = TextEditingController();
  String? _question, _error;
  bool _busy = false;
  @override
  void dispose() { _id.dispose(); _answer.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    if (!RegExp(r'^\d{3}$').hasMatch(_id.text.trim())) { setState(() => _error = 'أدخل المعرف المكوّن من ثلاثة أرقام.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final q = await AuthService().recoveryQuestion(_id.text.trim());
      if (mounted) setState(() => _question = q);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(_next.text) || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام وأن تتطابق مع التأكيد.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(v) ? 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام' : null),
      TextFormField(controller: _question, decoration: const InputDecoration(labelText: 'سؤال الأمان', prefixIcon: Icon(Icons.help_outline)),
        validator: (v) => v == null || v.trim().length < 5 ? 'أدخل سؤال أمان واضحاً' : null),
      TextFormField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان', prefixIcon: Icon(Icons.key_outlined)),
        validator: (v) => v == null || v.trim().length < 2 ? 'أدخل إجابة سؤال الأمان' : null),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
      const SizedBox(height: 8),
      const Text('احتفظ بإجابة سؤال الأمان؛ ستحتاج إليها عند استعادة حسابك.'),
    ]),
  ));
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _id = TextEditingController(), _answer = TextEditingController(), _password = TextEditingController();
  String? _question, _error;
  bool _busy = false;
  @override
  void dispose() { _id.dispose(); _answer.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    if (!RegExp(r'^\d{3}$').hasMatch(_id.text.trim())) { setState(() => _error = 'أدخل المعرف المكوّن من ثلاثة أرقام.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final q = await AuthService().recoveryQuestion(_id.text.trim());
      if (mounted) setState(() => _question = q);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(_password.text)) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 4 إلى 10 أرقام.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(identifier: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
).hasMatch(v) ? 'كلمة المرور يجب أن تتكون من 4 إلى 10 أرقام' : null),
      TextFormField(controller: _question, decoration: const InputDecoration(labelText: 'سؤال الأمان', prefixIcon: Icon(Icons.help_outline)),
        validator: (v) => v == null || v.trim().length < 5 ? 'أدخل سؤال أمان واضحاً' : null),
      TextFormField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان', prefixIcon: Icon(Icons.key_outlined)),
        validator: (v) => v == null || v.trim().length < 2 ? 'أدخل إجابة سؤال الأمان' : null),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب')),
      const SizedBox(height: 8),
      const Text('احتفظ بإجابة سؤال الأمان؛ ستحتاج إليها عند استعادة حسابك.'),
    ]),
  ));
}

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key});
  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final _id = TextEditingController(), _answer = TextEditingController(), _password = TextEditingController();
  String? _question, _error;
  bool _busy = false;
  @override
  void dispose() { _id.dispose(); _answer.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _loadQuestion() async {
    if (!RegExp(r'^\d{3}$').hasMatch(_id.text.trim())) { setState(() => _error = 'أدخل المعرف المكوّن من ثلاثة أرقام.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final q = await AuthService().recoveryQuestion(_id.text.trim());
      if (mounted) setState(() => _question = q);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _recover() async {
    if (_answer.text.trim().length < 2 || _password.text.length < 10) {
      setState(() => _error = 'أدخل الإجابة وكلمة مرور جديدة من 10 أحرف على الأقل.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().recover(publicId: _id.text.trim(), securityAnswer: _answer.text.trim(), newPassword: _password.text);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور. يمكنك تسجيل الدخول.')));
      Navigator.pop(context);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => _AuthPage(title: 'استعادة الحساب', child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _id, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي', prefixIcon: Icon(Icons.badge_outlined))),
      if (_question == null)
        FilledButton(onPressed: _busy ? null : _loadQuestion, child: Text(_busy ? 'جارٍ التحقق...' : 'عرض سؤال الأمان'))
      else ...[
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Text(_question!, style: const TextStyle(fontWeight: FontWeight.bold)))),
        TextField(controller: _answer, decoration: const InputDecoration(labelText: 'إجابة سؤال الأمان')),
        TextField(controller: _password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _recover, child: Text(_busy ? 'جارٍ الاستعادة...' : 'تعيين كلمة المرور')),
      ],
      if (_error != null) _ErrorText(_error!),
    ],
  ));
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key, required this.session, required this.initialPassword});
  final AuthSession session;
  final String initialPassword;
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  late final _current = TextEditingController(text: widget.initialPassword);
  final _next = TextEditingController(), _confirm = TextEditingController();
  String? _error;
  bool _busy = false;
  @override
  void dispose() { _current.dispose(); _next.dispose(); _confirm.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_next.text.length < 10 || _next.text != _confirm.text) {
      setState(() => _error = 'كلمة المرور الجديدة يجب أن تكون 10 أحرف على الأقل وأن تتطابق مع التأكيد.'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await AuthService().changePassword(token: widget.session.token, currentPassword: _current.text, newPassword: _next.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) { if (mounted) setState(() => _error = e.message); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !widget.session.mustChangePassword,
    child: _AuthPage(title: 'تغيير كلمة المرور', child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.session.mustChangePassword) const Text('يجب تغيير كلمة المرور المؤقتة قبل استخدام حساب المدير.'),
        TextField(controller: _current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        TextField(controller: _next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
        TextField(controller: _confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        if (_error != null) _ErrorText(_error!),
        const SizedBox(height: 18),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'جارٍ الحفظ...' : 'حفظ كلمة المرور')),
      ],
    )),
  );
}

class MemberHomeScreen extends StatelessWidget {
  const MemberHomeScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) =>
      ConversationsScreen(session: session, onLogout: onLogout, onSettingsTap: onSettingsTap);
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.session, required this.onLogout, required this.onSettingsTap});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final AuthService _api = AuthService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _audioEnabled = true;
  bool _pttEnabled = true;
  bool _voiceCallsEnabled = true;
  bool _videoCallsEnabled = true;
  bool _liveBroadcastEnabled = true;
  bool _screenSharingEnabled = true;
  bool _imagesEnabled = true, _videosEnabled = true, _filesEnabled = true;
  bool _savingMedia = false;
  bool _savingBroadcast = false;
  bool _savingAudio = false;
  bool _savingPtt = false;
  bool _savingCalls = false;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminOverview(widget.session.token),
        _api.adminFeatures(widget.session.token),
        _api.adminHealth(widget.session.token),
      ]);
      if (!mounted) return;
      setState(() {
        _data = results[0];
        _health = results[2];
        _audioEnabled = results[1]['audioMessagesEnabled'] == true;
        _pttEnabled = results[1]['pttEnabled'] != false;
        _voiceCallsEnabled = results[1]['voiceCallsEnabled'] != false;
        _videoCallsEnabled = results[1]['videoCallsEnabled'] != false;
        _liveBroadcastEnabled = results[1]['liveBroadcastEnabled'] != false;
        _screenSharingEnabled = results[1]['screenSharingEnabled'] != false;
        _imagesEnabled = results[1]['imagesEnabled'] != false;
        _videosEnabled = results[1]['videosEnabled'] != false;
        _filesEnabled = results[1]['filesEnabled'] != false;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _refreshHealth() async {
    setState(() => _healthLoading = true);
    try {
      final value = await _api.adminHealth(widget.session.token);
      if (mounted) setState(() => _health = value);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _healthLoading = false); }
  }

  Widget _healthDiagnostics() {
    final alerts = (_health?['alerts'] as List?)?.whereType<String>().toList() ?? const <String>[];
    final errors = (_health?['recentErrors'] as List?) ?? const [];
    return Column(children: [
      if (alerts.isNotEmpty)
        Card(child: Column(children: alerts.map((alert) => ListTile(
          dense: true,
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          title: Text(alert),
        )).toList())),
      if (errors.isNotEmpty)
        Card(child: ExpansionTile(
          leading: const Icon(Icons.bug_report_outlined),
          title: Text('سجل الأعطال (${errors.length})'),
          children: errors.take(10).map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            return ListTile(
              dense: true,
              title: Text('${item['type'] ?? 'ServerError'} • ${item['method'] ?? ''}'),
              subtitle: Text('${item['path'] ?? ''}\n${item['at'] ?? ''}'),
              isThreeLine: true,
            );
          }).toList(),
        )),
    ]);
  }

  Future<void> _setPttEnabled(bool value) async {
    if (_savingPtt) return;
    setState(() => _savingPtt = true);
    try {
      await _api.setAdminPttEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _pttEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل اضغط وتحدث.' : 'تم تعطيل اضغط وتحدث لجميع المجموعات.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingPtt = false);
    }
  }

  Future<void> _setCallFeature({bool? voice, bool? video}) async {
    if (_savingCalls) return;
    setState(() => _savingCalls = true);
    try {
      await _api.setAdminCallFeatures(widget.session.token,
        voiceCallsEnabled: voice, videoCallsEnabled: video);
      if (!mounted) return;
      setState(() {
        if (voice != null) _voiceCallsEnabled = voice;
        if (video != null) _videoCallsEnabled = video;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات المكالمات.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingCalls = false);
    }
  }

  Future<void> _setBroadcastFeature({bool? enabled, bool? screenSharing}) async {
    if (_savingBroadcast) return;
    setState(() => _savingBroadcast = true);
    try {
      await _api.setAdminBroadcastFeatures(widget.session.token,
        liveBroadcastEnabled: enabled, screenSharingEnabled: screenSharing);
      if (!mounted) return;
      setState(() {
        if (enabled != null) _liveBroadcastEnabled = enabled;
        if (screenSharing != null) _screenSharingEnabled = screenSharing;
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث إعدادات البث ومشاركة الشاشة.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingBroadcast = false);
    }
  }

  Future<void> _setAdminMedia({bool? images, bool? videos, bool? files}) async {
    if (_savingMedia) return;
    setState(() => _savingMedia = true);
    try {
      await _api.setAdminMediaFeatures(widget.session.token, imagesEnabled: images, videosEnabled: videos, filesEnabled: files);
      if (!mounted) return;
      setState(() {
        if (images != null) _imagesEnabled = images;
        if (videos != null) _videosEnabled = videos;
        if (files != null) _filesEnabled = files;
      });
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _savingMedia = false); }
  }

  Future<void> _setAudioEnabled(bool value) async {
    if (_savingAudio) return;
    setState(() => _savingAudio = true);
    try {
      await _api.setAdminAudioEnabled(widget.session.token, value);
      if (mounted) {
        setState(() => _audioEnabled = value);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(value ? 'تم تفعيل الرسائل الصوتية في التطبيق.' : 'تم تعطيل الرسائل الصوتية في التطبيق.'),
        ));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _savingAudio = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('لوحة إدارة استراحتي'),
      actions: [
        IconButton(onPressed: widget.onSettingsTap, tooltip: 'المظهر واللغة', icon: const Icon(Icons.palette_outlined)),
        IconButton(onPressed: _load, tooltip: 'تحديث', icon: const Icon(Icons.refresh)),
        IconButton(onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: ListView(padding: const EdgeInsets.all(20), children: [
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.admin_panel_settings)),
        title: const Text('مدير التطبيق'),
        subtitle: Text(widget.session.username),
      )),
      if (_health != null) ...[
        Card(child: ListTile(
          leading: Icon(Icons.monitor_heart_outlined, color: _health!['status'] == 'ok' ? Colors.green : Colors.red),
          title: const Text('حالة الخادم وقاعدة البيانات'),
          subtitle: Text('الخادم: ${_health!['status']} • قاعدة البيانات: ${_health!['database']} • الاستجابة: ${_health!['databaseResponseMs']} ms\nالذاكرة: ${((((_health!['memory'] as Map?)?['rssBytes']) as num? ?? 0) / (1024 * 1024)).toStringAsFixed(1)} MB • مدة التشغيل: ${_health!['uptimeSeconds']} ثانية'),
          trailing: IconButton(onPressed: _healthLoading ? null : _refreshHealth, icon: const Icon(Icons.refresh)),
        )),
        _healthDiagnostics(),
      ],
      if (_data != null) ...[
        _StatCard(label: 'إجمالي الحسابات', value: '${_data!['users'] ?? 0}', icon: Icons.people_outline),
        _StatCard(label: 'الحسابات النشطة', value: '${_data!['activeUsers'] ?? 0}', icon: Icons.verified_user_outlined),
        _StatCard(label: 'المجموعات النشطة', value: '${_data!['groups'] ?? 0}', icon: Icons.groups_outlined),
        _StatCard(label: 'إجمالي الرسائل', value: '${_data!['messages'] ?? 0}', icon: Icons.chat_bubble_outline),
        _StatCard(label: 'البثوث المباشرة النشطة', value: '${_data!['activeBroadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'المتصلون الآن', value: '${_data!['onlineUsers'] ?? 0}', icon: Icons.wifi),
        _StatCard(label: 'غير المتصلين', value: '${_data!['offlineUsers'] ?? 0}', icon: Icons.wifi_off),
        _StatCard(label: 'المكالمات النشطة', value: '${_data!['activeCalls'] ?? 0}', icon: Icons.call),
        _StatCard(label: 'إجمالي البثوث', value: '${_data!['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newGroups'] ?? 0}', icon: Icons.group_add),
        _StatCard(label: 'بثوث اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'حسابات جديدة اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['newUsers'] ?? 0}', icon: Icons.person_add_alt_1),
        _StatCard(label: 'رسائل اليوم', value: '${((_data!['periods'] as Map?)?['today'] as Map?)?['messages'] ?? 0}', icon: Icons.today),
        _StatCard(label: 'حسابات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_view_week),
        _StatCard(label: 'رسائل آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['messages'] ?? 0}', icon: Icons.forum_outlined),
        _StatCard(label: 'حسابات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newUsers'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'رسائل هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['messages'] ?? 0}', icon: Icons.mark_chat_read_outlined),
        _StatCard(label: 'مجموعات جديدة خلال 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['newGroups'] ?? 0}', icon: Icons.groups_2_outlined),
        _StatCard(label: 'بثوث آخر 7 أيام', value: '${((_data!['periods'] as Map?)?['last7Days'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
        _StatCard(label: 'مجموعات جديدة هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['newGroups'] ?? 0}', icon: Icons.calendar_month),
        _StatCard(label: 'بثوث هذا الشهر', value: '${((_data!['periods'] as Map?)?['thisMonth'] as Map?)?['broadcasts'] ?? 0}', icon: Icons.podcasts),
      ] else if (_error != null) Text(_error!) else const Center(child: CircularProgressIndicator()),
      const Padding(
        padding: EdgeInsets.only(top: 20, bottom: 8),
        child: Text('إعدادات ميزات التطبيق', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.mic)),
        title: const Text('الرسائل الصوتية'),
        subtitle: Text(_audioEnabled
          ? 'مفعلة للمحادثات الخاصة والمجموعات التي تسمح بها.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _audioEnabled,
        onChanged: _savingAudio ? null : _setAudioEnabled,
      )),
      const Padding(
        padding: EdgeInsets.only(top: 12),
        child: Text('إيقاف الميزة هنا يمنع جميع الأعضاء والمجموعات من إرسال الرسائل الصوتية، حتى لو كانت مفعلة في إعدادات المجموعة.'),
      ),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.call)),
        title: const Text('المكالمات الصوتية الخاصة'),
        subtitle: Text(_voiceCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _voiceCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(voice: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.videocam)),
        title: const Text('مكالمات الفيديو الخاصة'),
        subtitle: Text(_videoCallsEnabled ? 'متاحة بين الأعضاء.' : 'معطلة على مستوى التطبيق.'),
        value: _videoCallsEnabled,
        onChanged: _savingCalls ? null : (value) => _setCallFeature(video: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.podcasts)),
        title: const Text('البث الصوتي المباشر'),
        subtitle: Text(_liveBroadcastEnabled ? 'متاح للمجموعات وفق إعداداتها.' : 'معطل على مستوى التطبيق.'),
        value: _liveBroadcastEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(enabled: value),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.screen_share)),
        title: const Text('مشاركة الشاشة'),
        subtitle: Text(_screenSharingEnabled ? 'متاحة أثناء البث الصوتي.' : 'معطلة على مستوى التطبيق.'),
        value: _screenSharingEnabled,
        onChanged: _savingBroadcast ? null : (value) => _setBroadcastFeature(screenSharing: value),
      )),
      const Padding(padding: EdgeInsets.only(top: 16, bottom: 8), child: Text('التحكم بالوسائط والملفات', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.image)), title: const Text('إرسال الصور'), value: _imagesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(images: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.video_library)), title: const Text('إرسال الفيديو'), value: _videosEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(videos: v))),
      Card(child: SwitchListTile(secondary: const CircleAvatar(child: Icon(Icons.attach_file)), title: const Text('إرسال الملفات والمستندات'), value: _filesEnabled, onChanged: _savingMedia ? null : (v) => _setAdminMedia(files: v))),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.people_alt_outlined)),
        title: const Text('إدارة المستخدمين'),
        subtitle: const Text('عرض الحسابات والتحذير والتقييد والحظر وإعادة التفعيل.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminUsersScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.groups_outlined)),
        title: const Text('إدارة المجموعات'),
        subtitle: const Text('عرض المجموعات وتعديل بياناتها أو حذفها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminGroupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.system_update_alt)),
        title: const Text('إدارة إصدار التطبيق'),
        subtitle: const Text('تحديد الإصدار ورابط APK وسجل التغييرات والتحديث الإلزامي.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAppVersionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.history_toggle_off)),
        title: const Text('سياسة الاحتفاظ بالرسائل'),
        subtitle: const Text('تحديد مدة الحذف التلقائي واستثناء رسائل مهمة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminRetentionScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.backup_outlined)),
        title: const Text('النسخ الاحتياطي والاستعادة'),
        subtitle: const Text('نسخة يدوية الآن، ومراجعة النسخ اليومية واستعادتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminBackupsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.campaign_outlined)),
        title: const Text('الإعلانات العامة'),
        subtitle: const Text('نشر إعلان داخل التطبيق أو لمجموعة محددة.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminAnnouncementsScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent)),
        title: const Text('طلبات الدعم الفني'),
        subtitle: const Text('متابعة شكاوى واقتراحات الأعضاء والرد عليها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminSupportScreen(session: widget.session))),
      )),
      Card(child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.flag_outlined)),
        title: const Text('مراجعة بلاغات الأعضاء'),
        subtitle: const Text('عرض البلاغات وتحديث حالتها ومتابعتها.'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => Navigator.push(context, MaterialPageRoute(
          builder: (_) => _AdminReportsScreen(session: widget.session))),
      )),
      Card(child: SwitchListTile(
        secondary: const CircleAvatar(child: Icon(Icons.record_voice_over)),
        title: const Text('اضغط وتحدث'),
        subtitle: Text(_pttEnabled
          ? 'متاحة للمجموعات وفق إعدادات كل مجموعة.'
          : 'معطلة على مستوى التطبيق بالكامل.'),
        value: _pttEnabled,
        onChanged: _savingPtt ? null : _setPttEnabled,
      )),
    ]),
  );
}

class _AdminUsersScreen extends StatefulWidget {
  const _AdminUsersScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<_AdminUsersScreen> {
  final _api = AuthService();
  final _query = TextEditingController();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final users = await _api.adminUsers(widget.session.token, query: _query.text.trim());
      if (mounted) setState(() { _users = users; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _history(String id, String name) async {
    try {
      final actions = await _api.adminUserActions(widget.session.token, id);
      if (!mounted) return;
      await showDialog<void>(context: context, builder: (ctx) => AlertDialog(
        title: Text('سجل إجراءات $name'),
        content: SizedBox(width: double.maxFinite, child: actions.isEmpty
          ? const Text('لا توجد إجراءات إدارية مسجلة.')
          : ListView(shrinkWrap: true, children: actions.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final admin = Map<String, dynamic>.from(item['admin'] as Map);
            final action = switch (item['action']) {
              'WARN' => 'تحذير',
              'RESTRICT_WRITING' => 'تقييد الكتابة',
              'RESTORE_WRITING' => 'رفع تقييد الكتابة',
              'BAN' => 'حظر الحساب',
              'UNBAN' => 'إعادة تفعيل الحساب',
              _ => item['action']?.toString() ?? 'إجراء',
            };
            return ListTile(
              dense: true,
              title: Text(action),
              subtitle: Text('بواسطة ${admin['displayName'] ?? 'مدير'} • ${item['createdAt'] ?? ''}${(item['note'] as String? ?? '').isEmpty ? '' : '\n${item['note']}'}'),
            );
          }).toList())),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
      ));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _action(String id, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, id, action);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المستخدمين'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.search)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        controller: _query, decoration: InputDecoration(labelText: 'بحث بالاسم أو المعرف', suffixIcon: IconButton(onPressed: _load, icon: const Icon(Icons.search))),
        onSubmitted: (_) => _load(),
      )),
      Expanded(child: _loading ? const Center(child: CircularProgressIndicator())
        : ListView.builder(itemCount: _users.length, itemBuilder: (context, index) {
          final user = Map<String, dynamic>.from(_users[index] as Map);
          final id = user['id'] as String;
          return Card(child: ListTile(
            onTap: () => _history(id, user['displayName'] as String? ?? 'عضو'),
            title: Text('${user['displayName']} • ${user['publicId'] ?? '—'}'),
            subtitle: Text('${user['isActive'] == true ? 'نشط' : 'محظور'} • ${user['isWriteRestricted'] == true ? 'مقيّد الكتابة' : 'الكتابة متاحة'} • تحذيرات: ${user['warningCount'] ?? 0}\nاضغط لعرض سجل الإجراءات'),
            isThreeLine: true,
            trailing: PopupMenuButton<String>(
              onSelected: (value) => _action(id, value),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'WARN', child: Text('تحذير')),
                PopupMenuItem(value: user['isWriteRestricted'] == true ? 'RESTORE_WRITING' : 'RESTRICT_WRITING', child: Text(user['isWriteRestricted'] == true ? 'رفع تقييد الكتابة' : 'تقييد الكتابة')),
                PopupMenuItem(value: user['isActive'] == true ? 'BAN' : 'UNBAN', child: Text(user['isActive'] == true ? 'حظر الحساب' : 'إعادة التفعيل')),
              ],
            ),
          ));
        })),
    ]),
  );
}

class _AdminGroupMembersScreen extends StatefulWidget {
  const _AdminGroupMembersScreen({required this.session, required this.groupId, required this.groupTitle});
  final AuthSession session;
  final String groupId, groupTitle;
  @override
  State<_AdminGroupMembersScreen> createState() => _AdminGroupMembersScreenState();
}

class _AdminGroupMembersScreenState extends State<_AdminGroupMembersScreen> {
  final _api = AuthService();
  List<dynamic> _members = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminGroupMembers(widget.session.token, widget.groupId);
      if (mounted) setState(() { _members = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _setRole(String userId, String role) async {
    try {
      await _api.adminSetGroupMemberRole(widget.session.token, widget.groupId, userId, role);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _role(String? value) => value == 'OWNER' ? 'مدير المجموعة' : value == 'MODERATOR' ? 'مشرف' : 'عضو';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('أدوار: ${widget.groupTitle}')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _members.length, itemBuilder: (context, index) {
        final member = Map<String, dynamic>.from(_members[index] as Map);
        return Card(child: ListTile(
          title: Text(member['displayName'] as String? ?? 'عضو'),
          subtitle: Text('${_role(member['role'] as String?)} • ${member['publicId'] ?? '—'}'),
          trailing: PopupMenuButton<String>(
            onSelected: (role) => _setRole(member['userId'] as String, role),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'OWNER', child: Text('تعيينه مديراً')),
              PopupMenuItem(value: 'MODERATOR', child: Text('تعيينه مشرفاً')),
              PopupMenuItem(value: 'MEMBER', child: Text('جعله عضواً')),
            ],
          ),
        ));
      }),
  );
}

class _AdminGroupsScreen extends StatefulWidget {
  const _AdminGroupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminGroupsScreen> createState() => _AdminGroupsScreenState();
}

class _AdminGroupsScreenState extends State<_AdminGroupsScreen> {
  final _api = AuthService();
  List<dynamic> _groups = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final groups = await _api.adminGroups(widget.session.token);
      if (mounted) setState(() { _groups = groups; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _edit(Map<String, dynamic> group) async {
    final title = TextEditingController(text: group['title'] as String? ?? '');
    final description = TextEditingController(text: group['description'] as String? ?? '');
    bool isPublic = group['isPublic'] == true;
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('تعديل المجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, decoration: const InputDecoration(labelText: 'الوصف')),
        SwitchListTile(value: isPublic, title: const Text('مجموعة عامة'), onChanged: (v) => refresh(() => isPublic = v)),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
      ],
    )));
    if (result != true) return;
    try {
      await _api.adminUpdateGroup(widget.session.token, group['id'] as String, {
        'title': title.text.trim(), 'description': description.text.trim(), 'isPublic': isPublic,
      });
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _delete(Map<String, dynamic> group) async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف المجموعة'),
      content: const Text('سيؤدي الحذف إلى إزالة المجموعة ورسائلها وأعضائها نهائياً. هل تريد المتابعة؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف')),
      ],
    ));
    if (ok != true) return;
    try { await _api.adminDeleteGroup(widget.session.token, group['id'] as String); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المجموعات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView.builder(itemCount: _groups.length, itemBuilder: (context, index) {
        final group = Map<String, dynamic>.from(_groups[index] as Map);
        final count = (group['_count'] as Map?)?['members'] ?? 0;
        return Card(child: ListTile(
          title: Text(group['title'] as String? ?? 'مجموعة'),
          subtitle: Text('${group['isPublic'] == true ? 'عامة' : 'خاصة'} • $count عضو • ${group['isActive'] == true ? 'نشطة' : 'متوقفة'}'),
          onTap: () => _edit(group),
          trailing: Wrap(children: [
            IconButton(tooltip: 'إدارة الأدوار', onPressed: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => _AdminGroupMembersScreen(session: widget.session, groupId: group['id'] as String, groupTitle: group['title'] as String? ?? 'مجموعة'))),
              icon: const Icon(Icons.manage_accounts_outlined)),
            IconButton(onPressed: () => _delete(group), icon: const Icon(Icons.delete_outline)),
          ]),
        ));
      }),
  );
}

class _AdminAppVersionScreen extends StatefulWidget {
  const _AdminAppVersionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAppVersionScreen> createState() => _AdminAppVersionScreenState();
}

class _AdminAppVersionScreenState extends State<_AdminAppVersionScreen> {
  final _api = AuthService();
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _url = TextEditingController();
  final _changelog = TextEditingController();
  bool _force = false;
  bool _saving = false;

  Future<void> _save() async {
    final code = int.tryParse(_code.text.trim());
    if (_name.text.trim().isEmpty || code == null || code < 1 || !(_url.text.trim().startsWith('https://'))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل رقم إصدار صحيحاً ورابط HTTPS صالحاً.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminAppVersion(widget.session.token,
        versionName: _name.text.trim(), versionCode: code,
        downloadUrl: _url.text.trim(), changelog: _changelog.text.trim(), forceUpdate: _force);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات التحديث.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة إصدار التطبيق')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      TextField(controller: _name, decoration: const InputDecoration(labelText: 'رقم الإصدار الظاهر مثل 1.1.0')),
      TextField(controller: _code, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'رقم البناء (Build number)')),
      TextField(controller: _url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'رابط تنزيل APK بصيغة HTTPS')),
      TextField(controller: _changelog, minLines: 3, maxLines: 7, decoration: const InputDecoration(labelText: 'المزايا والإصلاحات')),
      SwitchListTile(value: _force, onChanged: (v) => setState(() => _force = v), title: const Text('فرض التحديث')),
      FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ الإصدار')),
      const Padding(padding: EdgeInsets.only(top: 12), child: Text('يجب أن يكون رقم البناء أعلى من الإصدار المنشور سابقاً، وأن يكون رابط APK متاحاً للمستخدمين.')),
    ]),
  );
}

class _AdminRetentionScreen extends StatefulWidget {
  const _AdminRetentionScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminRetentionScreen> createState() => _AdminRetentionScreenState();
}

class _AdminRetentionScreenState extends State<_AdminRetentionScreen> {
  final _api = AuthService();
  final _days = TextEditingController();
  List<dynamic> _exempt = [];
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final data = await _api.adminRetention(widget.session.token);
      if (mounted) setState(() {
        _days.text = (data['retentionDays'] ?? 0).toString();
        _exempt = data['exemptMessages'] as List<dynamic>? ?? [];
        _loading = false;
      });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _save() async {
    final days = int.tryParse(_days.text.trim());
    if (days == null || days < 0 || days > 3650) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أدخل عدد أيام من 0 إلى 3650.')));
      return;
    }
    setState(() => _saving = true);
    try {
      await _api.setAdminRetentionDays(widget.session.token, days);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(days == 0 ? 'تم إيقاف الحذف التلقائي.' : 'سيتم حذف الرسائل بعد $days يوم.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _saving = false); }
  }

  Future<void> _removeExemption(String id) async {
    try { await _api.setMessageRetentionExemption(widget.session.token, id, false); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  Future<void> _deleteAll() async {
    final ok = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('حذف الرسائل المستثناة'),
      content: const Text('سيتم حذف جميع الرسائل المستثناة نهائياً. هل أنت متأكد؟'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حذف الكل')),
      ],
    ));
    if (ok != true) return;
    try {
      final count = await _api.deleteAllRetentionExemptMessages(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حذف $count رسالة.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الاحتفاظ بالرسائل')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _days, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'مدة الاحتفاظ بالأيام', helperText: '0 لإيقاف الحذف التلقائي. الرسائل المثبتة والمستثناة لا تُحذف.')),
        const SizedBox(height: 8),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('حفظ السياسة')),
        const SizedBox(height: 20),
        const Text('الرسائل المستثناة من الحذف', style: TextStyle(fontWeight: FontWeight.bold)),
        if (_exempt.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('لا توجد رسائل مستثناة.')),
        ..._exempt.map((raw) {
          final item = Map<String, dynamic>.from(raw as Map);
          final sender = Map<String, dynamic>.from(item['sender'] as Map);
          return Card(child: ListTile(
            title: Text(sender['displayName'] as String? ?? 'عضو'),
            subtitle: Text(item['content'] as String? ?? ''),
            trailing: IconButton(tooltip: 'إعادة الرسالة لسياسة الحذف', onPressed: () => _removeExemption(item['id'] as String), icon: const Icon(Icons.restore)),
          ));
        }),
        if (_exempt.isNotEmpty) OutlinedButton.icon(onPressed: _deleteAll, icon: const Icon(Icons.delete_forever), label: const Text('حذف جميع الرسائل المستثناة')),
      ]),
  );
}

class _AdminBackupsScreen extends StatefulWidget {
  const _AdminBackupsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminBackupsScreen> createState() => _AdminBackupsScreenState();
}

class _AdminBackupsScreenState extends State<_AdminBackupsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  bool _working = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminBackups(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<void> _create() async {
    setState(() => _working = true);
    try {
      final backup = await _api.createAdminBackup(widget.session.token);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء النسخة ${backup['filename']}')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  Future<void> _restore(String filename) async {
    final confirm = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد استعادة النسخة'),
      content: const Text('سيتم استبدال بيانات قاعدة البيانات الحالية بمحتويات النسخة المحددة. لا يمكن التراجع عن ذلك.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('استعادة')),
      ],
    ));
    if (confirm != true) return;
    setState(() => _working = true);
    try {
      await _api.restoreAdminBackup(widget.session.token, filename);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت استعادة النسخة. قد تحتاج إلى تسجيل الدخول مجدداً.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _working = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('النسخ الاحتياطي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: _working ? null : _create,
      icon: const Icon(Icons.backup),
      label: Text(_working ? 'جارٍ التنفيذ...' : 'إنشاء نسخة الآن'),
    ),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد نسخ احتياطية بعد.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final filename = item['filename'] as String;
        final size = ((item['sizeBytes'] as num? ?? 0) / (1024 * 1024)).toStringAsFixed(2);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.archive_outlined)),
          title: Text(filename),
          subtitle: Text('$size MB • ${item['createdAt'] ?? ''}'),
          trailing: IconButton(
            tooltip: 'استعادة النسخة',
            onPressed: _working ? null : () => _restore(filename),
            icon: const Icon(Icons.restore),
          ),
        ));
      }),
  );
}

class _AdminAnnouncementsScreen extends StatefulWidget {
  const _AdminAnnouncementsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<_AdminAnnouncementsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  List<dynamic> _groups = [];
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _api.adminAnnouncements(widget.session.token),
        _api.adminGroups(widget.session.token),
        _api.adminUsers(widget.session.token),
      ]);
      if (mounted) setState(() { _items = results[0]; _groups = results[1]; _users = results[2]; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) { setState(() => _loading = false); ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
    }
  }

  Future<Set<String>?> _pickRecipients({
    required String title,
    required List<dynamic> entries,
    required Set<String> initial,
    required String labelKey,
  }) async {
    final selected = Set<String>.from(initial);
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(builder: (dialogContext, refresh) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          height: MediaQuery.of(dialogContext).size.height * .55,
          child: entries.isEmpty
              ? const Center(child: Text('لا توجد عناصر متاحة.'))
              : ListView.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final item = Map<String, dynamic>.from(entries[index] as Map);
                    final id = item['id'] as String;
                    final name = item[labelKey]?.toString() ?? item['displayName']?.toString() ?? id;
                    final detail = item['publicId']?.toString();
                    return CheckboxListTile(
                      value: selected.contains(id),
                      title: Text(name),
                      subtitle: detail == null ? null : Text('المعرف: $detail'),
                      onChanged: (checked) => refresh(() {
                        if (checked == true) { selected.add(id); } else { selected.remove(id); }
                      }),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('تأكيد الاختيار')),
        ],
      )),
    );
  }

  Future<void> _create() async {
    final title = TextEditingController();
    final body = TextEditingController();
    String audience = 'ALL';
    Set<String> groupIds = {};
    Set<String> userIds = {};
    final result = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
      title: const Text('إعلان جديد'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الإعلان')),
        TextField(controller: body, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'نص الإعلان')),
        DropdownButtonFormField<String>(
          value: audience,
          decoration: const InputDecoration(labelText: 'الجمهور المستهدف'),
          items: const [
            DropdownMenuItem(value: 'ALL', child: Text('الجميع: كل الحسابات النشطة')),
            DropdownMenuItem(value: 'GROUPS', child: Text('المجموعات: أعضاء المجموعات المختارة')),
            DropdownMenuItem(value: 'GROUPS_AND_MEMBERS', child: Text('المجموعات وأعضاء محددون')),
            DropdownMenuItem(value: 'MEMBERS', child: Text('أعضاء محددون فقط')),
          ],
          onChanged: (value) => refresh(() { audience = value ?? 'ALL'; }),
        ),
        if (audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.groups_outlined),
            title: const Text('اختيار المجموعات'),
            subtitle: Text('تم اختيار ${groupIds.length} مجموعة'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'المجموعات المستهدفة', entries: _groups, initial: groupIds, labelKey: 'title');
              if (picked != null) refresh(() => groupIds = picked);
            },
          ),
        if (audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.people_outline),
            title: const Text('اختيار الأعضاء'),
            subtitle: Text('تم اختيار ${userIds.length} عضواً'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final picked = await _pickRecipients(title: 'الأعضاء المستهدفون', entries: _users.where((raw) => raw is Map && raw['isActive'] == true).toList(), initial: userIds, labelKey: 'displayName');
              if (picked != null) refresh(() => userIds = picked);
            },
          ),
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('سيظهر الإعلان للمستلمين داخل التطبيق، ويصلهم تنبيه لحظي عند اتصالهم.'),
        ),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('نشر')),
      ],
    )));
    final needsGroups = audience == 'GROUPS' || audience == 'GROUPS_AND_MEMBERS';
    final needsMembers = audience == 'MEMBERS' || audience == 'GROUPS_AND_MEMBERS';
    if (result != true || title.text.trim().length < 3 || body.text.trim().length < 3 ||
        (needsGroups && groupIds.isEmpty) || (needsMembers && userIds.isEmpty)) {
      title.dispose();
      body.dispose();
      return;
    }
    try {
      await _api.createAdminAnnouncement(
        widget.session.token, title.text.trim(), body.text.trim(),
        audience: audience,
        conversationIds: needsGroups ? groupIds.toList() : const [],
        recipientUserIds: needsMembers ? userIds.toList() : const [],
      );
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      title.dispose();
      body.dispose();
    }
  }

  Future<void> _delete(String id) async {
    try { await _api.deleteAdminAnnouncement(widget.session.token, id); await _load(); }
    on ApiException catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message))); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الإعلانات'), actions: [
      IconButton(onPressed: _create, icon: const Icon(Icons.add)),
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['isActive'] == true ? 'نشط' : 'متوقف'}'),
          isThreeLine: true,
          trailing: IconButton(onPressed: () => _delete(item['id'] as String), icon: const Icon(Icons.delete_outline)),
        ));
      }),
    floatingActionButton: FloatingActionButton.extended(onPressed: _create, icon: const Icon(Icons.add), label: const Text('إعلان جديد')),
  );
}

class _AdminSupportScreen extends StatefulWidget {
  const _AdminSupportScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<_AdminSupportScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _tickets = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onSupportMessage: (event) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل تحديث جديد لأحد طلبات الدعم.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.adminSupportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String); }
    on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .7, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text('${sender['displayName']}: ${item['content']}'))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب رد الإدارة...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.adminReplySupport(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.adminSupportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
          DropdownButton<String>(
            value: (ticket['status'] as String?) ?? 'NEW',
            items: const [
              DropdownMenuItem(value: 'NEW', child: Text('جديد')),
              DropdownMenuItem(value: 'IN_PROGRESS', child: Text('قيد المعالجة')),
              DropdownMenuItem(value: 'REPLIED', child: Text('تم الرد')),
              DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
            ],
            onChanged: (value) async {
              if (value == null) return;
              try {
                await _api.setAdminSupportTicketStatus(widget.session.token, ticket['id'] as String, value);
                await _load();
                if (mounted) Navigator.pop(ctx);
              } on ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            },
          ),
        ])),
      )),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('طلبات الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        final user = Map<String, dynamic>.from(ticket['user'] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${user['displayName'] ?? 'عضو'} • ${ticket['status'] ?? 'NEW'}'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _open(ticket),
        ));
      }),
  );
}

class _AdminReportsScreen extends StatefulWidget {
  const _AdminReportsScreen({required this.session});
  final AuthSession session;
  @override
  State<_AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<_AdminReportsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _reports = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onReport: (_) {
      if (!mounted) return;
      unawaited(_load());
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل بلاغ جديد إلى الإدارة.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final reports = await _api.adminReports(widget.session.token);
      if (mounted) setState(() { _reports = reports; _loading = false; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _error = e.message; _loading = false; });
    }
  }

  Future<void> _moderate(String userId, String action) async {
    try {
      await _api.adminModerateUser(widget.session.token, userId, action);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تنفيذ الإجراء الإداري وتسجيله.')));
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _setStatus(String id, String status) async {
    try {
      await _api.updateAdminReportStatus(widget.session.token, id, status);
      await _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  String _reason(String? reason) => switch (reason) {
    'SPAM' => 'رسائل مزعجة',
    'HARASSMENT' => 'إساءة أو مضايقة',
    'INAPPROPRIATE' => 'محتوى غير لائق',
    'IMPERSONATION' => 'انتحال شخصية',
    _ => 'سبب آخر',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('بلاغات الأعضاء'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh), tooltip: 'تحديث'),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _reports.isEmpty ? const Center(child: Text('لا توجد بلاغات حالياً.'))
      : ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _reports.length,
        itemBuilder: (context, index) {
          final report = Map<String, dynamic>.from(_reports[index] as Map);
          final reporter = Map<String, dynamic>.from(report['reporter'] as Map);
          final target = Map<String, dynamic>.from(report['targetUser'] as Map);
          final status = report['status'] as String? ?? 'NEW';
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ضد: ${target['displayName'] ?? 'عضو'} • المعرف ${target['publicId'] ?? '—'}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('المبلّغ: ${reporter['displayName'] ?? 'عضو'}'),
              Text('السبب: ${_reason(report['reason'] as String?)}'),
              if ((report['details'] as String? ?? '').isNotEmpty) Text('التفاصيل: ${report['details']}'),
              if (report['message'] is Map) Text('الرسالة: ${(report['message'] as Map)['content'] ?? ''}'),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 4, children: [
                ActionChip(label: const Text('تحذير'), onPressed: () => _moderate(target['id'] as String, 'WARN')),
                ActionChip(label: const Text('تقييد الكتابة'), onPressed: () => _moderate(target['id'] as String, 'RESTRICT_WRITING')),
                ActionChip(label: const Text('رفع التقييد'), onPressed: () => _moderate(target['id'] as String, 'RESTORE_WRITING')),
                ActionChip(label: const Text('حظر الحساب'), onPressed: () => _moderate(target['id'] as String, 'BAN')),
                ActionChip(label: const Text('إعادة التفعيل'), onPressed: () => _moderate(target['id'] as String, 'UNBAN')),
              ]),
              Row(children: [
                Expanded(child: Text('الحالة: $status')),
                DropdownButton<String>(
                  value: status,
                  items: const [
                    DropdownMenuItem(value: 'NEW', child: Text('جديد')),
                    DropdownMenuItem(value: 'IN_REVIEW', child: Text('قيد المراجعة')),
                    DropdownMenuItem(value: 'RESOLVED', child: Text('تمت المعالجة')),
                    DropdownMenuItem(value: 'CLOSED', child: Text('مغلق')),
                  ],
                  onChanged: (value) { if (value != null && value != status) _setStatus(report['id'] as String, value); },
                ),
              ]),
            ]),
          ));
        },
      ),
  );
}

class _AuthPage extends StatelessWidget {
  const _AuthPage({required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(child: Center(child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
        child: Card(child: Padding(padding: const EdgeInsets.all(20), child: child))),
    ))),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_left),
    onTap: onTap,
  ));
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.icon});
  final String label, value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(
    leading: CircleAvatar(child: Icon(icon)),
    title: Text(label),
    trailing: Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
  ));
}
