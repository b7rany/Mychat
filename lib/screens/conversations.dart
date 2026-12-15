import 'dart:async';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.session, required this.onLogout});
  final AuthSession session;
  final VoidCallback onLogout;
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final items = await _api.conversations(widget.session.token);
      if (mounted) setState(() { _items = items; _loading = false; _error = null; });
    } on ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _newPrivate() async {
    final controller = TextEditingController();
    final id = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('محادثة خاصة جديدة'),
      content: TextField(controller: controller, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي للعضو')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('فتح المحادثة')),
      ],
    ));
    controller.dispose();
    if (id == null || !mounted) return;
    try {
      final conversationId = await _api.openPrivateConversation(widget.session.token, id);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(
        session: widget.session, conversationId: conversationId, title: 'محادثة خاصة')));
      _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _newGroup() async {
    final title = TextEditingController();
    final description = TextEditingController();
    final result = await showDialog<List<String>>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إنشاء مجموعة'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: title, maxLength: 80, decoration: const InputDecoration(labelText: 'اسم المجموعة')),
        TextField(controller: description, maxLength: 300, decoration: const InputDecoration(labelText: 'وصف المجموعة')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, [title.text.trim(), description.text.trim()]), child: const Text('إنشاء')),
      ],
    ));
    if (result == null || !mounted) { title.dispose(); description.dispose(); return; }
    try {
      final id = await _api.createGroup(widget.session.token, result[0], result[1]);
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(
        session: widget.session, conversationId: id, title: result[0], isGroup: true)));
      _load();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { title.dispose(); description.dispose(); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('استراحتي'),
      actions: [
        IconButton(tooltip: 'محادثة خاصة', onPressed: _newPrivate, icon: const Icon(Icons.person_add_alt_1)),
        IconButton(tooltip: 'إنشاء مجموعة', onPressed: _newGroup, icon: const Icon(Icons.group_add_outlined)),
        IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh)),
        IconButton(tooltip: 'خروج', onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!), const SizedBox(height: 12), FilledButton(onPressed: _load, child: const Text('إعادة المحاولة'))
          ]))
        : _items.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 14),
              const Text('لا توجد محادثات بعد', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              const Text('ابدأ محادثة خاصة أو أنشئ مجموعة جديدة.'),
              const SizedBox(height: 16),
              FilledButton.icon(onPressed: _newPrivate, icon: const Icon(Icons.chat), label: const Text('محادثة جديدة')),
            ])))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _items.length,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
                itemBuilder: (context, index) {
                  final item = _items[index] as Map<String, dynamic>;
                  final group = item['type'] == 'GROUP';
                  final title = item['title'] as String? ??
                    ((item['members'] as List<dynamic>? ?? []).where((m) => (m as Map)['publicId'] != widget.session.publicId)
                      .map((m) => (m as Map)['displayName']).join(', '));
                  final last = item['lastMessage'] as Map<String, dynamic>?;
                  return ListTile(
                    leading: CircleAvatar(child: Icon(group ? Icons.groups : Icons.person)),
                    title: Text(title.isEmpty ? 'محادثة' : title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(last?['content'] as String? ?? (group ? 'مجموعة جديدة' : 'ابدأ المحادثة'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Text('${item['memberCount'] ?? 2}'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(
                      session: widget.session, conversationId: item['id'] as String, title: title.isEmpty ? 'محادثة' : title, isGroup: group))).then((_) => _load()),
                  );
                },
              ),
            ),
  );
}

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({super.key, required this.session, required this.conversationId, required this.title, this.isGroup = false});
  final AuthSession session;
  final String conversationId;
  final String title;
  final bool isGroup;
  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _api = AuthService();
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<dynamic> _messages = [];
  Timer? _timer;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final items = await _api.messages(widget.session.token, widget.conversationId);
      if (mounted) setState(() { _messages = items; _error = null; });
      unawaited(_api.markMessagesRead(widget.session.token, widget.conversationId,
        items.map((m) => (m as Map<String, dynamic>)['id'] as String).toList()));
      if (mounted && _scroll.hasClients && !silent) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } on ApiException catch (e) {
      if (mounted && !silent) setState(() => _error = e.message);
    }
  }

  Future<void> _addMember() async {
    final controller = TextEditingController();
    final id = await showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إضافة عضو للمجموعة'),
      content: TextField(controller: controller, maxLength: 3, keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'المعرف الرقمي للعضو')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('إضافة')),
      ],
    ));
    controller.dispose();
    if (id == null || !mounted) return;
    try {
      await _api.addGroupMember(widget.session.token, widget.conversationId, id);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت إضافة العضو.')));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    if (value.isEmpty || _sending) return;
    setState(() => _sending = true);
    _text.clear();
    try {
      await _api.sendMessage(widget.session.token, widget.conversationId, value);
      await _load();
    } on ApiException catch (e) {
      if (mounted) {
        _text.text = value;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally { if (mounted) setState(() => _sending = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title), actions: [
      if (widget.isGroup) IconButton(tooltip: 'إضافة عضو', onPressed: _addMember, icon: const Icon(Icons.person_add_alt_1)),
    ]),
    body: Column(children: [
      if (_error != null) MaterialBanner(content: Text(_error!), actions: [
        TextButton(onPressed: _load, child: const Text('إعادة المحاولة'))
      ]),
      Expanded(child: _messages.isEmpty
        ? const Center(child: Text('لا توجد رسائل بعد. ابدأ الحديث!'))
        : ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.all(12),
            itemCount: _messages.length,
            itemBuilder: (context, index) {
              final message = _messages[index] as Map<String, dynamic>;
              final sender = message['sender'] as Map<String, dynamic>? ?? {};
              final mine = sender['id'] == widget.session.userId;
              return Align(
                alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .78),
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: mine ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (!mine) Text(sender['displayName'] as String? ?? 'عضو',
                      style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary)),
                    Text(message['content'] as String? ?? ''),
                    if (mine && (message['reads'] as List<dynamic>? ?? []).isNotEmpty)
                      Text(
                        'قرأها: ${(message['reads'] as List<dynamic>).map((r) => (r as Map<String, dynamic>)['user']['displayName']).join('، ')}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    const SizedBox(height: 3),
                    Text(_time(message['createdAt'] as String?),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  ]),
                ),
              );
            },
          )),
      SafeArea(top: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Row(children: [
          Expanded(child: TextField(controller: _text, minLines: 1, maxLines: 4,
            textInputAction: TextInputAction.send, onSubmitted: (_) => _send(),
            decoration: const InputDecoration(hintText: 'اكتب رسالة...', border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          IconButton.filled(onPressed: _sending ? null : _send,
            icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send)),
        ]),
      )),
    ]),
  );

  String _time(String? raw) {
    if (raw == null) return '';
    final date = DateTime.tryParse(raw)?.toLocal();
    if (date == null) return '';
    return '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}
