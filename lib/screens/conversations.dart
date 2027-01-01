import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../services/auth_service.dart';
import '../services/auth_service.dart' as auth;
import '../services/realtime_service.dart';
import '../services/realtime_media_service.dart';

class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key, required this.session, required this.onLogout, required this.onSettingsTap, required this.onThemeToggle});
  final AuthSession session;
  final VoidCallback onLogout;
  final VoidCallback onSettingsTap;
  final VoidCallback onThemeToggle;
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  final _api = AuthService();
  final _notificationRealtime = AnnouncementRealtimeService();
  int _unreadMentions = 0;
  List<dynamic> _items = [];
  List<dynamic> _publicGroups = [];
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
    _loadConversationPreferences();
    _loadMentionCount();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureGeneralRoom());
    _notificationRealtime.connect(
      token: widget.session.token,
      onMention: (event) {
        final ids = (event['mentionedUserIds'] as List<dynamic>? ?? const []).whereType<String>();
        if (!mounted || !ids.contains(widget.session.userId)) return;
        setState(() => _unreadMentions++);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${event['senderName'] ?? 'عضو'} أشار إليك.'),
          action: SnackBarAction(label: 'عرض', onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => MentionNotificationsScreen(session: widget.session)))),
        ));
      },
      onAnnouncement: (event) {
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('إعلان جديد: ${event['title'] ?? ''}'),
          action: SnackBarAction(label: 'عرض', onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => AnnouncementsScreen(session: widget.session)))),
        ));
      },
      onConversationRefresh: (_) {
        if (mounted) unawaited(_load());
      },
    );
  }

  @override
  void dispose() {
    _notificationRealtime.dispose();
    super.dispose();
  }

  Future<void> _loadMentionCount() async {
    try {
      final notifications = await _api.mentionNotifications(widget.session.token);
      if (mounted) setState(() => _unreadMentions = notifications.where((item) =>
        (item as Map)['readAt'] == null).length);
    } on auth.ApiException { }
  }

  Future<void> _load() async {
    try {
      // Administrators can inspect every active group. Join them before
      // loading the inbox so the normal message and realtime permissions apply.
      if (widget.session.isAdmin) {
        final groups = await _api.adminGroups(widget.session.token);
        for (final raw in groups) {
          final group = raw as Map<String, dynamic>;
          if (group['isActive'] == true && group['id'] is String) {
            await _api.adminEnterRoom(widget.session.token, group['id'] as String);
          }
        }
      }
      final results = await Future.wait<dynamic>([
        _api.conversations(widget.session.token),
        _api.publicGroups(widget.session.token),
      ]);
      final items = results[0];
      final publicGroups = results[1];
      if (mounted) setState(() {
        _items = items;
        _publicGroups = publicGroups;
        _loading = false;
        _error = null;
      });
    } on auth.ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  bool _openingGeneralRoom = false;
  bool _showRooms = true;

  final Set<String> _mutedConversationIds = {};
  final Set<String> _hiddenConversationIds = {};

  String get _conversationPrefsKey => 'conversation_actions_' + widget.session.userId;

  Future<void> _loadConversationPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_conversationPrefsKey) ?? const <String>[];
    if (!mounted) return;
    setState(() {
      _mutedConversationIds..clear()..addAll(raw.where((v) => v.startsWith('muted:')).map((v) => v.substring(6)));
      _hiddenConversationIds..clear()..addAll(raw.where((v) => v.startsWith('hidden:')).map((v) => v.substring(7)));
    });
  }

  Future<void> _saveConversationPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_conversationPrefsKey, [
      ..._mutedConversationIds.map((id) => 'muted:' + id),
      ..._hiddenConversationIds.map((id) => 'hidden:' + id),
    ]);
  }

  Future<void> _showConversationActions(Map<String, dynamic> item) async {
    final id = item['id'] as String;
    final isMuted = _mutedConversationIds.contains(id);
    final members = (item['members'] as List<dynamic>? ?? const []);
    String? otherUserId;
    for (final raw in members) {
      final member = Map<String, dynamic>.from(raw as Map);
      if (member['userId'] != widget.session.userId) { otherUserId = member['userId'] as String?; break; }
    }
    final action = await showModalBottomSheet<String>(context: context, showDragHandle: true,
      builder: (sheet) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.notifications_off_outlined), title: Text(isMuted ? 'إلغاء الكتم على هذا الجهاز' : 'كتم على هذا الجهاز'), onTap: () => Navigator.pop(sheet, 'MUTE')),
        if (item['type'] == 'PRIVATE' && otherUserId != null)
          ListTile(leading: const Icon(Icons.block, color: Colors.red), title: const Text('حظر المستخدم'), onTap: () => Navigator.pop(sheet, 'BLOCK')),
        ListTile(leading: const Icon(Icons.delete_outline, color: Colors.red), title: const Text('حذف من القائمة على هذا الجهاز'), onTap: () => Navigator.pop(sheet, 'DELETE')),
      ])));
    if (action == null || !mounted) return;
    try {
      if (action == 'MUTE') {
        setState(() { if (isMuted) { _mutedConversationIds.remove(id); } else { _mutedConversationIds.add(id); } });
        await _saveConversationPreferences();
      } else if (action == 'BLOCK' && otherUserId != null) {
        await _api.blockUser(widget.session.token, otherUserId);
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حظر المستخدم في المحادثات الخاصة.')));
      } else if (action == 'DELETE') {
        setState(() => _hiddenConversationIds.add(id));
        await _saveConversationPreferences();
      }
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  List<dynamic> get _visibleItems => _items.where((value) {
    final item = value as Map<String, dynamic>;
    return (item['type'] == 'GROUP') == _showRooms && !_hiddenConversationIds.contains(item['id']);
  }).toList();

  Future<void> _ensureGeneralRoom() async {
    if (_openingGeneralRoom || !mounted) return;
    _openingGeneralRoom = true;
    try {
      await _api.enterGeneralRoom(widget.session.token);
      if (mounted) await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تجهيز الغرفة العامة: ${e.message}')));
    } finally { _openingGeneralRoom = false; }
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
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _browsePublicGroups() async {
    try {
      final groups = await _api.publicGroups(widget.session.token);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context, isScrollControlled: true, showDragHandle: true,
        builder: (sheet) => SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: groups.isEmpty
            ? const Center(child: Text('لا توجد مجموعات عامة متاحة حالياً.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('المجموعات العامة', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ...groups.map((raw) {
                    final group = raw as Map<String, dynamic>;
                    return Card(child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.public)),
                      title: Text(group['title'] as String? ?? 'مجموعة'),
                      subtitle: Text('${group['description'] ?? ''}\nالأعضاء: ${group['memberCount'] ?? 0}'),
                      isThreeLine: true,
                      trailing: FilledButton(
                        onPressed: () async {
                          try {
                            await _api.joinPublicGroup(widget.session.token, group['id'] as String);
                            if (sheet.mounted) Navigator.pop(sheet);
                            await _load();
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('انضممت إلى المجموعة بنجاح.')));
                          } on auth.ApiException catch (e) {
                            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                          }
                        },
                        child: const Text('انضمام'),
                      ),
                    ));
                  }),
                ],
              ),
        )),
      );
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Widget _homeSectionButton({required String title, required IconData icon,
    required bool selected, required VoidCallback onTap}) {
    final colors = Theme.of(context).colorScheme;
    return AnimatedContainer(
      duration: MediaQuery.maybeOf(context)?.disableAnimations == true
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: selected ? colors.primary : Theme.of(context).dividerColor,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              AnimatedScale(
                scale: selected ? 1.06 : 1,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: Icon(icon, size: 20,
                  color: selected ? colors.onPrimaryContainer : colors.onSurface),
              ),
              const SizedBox(width: 7),
              Flexible(child: AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: selected ? colors.onPrimaryContainer : colors.onSurface,
                ),
                child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              )),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('استراحتي'),
      actions: [
        IconButton(tooltip: 'الإشعارات والإشارات', onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => MentionNotificationsScreen(session: widget.session)));
          _loadMentionCount();
        }, icon: Badge(
          isLabelVisible: _unreadMentions > 0,
          label: Text(_unreadMentions > 99 ? '99+' : '$_unreadMentions'),
          child: const Icon(Icons.notifications_outlined),
        )),
        IconButton(
          tooltip: Theme.of(context).brightness == Brightness.dark ? 'التبديل إلى الوضع النهاري' : 'التبديل إلى الوضع الليلي',
          onPressed: widget.onThemeToggle,
          icon: Icon(Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
        ),
        IconButton(tooltip: 'إعدادات المظهر واللغة', onPressed: widget.onSettingsTap, icon: const Icon(Icons.palette_outlined)),
        IconButton(tooltip: 'الدعم الفني', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupportCenterScreen(session: widget.session))), icon: const Icon(Icons.support_agent)),
        IconButton(tooltip: 'الإعلانات', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AnnouncementsScreen(session: widget.session))), icon: const Icon(Icons.campaign_outlined)),
        IconButton(tooltip: 'حول التطبيق والخصوصية', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutAppScreen())), icon: const Icon(Icons.info_outline)),
        IconButton(tooltip: 'محادثة خاصة', onPressed: _newPrivate, icon: const Icon(Icons.person_add_alt_1)),
        IconButton(tooltip: 'إعدادات الحساب', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProfileSettingsScreen(session: widget.session, onAccountDeleted: widget.onLogout))), icon: const Icon(Icons.vpn_key_outlined)),
        IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh)),
        IconButton(tooltip: 'خروج', onPressed: widget.onLogout, icon: const Icon(Icons.logout)),
      ],
    ),
    body: Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Row(children: [
          Expanded(child: _homeSectionButton(
            title: 'المحادثات الخاصة', icon: Icons.chat_bubble_outline,
            selected: !_showRooms, onTap: () => setState(() => _showRooms = false))),
          const SizedBox(width: 10),
          Expanded(child: _homeSectionButton(
            title: 'الغرف', icon: Icons.groups_outlined,
            selected: _showRooms, onTap: () => setState(() => _showRooms = true))),
        ]),
      ),
      if (_showRooms) ...[
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 4),
            child: TextButton.icon(
              onPressed: _browsePublicGroups,
              icon: const Icon(Icons.explore_outlined),
              label: const Text('استعراض كل المجموعات'),
            ),
          ),
        ),
        if (_publicGroups.where((raw) => (raw as Map)['isMember'] != true).isNotEmpty)
          SizedBox(
            height: 126,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              children: _publicGroups.where((raw) => (raw as Map)['isMember'] != true).map((raw) {
                final group = raw as Map<String, dynamic>;
                return SizedBox(
                  width: 236,
                  child: Card(
                    margin: const EdgeInsetsDirectional.only(end: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            const Icon(Icons.campaign_outlined, size: 18),
                            const SizedBox(width: 6),
                            Expanded(child: Text(group['title'] as String? ?? 'قناة عامة',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.bold))),
                          ]),
                          const Spacer(),
                          Text(group['description'] as String? ?? 'قناة عامة للأعضاء',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 32,
                            child: FilledButton.tonal(
                              onPressed: () async {
                                try {
                                  await _api.joinPublicGroup(widget.session.token, group['id'] as String);
                                  await _load();
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('تم الانضمام إلى القناة.')));
                                } on auth.ApiException catch (e) {
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.message)));
                                }
                              },
                              child: const Text('دخول القناة'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
      ],
      Expanded(child: AnimatedSwitcher(
        duration: MediaQuery.maybeOf(context)?.disableAnimations == true
            ? Duration.zero
            : const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.012),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(
          key: ValueKey<String>(
            '${_showRooms}_${_loading}_${_error != null}_${_visibleItems.isEmpty}',
          ),
          child: _loading
      ? const Center(child: CircularProgressIndicator())
      : _error != null
        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_error!), const SizedBox(height: 12), FilledButton(onPressed: _load, child: const Text('إعادة المحاولة'))
          ]))
        : _visibleItems.isEmpty
          ? Center(child: Padding(padding: const EdgeInsets.all(28), child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(_showRooms ? Icons.groups_outlined : Icons.forum_outlined, size: 64, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 14),
              Text(_showRooms ? 'لا توجد غرف بعد' : 'لا توجد محادثات خاصة بعد', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(_showRooms ? 'ستظهر الغرفة العامة وأي غرف تنضم إليها هنا.' : 'ابدأ محادثة خاصة مع أحد الأعضاء.'),
              const SizedBox(height: 16),
              if (_showRooms) FilledButton.icon(onPressed: _browsePublicGroups, icon: const Icon(Icons.public), label: const Text('استعراض الغرف العامة'))
              else FilledButton.icon(onPressed: _newPrivate, icon: const Icon(Icons.chat), label: const Text('محادثة جديدة')),
            ])))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: _visibleItems.length,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 76),
                itemBuilder: (context, index) {
                  final item = _visibleItems[index] as Map<String, dynamic>;
                  final group = item['type'] == 'GROUP';
                  final title = item['title'] as String? ??
                    ((item['members'] as List<dynamic>? ?? []).where((m) => (m as Map)['publicId'] != widget.session.publicId)
                      .map((m) => (m as Map)['displayName']).join(', '));
                  final last = item['lastMessage'] as Map<String, dynamic>?;
                  return GestureDetector(
                    onLongPress: () => _showConversationActions(item),
                    child: ListTile(
                    leading: CircleAvatar(child: Icon(group ? Icons.groups : Icons.person)),
                    title: Text(title.isEmpty ? 'محادثة' : title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                      (_mutedConversationIds.contains(item['id']) ? 'مكتومة على هذا الجهاز • ' : '') +
                        (last?['content'] as String? ?? (group ? 'مجموعة جديدة' : 'ابدأ المحادثة')),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween<Offset>(
                            begin: const Offset(0, 0.18),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Text(
                        '${item['memberCount'] ?? 2}',
                        key: ValueKey<String>('${item['memberCount'] ?? 2}'),
                      ),
                    ),
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(
                        session: widget.session,
                        conversationId: item['id'] as String,
                        title: title.isEmpty ? 'محادثة' : title,
                        isGroup: group,
                        myRole: item['role'] as String? ?? 'MEMBER',
                        canPin: item['canPin'] == true || item['role'] == 'OWNER',
                      )));
                      if (mounted) await _load();
                    },
                  ));
                },
              ),
            ),
          ),
        ),
      ),
    ]),
  );
}

class ChatRoomScreen extends StatefulWidget {
  const ChatRoomScreen({super.key, required this.session, required this.conversationId, required this.title, this.isGroup = false, this.myRole = 'MEMBER', this.canPin = false});
  final AuthSession session;
  final String conversationId;
  final String title;
  final bool isGroup;
  final String myRole;
  final bool canPin;
  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _api = AuthService();
  final _realtime = ConversationRealtimeService();
  bool get _canDeleteMessages => widget.session.isAdmin ||
      (widget.isGroup && (widget.myRole == 'OWNER' || widget.myRole == 'MODERATOR'));
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<dynamic> _messages = [];
  List<dynamic> _pins = [];
  List<dynamic> _polls = [];
  Timer? _timer;
  Timer? _typingTimer;
  String? _typingName;
  bool _typingSent = false;
  bool _incomingCallDialogOpen = false;
  bool _sending = false;
  bool _recording = false;
  bool _groupAudioEnabled = true;
  bool _globalAudioEnabled = true;
  String? _recordingPath;
  String? _previewPath;
  String? _playingMessageId;
  final AudioRecorder _recorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();
  String? _error;
  bool _autoDownloadMedia = false;
  String? _mediaCacheDirectory;
  bool _sendAsAnnouncement = false;
  List<dynamic> _mentionMembers = [];
  String? _mentionQuery;

  @override
  void initState() {
    super.initState();
    _loadMediaPreferences();
    _load();
    if (widget.isGroup) _loadMentionMembers();
    _realtime.connect(
      token: widget.session.token,
      conversationId: widget.conversationId,
      onMessage: (message) {
        if (!mounted || message['conversationId'] != widget.conversationId) return;
        final id = message['id'];
        if (_messages.any((item) => (item as Map<String, dynamic>)['id'] == id)) return;
        setState(() => _messages = [..._messages, message]);
        if (_autoDownloadMedia) unawaited(_cacheAttachment(message));
        if (id is String) unawaited(_api.markMessagesRead(widget.session.token, widget.conversationId, [id]));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      },
      onMessageDeleted: (event) {
        if (!mounted || event['conversationId'] != widget.conversationId) return;
        _applyMessageDeletion(event['messageId'] as String?, event['deletedAt']);
      },
      onTyping: (event) {
        if (!mounted || event['userId'] == widget.session.userId) return;
        setState(() => _typingName = event['typing'] == true
          ? (event['displayName'] as String? ?? 'عضو') : null);
      },
      onMention: (event) {
        if (!mounted) return;
        final ids = (event['mentionedUserIds'] as List<dynamic>? ?? const []).whereType<String>();
        if (!ids.contains(widget.session.userId)) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${event['senderName'] ?? 'عضو'} أشار إليك في المجموعة.'),
          action: SnackBarAction(label: 'عرض', onPressed: () {
            final targetId = event['messageId'];
            final index = _messages.indexWhere((raw) => (raw as Map)['id'] == targetId);
            if (index >= 0 && _scroll.hasClients) {
              _scroll.animateTo(index * 90.0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
            }
          }),
        ));
      },
      onRead: (event) {
        if (!mounted || event['userId'] == widget.session.userId) return;
        final readerId = event['userId'] as String?;
        final readerName = event['displayName'] as String? ?? 'عضو';
        final readAt = event['readAt'] as String? ?? DateTime.now().toIso8601String();
        final ids = (event['messageIds'] as List<dynamic>? ?? const []).whereType<String>().toSet();
        if (readerId == null || ids.isEmpty) return;
        setState(() {
          _messages = _messages.map((raw) {
            final message = Map<String, dynamic>.from(raw as Map);
            if (!ids.contains(message['id'])) return message;
            final reads = List<dynamic>.from(message['reads'] as List<dynamic>? ?? const []);
            if (!reads.any((item) => item is Map && item['userId'] == readerId)) {
              reads.add({
                'userId': readerId,
                'readAt': readAt,
                'user': {'displayName': readerName},
              });
            }
            message['reads'] = reads;
            return message;
          }).toList();
        });
      },
      onIncomingCall: _handleIncomingCall,
      onBroadcastStarted: (_) {
        unawaited(SystemSound.play(SystemSoundType.alert));
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('بدأ البث الصوتي في المجموعة.')));
      },
      onBroadcastEnded: (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('انتهى البث الصوتي.')));
      },
    );
    if (widget.isGroup) { _loadPins(); _loadPolls(); _loadAudioSettings(); }
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _typingTimer?.cancel();
    _realtime.dispose();
    _text.dispose();
    _scroll.dispose();
    _recorder.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _handleIncomingCall(Map<String, dynamic> event) async {
    if (!mounted || widget.isGroup || _incomingCallDialogOpen ||
        event['callerId'] == widget.session.userId) return;
    final callMode = event['mode'] as String?;
    if (callMode == null || (callMode != 'CALL_AUDIO' && callMode != 'CALL_VIDEO')) return;
    _incomingCallDialogOpen = true;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text(callMode == 'CALL_VIDEO' ? 'مكالمة فيديو واردة' : 'مكالمة صوتية واردة'),
        content: const Text('يريد أحد الأعضاء بدء مكالمة معك.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رفض')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('قبول')),
        ],
      ),
    );
    _incomingCallDialogOpen = false;
    if (accepted == true && mounted) {
      await _openPrivateCall(callMode);
    }
  }

  Future<void> _openPrivateCall(String mode) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => PrivateCallScreen(
      session: widget.session,
      conversationId: widget.conversationId,
      mode: mode,
    )));
  }

  Future<void> _loadMentionMembers() async {
    try {
      final members = await _api.groupMembers(widget.session.token, widget.conversationId);
      if (mounted) setState(() => _mentionMembers = members);
    } on auth.ApiException catch (_) {}
  }

  void _updateMentionQuery(String value) {
    final at = value.lastIndexOf('@');
    if (at < 0 || (at > 0 && value[at - 1].trim().isNotEmpty && value[at - 1] != ' ')) {
      if (_mentionQuery != null) setState(() => _mentionQuery = null);
      return;
    }
    final query = value.substring(at + 1);
    if (query.contains(RegExp(r'\s'))) {
      if (_mentionQuery != null) setState(() => _mentionQuery = null);
      return;
    }
    setState(() => _mentionQuery = query);
  }

  void _selectMention(String name) {
    final value = _text.text;
    final at = value.lastIndexOf('@');
    if (at < 0) return;
    final token = name == 'all' ? '@all' : '@{$name}';
    final next = '${value.substring(0, at)}$token ';
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    setState(() => _mentionQuery = null);
  }

  List<Map<String, dynamic>> get _mentionSuggestions {
    final query = (_mentionQuery ?? '').toLowerCase();
    final matches = _mentionMembers
      .whereType<Map>()
      .map((raw) => Map<String, dynamic>.from(raw))
      .where((member) => (member['displayName'] as String? ?? '').toLowerCase().contains(query))
      .take(6)
      .toList();
    return matches;
  }

  Future<void> _loadMediaPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final directory = await getApplicationDocumentsDirectory();
    if (!mounted) return;
    setState(() {
      _autoDownloadMedia = prefs.getBool('auto_download_media') ?? false;
      _mediaCacheDirectory = directory.path;
    });
    if (_autoDownloadMedia) {
      await _load(silent: true);
      for (final raw in _messages) {
        unawaited(_cacheAttachment(Map<String, dynamic>.from(raw as Map)));
      }
    }
  }

  Future<void> _toggleAutoDownloadMedia() async {
    final next = !_autoDownloadMedia;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('auto_download_media', next);
    if (!mounted) return;
    setState(() => _autoDownloadMedia = next);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(next
        ? 'تم تفعيل التنزيل التلقائي للوسائط الجديدة.'
        : 'تم إيقاف التنزيل التلقائي؛ يمكنك تنزيل المرفقات يدوياً.')));
    if (next) {
      for (final raw in _messages) {
        unawaited(_cacheAttachment(Map<String, dynamic>.from(raw as Map)));
      }
    }
  }

  String? _cachedMediaPath(Map<String, dynamic> message) {
    final directory = _mediaCacheDirectory;
    final id = message['id'];
    if (directory == null || id == null) return null;
    final name = message['mediaName'] as String? ?? 'media.bin';
    final extension = name.contains('.') ? name.substring(name.lastIndexOf('.')).replaceAll(RegExp(r'[^a-zA-Z0-9.]'), '') : '.bin';
    return '$directory/esterahaati_$id$extension';
  }

  Future<File?> _cacheAttachment(Map<String, dynamic> message) async {
    final filename = message['mediaPath'] as String?;
    if (filename == null || !['IMAGE', 'VIDEO', 'FILE', 'AUDIO'].contains(message['type'])) return null;
    final path = _cachedMediaPath(message);
    if (path == null) return null;
    final file = File(path);
    if (await file.exists()) return file;
    try {
      final bytes = await _api.downloadAttachment(widget.session.token, widget.conversationId, filename);
      await file.writeAsBytes(bytes, flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final items = await _api.messages(widget.session.token, widget.conversationId);
      if (mounted) setState(() { _messages = items; _error = null; });
      if (_autoDownloadMedia) {
        for (final raw in items) {
          unawaited(_cacheAttachment(Map<String, dynamic>.from(raw as Map)));
        }
      }
      unawaited(_api.markMessagesRead(widget.session.token, widget.conversationId,
        items.map((m) => (m as Map<String, dynamic>)['id'] as String).toList()));
      if (mounted && _scroll.hasClients && !silent) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        });
      }
    } on auth.ApiException catch (e) {
      if (mounted && !silent) setState(() => _error = e.message);
    }
  }

  Future<void> _loadAudioSettings() async {
    try {
      final settings = await _api.audioSettings(widget.session.token, widget.conversationId);
      if (mounted) setState(() {
        _groupAudioEnabled = settings['enabled'] == true;
        _globalAudioEnabled = settings['globallyEnabled'] == true;
      });
    } on auth.ApiException catch (_) {}
  }

  Future<void> _toggleGroupAudio() async {
    final enabled = !_groupAudioEnabled;
    try {
      await _api.setGroupAudioEnabled(widget.session.token, widget.conversationId, enabled);
      if (mounted) setState(() => _groupAudioEnabled = enabled);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(enabled ? 'تم تفعيل الرسائل الصوتية.' : 'تم تعطيل الرسائل الصوتية.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      await _loadAudioSettings();
    }
  }

  Future<void> _loadPins() async {
    try {
      final pins = await _api.pinnedMessages(widget.session.token, widget.conversationId);
      if (mounted) setState(() => _pins = pins);
    } on auth.ApiException catch (_) {}
  }

  Future<void> _loadPolls() async {
    try {
      final polls = await _api.polls(widget.session.token, widget.conversationId);
      if (mounted) setState(() => _polls = polls);
    } on auth.ApiException catch (_) {}
  }

  Future<void> _createPoll() async {
    final question = TextEditingController();
    final options = <TextEditingController>[TextEditingController(), TextEditingController()];
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('إنشاء استطلاع'),
        content: SingleChildScrollView(child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: question, maxLength: 240,
              decoration: const InputDecoration(labelText: 'سؤال الاستطلاع')),
            const SizedBox(height: 8),
            ...List.generate(options.length, (index) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                Expanded(child: TextField(controller: options[index], maxLength: 100,
                  decoration: InputDecoration(labelText: 'الخيار ${index + 1}'))),
                if (options.length > 2) IconButton(
                  onPressed: () => refresh(() { options.removeAt(index); }),
                  icon: const Icon(Icons.remove_circle_outline)),
              ]),
            )),
            if (options.length < 8) Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => refresh(() => options.add(TextEditingController())),
                icon: const Icon(Icons.add), label: const Text('إضافة خيار')),
            ),
          ],
        )),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              final values = options.map((e) => e.text.trim()).toList();
              if (question.text.trim().length < 3 || values.any((e) => e.isEmpty) ||
                  values.map((e) => e.toLowerCase()).toSet().length != values.length) return;
              Navigator.pop(ctx, {'question': question.text.trim(), 'options': values});
            },
            child: const Text('نشر الاستطلاع')),
        ],
      )),
    );
    question.dispose();
    for (final option in options) { option.dispose(); }
    if (result == null || !mounted) return;
    try {
      await _api.createPoll(widget.session.token, widget.conversationId,
        result['question'] as String, (result['options'] as List).cast<String>());
      await _loadPolls();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم نشر الاستطلاع.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showPolls() async {
    await _loadPolls();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, refresh) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .72,
          child: _polls.isEmpty
            ? const Center(child: Text('لا توجد استطلاعات في هذه المجموعة.'))
            : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('استطلاعات المجموعة',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                ..._polls.map((raw) {
                  final poll = raw as Map<String, dynamic>;
                  final options = poll['options'] as List<dynamic>;
                  final myVote = poll['myVote'] as String?;
                  final total = poll['totalVotes'] as int? ?? 0;
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(poll['question'] as String? ?? '',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text('بواسطة ${poll['createdBy'] ?? 'مدير المجموعة'} • $total تصويت'),
                        const SizedBox(height: 8),
                        ...options.map((rawOption) {
                          final option = rawOption as Map<String, dynamic>;
                          final count = option['votes'] as int? ?? 0;
                          final selected = myVote == option['id'];
                          final percent = total == 0 ? 0.0 : count / total;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off),
                            title: Text(option['text'] as String? ?? ''),
                            subtitle: myVote == null ? null : LinearProgressIndicator(value: percent),
                            trailing: myVote == null ? null : Text('$count'),
                            onTap: myVote != null ? null : () async {
                              try {
                                await _api.votePoll(widget.session.token, widget.conversationId,
                                  poll['id'] as String, option['id'] as String);
                                await _loadPolls();
                                if (ctx.mounted) refresh(() {});
                              } on auth.ApiException catch (e) {
                                if (ctx.mounted) ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(e.message)));
                              }
                            },
                          );
                        }),
                        if (myVote != null)
                          const Text('تم تسجيل تصويتك ولا يمكن تغييره.'),
                      ]),
                    ),
                  );
                }),
              ],
            ),
        ),
      )),
    );
  }

  Future<void> _showPins() async {
    await _loadPins();
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(ctx).height * .55,
          child: _pins.isEmpty
            ? const Center(child: Text('لا توجد رسائل مثبتة.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('الرسائل المثبتة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ..._pins.map((pin) {
                    final message = pin['message'] as Map<String, dynamic>;
                    final sender = message['sender'] as Map<String, dynamic>;
                    return ListTile(
                      leading: const Icon(Icons.push_pin_outlined),
                      title: Text(message['content'] as String? ?? ''),
                      subtitle: Text('بواسطة ${sender['displayName'] ?? 'عضو'}'),
                      trailing: widget.canPin ? IconButton(
                        icon: const Icon(Icons.push_pin),
                        onPressed: () async {
                          await _api.unpinMessage(widget.session.token, widget.conversationId, message['id'] as String);
                          if (ctx.mounted) Navigator.pop(ctx);
                          await _loadPins();
                        },
                      ) : null,
                    );
                  }),
                ],
              ),
        ),
      ),
    );
  }



  Future<void> _manageInvite() async {
    String? code;
    String? url;
    bool active = false;
    bool loading = false;
    try {
      final status = await _api.groupInvite(widget.session.token, widget.conversationId);
      active = status['active'] == true;
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (sheetContext, refresh) {
        Future<void> generate() async {
          refresh(() => loading = true);
          try {
            final result = await _api.createGroupInvite(widget.session.token, widget.conversationId);
            code = result['code'] as String?;
            url = result['url'] as String?;
            active = true;
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          } finally {
            if (sheetContext.mounted) refresh(() => loading = false);
          }
        }
        Future<void> revoke() async {
          try {
            await _api.revokeGroupInvite(widget.session.token, widget.conversationId);
            code = null; url = null; active = false;
            if (sheetContext.mounted) refresh(() {});
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        final inviteText = code == null ? '' : (url == null ? 'دعوة للانضمام إلى مجموعة ${widget.title}. رمز الدعوة: $code' : 'دعوة للانضمام إلى مجموعة ${widget.title}: $url\\nرمز الدعوة: $code');
        return SafeArea(child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('رابط دعوة المجموعة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(active ? 'الدعوة الحالية غير محدودة الاستخدام. إنشاء دعوة جديدة يلغي الرمز السابق.' : 'لا يوجد رابط دعوة نشط حالياً.'),
            if (code != null) ...[
              const SizedBox(height: 12),
              SelectableText(url ?? code!, textAlign: TextAlign.center),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: inviteText));
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم نسخ الدعوة.')));
                },
                icon: const Icon(Icons.copy), label: const Text('نسخ الدعوة')),
              OutlinedButton.icon(
                onPressed: () => Share.share(inviteText, subject: 'دعوة للانضمام إلى ${widget.title}'),
                icon: const Icon(Icons.share), label: const Text('مشاركة عبر واتساب أو تطبيق آخر')),
            ],
            FilledButton(
              onPressed: loading ? null : generate,
              child: Text(active ? 'تجديد رابط الدعوة' : 'إنشاء رابط دعوة'),
            ),
            if (active) TextButton(
              onPressed: loading ? null : revoke,
              child: const Text('إلغاء الدعوة الحالية'),
            ),
            if (loading) const LinearProgressIndicator(),
          ]),
        ));
      }),
    );
  }



  Future<void> _manageGroupMediaSettings() async {
    try {
      final current = await _api.mediaSettings(widget.session.token, widget.conversationId);
      if (!mounted) return;
      bool images = current['group']?['imagesEnabled'] != false;
      bool videos = current['group']?['videosEnabled'] != false;
      bool files = current['group']?['filesEnabled'] != false;
      final result = await showDialog<List<bool>>(context: context, builder: (ctx) =>
        StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
          title: const Text('إعدادات وسائط المجموعة'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الصور'), value: images, onChanged: (v) => refresh(() => images = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الفيديو'), value: videos, onChanged: (v) => refresh(() => videos = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('الملفات والمستندات'), value: files, onChanged: (v) => refresh(() => files = v)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, [images, videos, files]), child: const Text('حفظ')),
          ],
        )));
      if (result == null) return;
      await _api.updateMediaSettings(widget.session.token, widget.conversationId, imagesEnabled: result[0], videosEnabled: result[1], filesEnabled: result[2]);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ إعدادات الوسائط.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _manageGroupSettings() async {
    try {
      final settings = await _api.groupSettings(widget.session.token, widget.conversationId);
      if (!mounted) return;
      bool events = settings['memberEventsEnabled'] == true;
      bool welcome = settings['welcomeEnabled'] == true;
      final welcomeText = TextEditingController(text: settings['welcomeText'] as String? ?? 'مرحباً {name}، نورت المجموعة!');
      final result = await showDialog<Map<String, dynamic>>(context: context, builder: (ctx) =>
        StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
          title: const Text('إعدادات المجموعة'),
          content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            SwitchListTile(contentPadding: EdgeInsets.zero,
              title: const Text('رسائل الدخول والمغادرة'),
              subtitle: const Text('إظهار رسائل انضمام العضو ومغادرته داخل المجموعة.'),
              value: events, onChanged: (v) => refresh(() => events = v)),
            SwitchListTile(contentPadding: EdgeInsets.zero,
              title: const Text('رسالة ترحيب تلقائية'),
              value: welcome, onChanged: (v) => refresh(() => welcome = v)),
            TextField(controller: welcomeText, maxLength: 500, maxLines: 3,
              decoration: const InputDecoration(labelText: 'نص الترحيب', helperText: 'استخدم {name} لإدراج اسم العضو.')),
          ])),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            FilledButton(onPressed: () => Navigator.pop(ctx, {
              'events': events, 'welcome': welcome, 'text': welcomeText.text.trim()
            }), child: const Text('حفظ')),
          ],
        )));
      welcomeText.dispose();
      if (result == null) return;
      await _api.updateGroupSettings(widget.session.token, widget.conversationId,
        memberEventsEnabled: result['events'] as bool,
        welcomeEnabled: result['welcome'] as bool,
        welcomeText: result['text'] as String);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ إعدادات المجموعة.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _showPttPanel() async {
    Map<String, dynamic>? state;
    bool busy = true;
    bool refreshingState = false;
    Timer? pttRefreshTimer;
    bool mediaInitialized = false;
    bool transmitting = false;
    bool pointerHeld = false;
    final media = RealtimeMediaService();
    Future<void> refreshState(StateSetter refresh) async {
      if (refreshingState) return;
      refreshingState = true;
      try {
        final value = await _api.pttState(widget.session.token, widget.conversationId);
        final previousSpeakers = state?['speakers'] as List<dynamic>? ?? [];
        final previousQueue = state?['queue'] as List<dynamic>? ?? [];
        final nextSpeakers = value['speakers'] as List<dynamic>? ?? [];
        final nextQueue = value['queue'] as List<dynamic>? ?? [];
        final wasSpeaking = previousSpeakers.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        final isSpeaking = nextSpeakers.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        if (transmitting && !isSpeaking) {
          await media.setMicrophoneEnabled(false);
          transmitting = false;
        }
        final wasQueued = previousQueue.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        final isQueued = nextQueue.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        if ((!wasSpeaking && isSpeaking) ||
            (wasSpeaking && !isSpeaking) ||
            (wasQueued && !isQueued && !isSpeaking) ||
            (widget.myRole == 'OWNER' && nextQueue.length > previousQueue.length)) {
          await SystemSound.play(SystemSoundType.alert);
        }
        if (mounted) refresh(() { state = value; busy = false; });
      } on auth.ApiException catch (e) {
        if (mounted) {
          refresh(() => busy = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        }
      } finally {
        refreshingState = false;
      }
    }
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, showDragHandle: true,
      builder: (sheet) => StatefulBuilder(builder: (sheet, refresh) {
        Future<void> load() => refreshState(refresh);
        void handleMediaError(String message) {
          if (message == 'PTT_FORCE_STOP') {
            transmitting = false;
            if (mounted) refresh(() {});
            message = 'سحب مدير المجموعة صلاحية الميكروفون.';
          }
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
        }
        pttRefreshTimer ??= Timer.periodic(const Duration(seconds: 3), (_) => unawaited(load()));
        Future<void> startListening() async {
          if (mediaInitialized || state?['enabled'] != true) return;
          mediaInitialized = true;
          try {
            await media.join(
              token: widget.session.token,
              conversationId: widget.conversationId,
              userId: widget.session.userId,
              mode: 'PTT',
              speaking: false,
              onRemoteStream: (_, __) {},
              onPeerLeft: (_) {},
              onError: handleMediaError,
            );
          } catch (error) {
            mediaInitialized = false;
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الاتصال الصوتي: $error')));
          }
        }
        Future<void> startSpeaking() async {
          if (transmitting || state?['enabled'] != true) return;
          try {
            await media.join(
              token: widget.session.token,
              conversationId: widget.conversationId,
              userId: widget.session.userId,
              mode: 'PTT',
              speaking: true,
              onRemoteStream: (_, __) {},
              onPeerLeft: (_) {},
              onError: handleMediaError,
            );
            if (!pointerHeld) {
              await media.leave();
              mediaInitialized = false;
              await startListening();
              return;
            }
            transmitting = true;
            if (mounted) refresh(() {});
          } catch (error) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تشغيل الميكروفون: $error')));
          }
        }
        Future<void> stopSpeaking() async {
          if (!transmitting) return;
          transmitting = false;
          await media.leave();
          mediaInitialized = false;
          try {
            await media.join(
              token: widget.session.token,
              conversationId: widget.conversationId,
              userId: widget.session.userId,
              mode: 'PTT',
              speaking: false,
              onRemoteStream: (_, __) {},
              onPeerLeft: (_) {},
              onError: handleMediaError,
            );
            mediaInitialized = true;
          } catch (_) {}
          try {
            await _api.cancelPttRequest(widget.session.token, widget.conversationId);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Future<void> requestMic() async {
          try {
            await _api.requestPtt(widget.session.token, widget.conversationId);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Future<void> cancelMic() async {
          try {
            await _api.cancelPttRequest(widget.session.token, widget.conversationId);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Future<void> decide(String requestId, String decision) async {
          try {
            await _api.decidePttRequest(widget.session.token, widget.conversationId, requestId, decision);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Future<void> stop(String userId) async {
          try {
            await _api.stopPttSpeaker(widget.session.token, widget.conversationId, userId);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Future<void> controlMember(String userId, String action) async {
          try {
            if (action == 'MUTE') {
              await _api.setPttMemberControls(widget.session.token, widget.conversationId, userId, muted: true);
            } else if (action == 'UNMUTE') {
              await _api.setPttMemberControls(widget.session.token, widget.conversationId, userId, muted: false);
            } else if (action == 'BLOCK_15') {
              await _api.setPttMemberControls(widget.session.token, widget.conversationId, userId, blockMinutes: 15);
            } else if (action == 'BLOCK_60') {
              await _api.setPttMemberControls(widget.session.token, widget.conversationId, userId, blockMinutes: 60);
            } else if (action == 'UNBLOCK') {
              await _api.setPttMemberControls(widget.session.token, widget.conversationId, userId, unblock: true);
            }
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        Widget memberControlMenu(String userId) => PopupMenuButton<String>(
          tooltip: 'ضوابط الميكروفون',
          onSelected: (action) => controlMember(userId, action),
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'MUTE', child: Text('كتم اضغط وتحدث')),
            PopupMenuItem(value: 'UNMUTE', child: Text('إلغاء كتم اضغط وتحدث')),
            PopupMenuDivider(),
            PopupMenuItem(value: 'BLOCK_15', child: Text('منع طلب الميكروفون 15 دقيقة')),
            PopupMenuItem(value: 'BLOCK_60', child: Text('منع طلب الميكروفون ساعة')),
            PopupMenuItem(value: 'UNBLOCK', child: Text('رفع المنع المؤقت')),
          ],
        );
        Future<void> settings() async {
          if (state == null) return;
          bool enabled = state!['groupEnabled'] == true;
          String mode = state!['mode'] as String? ?? 'SINGLE_SPEAKER';
          int duration = state!['durationSeconds'] as int? ?? 30;
          final result = await showDialog<Map<String, dynamic>>(context: context, builder: (ctx) =>
            StatefulBuilder(builder: (ctx, refreshDialog) => AlertDialog(
              title: const Text('إعدادات اضغط وتحدث'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('تفعيل الميزة'),
                  value: enabled, onChanged: (v) => refreshDialog(() => enabled = v)),
                RadioListTile<String>(contentPadding: EdgeInsets.zero, title: const Text('متحدث واحد فقط'),
                  value: 'SINGLE_SPEAKER', groupValue: mode, onChanged: (v) => refreshDialog(() => mode = v!)),
                RadioListTile<String>(contentPadding: EdgeInsets.zero, title: const Text('التحدث للجميع'),
                  value: 'ALL_AT_ONCE', groupValue: mode, onChanged: (v) => refreshDialog(() => mode = v!)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  value: duration, decoration: const InputDecoration(labelText: 'مدة الميكروفون'),
                  items: const [15, 30, 60, 120].map((v) => DropdownMenuItem(value: v, child: Text('$v ثانية'))).toList(),
                  onChanged: (v) => refreshDialog(() => duration = v ?? 30),
                ),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
                FilledButton(onPressed: () => Navigator.pop(ctx, {'enabled': enabled, 'mode': mode, 'duration': duration}),
                  child: const Text('حفظ')),
              ],
            )));
          if (result == null) return;
          try {
            await _api.updatePttSettings(widget.session.token, widget.conversationId,
              enabled: result['enabled'] as bool, mode: result['mode'] as String,
              durationSeconds: result['duration'] as int);
            await load();
          } on auth.ApiException catch (e) {
            if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
          }
        }
        if (state == null && busy) { unawaited(load()); }
        if (state != null && state!['enabled'] == true && !mediaInitialized && !transmitting) {
          unawaited(startListening());
        }
        final speakers = state?['speakers'] as List<dynamic>? ?? [];
        final queue = state?['queue'] as List<dynamic>? ?? [];
        final enabled = state?['enabled'] == true;
        final ownPending = queue.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        final ownSpeaking = speakers.any((v) => (v as Map<String, dynamic>)['userId'] == widget.session.userId);
        final isOwner = widget.myRole == 'OWNER';
        return SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .72,
          child: busy && state == null ? const Center(child: CircularProgressIndicator()) :
          ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            Row(children: [
              const Expanded(child: Text('اضغط وتحدث', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
              IconButton(onPressed: load, icon: const Icon(Icons.refresh)),
              if (isOwner) IconButton(onPressed: settings, icon: const Icon(Icons.settings_outlined)),
            ]),
            Text(!enabled ? 'الميزة معطلة من مدير التطبيق أو إعداد المجموعة.' :
              'النمط: ${state?['mode'] == 'ALL_AT_ONCE' ? 'التحدث للجميع' : 'متحدث واحد'} • المدة: ${state?['durationSeconds'] ?? 30} ثانية'),
            const SizedBox(height: 12),
            if (ownSpeaking)
              Listener(
                onPointerDown: enabled ? (_) { pointerHeld = true; unawaited(startSpeaking()); } : null,
                onPointerUp: (_) { pointerHeld = false; unawaited(stopSpeaking()); },
                onPointerCancel: (_) { pointerHeld = false; unawaited(stopSpeaking()); },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: transmitting ? Theme.of(context).colorScheme.errorContainer : Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(children: [
                    Icon(transmitting ? Icons.mic : Icons.mic_none, size: 30),
                    const SizedBox(height: 4),
                    Text(transmitting ? 'تتحدث الآن — ارفع إصبعك للإيقاف' : 'اضغط باستمرار للتحدث',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  ]),
                ),
              )
            else
              FilledButton.icon(
                onPressed: !enabled ? null : (ownPending ? cancelMic : requestMic),
                icon: Icon(ownPending ? Icons.hourglass_top : Icons.front_hand),
                label: Text(ownPending ? 'إلغاء طلب التحدث' : 'طلب الميكروفون'),
              ),
            const SizedBox(height: 16),
            Text('المتحدثون الآن (${speakers.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (speakers.isEmpty) const ListTile(title: Text('لا يوجد متحدثون حالياً.')),
            ...speakers.map((raw) {
              final speaker = raw as Map<String, dynamic>;
              final user = speaker['user'] as Map<String, dynamic>? ?? {};
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.mic)),
                title: Text(user['displayName'] as String? ?? 'عضو'),
                subtitle: Text('ينتهي: ${speaker['expiresAt'] ?? ''}'),
                trailing: isOwner ? Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'سحب الميكروفون',
                    onPressed: () => stop(speaker['userId'] as String), icon: const Icon(Icons.mic_off)),
                  memberControlMenu(speaker['userId'] as String),
                ]) : null,
              );
            }),
            const Divider(),
            Text('قائمة الانتظار (${queue.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
            if (queue.isEmpty) const ListTile(title: Text('لا توجد طلبات انتظار.')),
            ...queue.map((raw) {
              final item = raw as Map<String, dynamic>;
              final user = item['user'] as Map<String, dynamic>? ?? {};
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.front_hand_outlined)),
                title: Text(user['displayName'] as String? ?? 'عضو'),
                subtitle: Text('المعرف: ${user['publicId'] ?? '---'}'),
                trailing: isOwner ? Wrap(spacing: 0, children: [
                  IconButton(tooltip: 'منح الميكروفون', onPressed: () => decide(item['id'] as String, 'GRANT'),
                    icon: const Icon(Icons.check_circle_outline)),
                  IconButton(tooltip: 'رفض الطلب', onPressed: () => decide(item['id'] as String, 'REJECT'),
                    icon: const Icon(Icons.cancel_outlined)),
                  memberControlMenu(item['userId'] as String),
                ]) : null,
              );
            }),
            const SizedBox(height: 8),
            OutlinedButton.icon(onPressed: load, icon: const Icon(Icons.sync), label: const Text('تحديث الحالة')),
          ]),
        ));
      }),
    );
    pttRefreshTimer?.cancel();
    await media.dispose();
  }

  Future<void> _showJoinRequests() async {
    try {
      final requests = await _api.groupJoinRequests(widget.session.token, widget.conversationId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context, isScrollControlled: true, showDragHandle: true,
        builder: (sheet) => SafeArea(child: SizedBox(
          height: MediaQuery.sizeOf(sheet).height * .65,
          child: requests.isEmpty
            ? const Center(child: Text('لا توجد طلبات انضمام معلقة.'))
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('طلبات الانضمام', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  ...requests.map((raw) {
                    final request = raw as Map<String, dynamic>;
                    return Card(child: ListTile(
                      leading: const CircleAvatar(child: Icon(Icons.person_add_alt_1)),
                      title: Text(request['displayName'] as String? ?? 'عضو'),
                      subtitle: Text('المعرف: ${request['publicId'] ?? '---'}'),
                      trailing: Wrap(spacing: 4, children: [
                        IconButton(tooltip: 'قبول', icon: const Icon(Icons.check_circle_outline),
                          onPressed: () async {
                            try {
                              await _api.decideGroupJoinRequest(widget.session.token, widget.conversationId, request['id'] as String, true);
                              if (sheet.mounted) Navigator.pop(sheet);
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم قبول طلب الانضمام.')));
                            } on auth.ApiException catch (e) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                            }
                          }),
                        IconButton(tooltip: 'رفض', icon: const Icon(Icons.cancel_outlined),
                          onPressed: () async {
                            try {
                              await _api.decideGroupJoinRequest(widget.session.token, widget.conversationId, request['id'] as String, false);
                              if (sheet.mounted) Navigator.pop(sheet);
                            } on auth.ApiException catch (e) {
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                            }
                          }),
                      ]),
                    ));
                  }),
                ],
              ),
        )),
      );
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _manageMembers() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupMembersScreen(
      session: widget.session, conversationId: widget.conversationId, myRole: widget.myRole)));
  }

  void _applyMessageDeletion(String? messageId, dynamic deletedAt) {
    if (messageId == null) return;
    setState(() {
      _messages = _messages.map((raw) {
        final item = Map<String, dynamic>.from(raw as Map);
        if (item['id'] == messageId) {
          item['deletedAt'] = deletedAt ?? DateTime.now().toIso8601String();
          item['content'] = '';
          item['mediaPath'] = null;
          item['mediaName'] = null;
          item['mediaMimeType'] = null;
          item['mediaSize'] = null;
          item['isAnnouncement'] = false;
        }
        return item;
      }).toList();
      _pins.removeWhere((raw) => (raw as Map)['messageId'] == messageId);
    });
  }

  Future<void> _showMessageActions(Map<String, dynamic> message) async {
    final pinned = _pins.any((raw) => (raw as Map<String, dynamic>)['messageId'] == message['id']);
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (widget.canPin)
          ListTile(
            leading: Icon(pinned ? Icons.push_pin_outlined : Icons.push_pin),
            title: Text(pinned ? 'إلغاء تثبيت الرسالة' : 'تثبيت الرسالة'),
            onTap: () { Navigator.pop(sheetContext); unawaited(_togglePin(message)); },
          ),
        if (_canDeleteMessages)
          ListTile(
            leading: const Icon(Icons.delete_outline, color: Colors.red),
            title: const Text('حذف الرسالة', style: TextStyle(color: Colors.red)),
            onTap: () { Navigator.pop(sheetContext); unawaited(_deleteModeratedMessage(message)); },
          ),
      ])),
    );
  }

  Future<void> _deleteModeratedMessage(Map<String, dynamic> message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الرسالة'),
        content: const Text('سيتم حذف محتوى الرسالة ومرفقها من المحادثة لدى جميع الأعضاء.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await _api.deleteModeratedMessage(widget.session.token, widget.conversationId, message['id'] as String);
      if (!mounted) return;
      _applyMessageDeletion(message['id'] as String, result['deletedAt']);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حذف الرسالة لدى جميع الأعضاء.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _togglePin(Map<String, dynamic> message) async {
    if (!widget.canPin || message['deletedAt'] != null) return;
    final id = message['id'] as String;
    final alreadyPinned = _pins.any((pin) => (pin as Map<String, dynamic>)['messageId'] == id);
    try {
      if (alreadyPinned) {
        await _api.unpinMessage(widget.session.token, widget.conversationId, id);
      } else {
        await _api.pinMessage(widget.session.token, widget.conversationId, id);
      }
      await _loadPins();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(alreadyPinned ? 'تم إلغاء تثبيت الرسالة.' : 'تم تثبيت الرسالة.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _leaveGroup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مغادرة المجموعة'),
        content: const Text('هل تريد مغادرة هذه المجموعة؟ لن تتمكن من قراءة الرسائل أثناء غيابك.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مغادرة')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _api.leaveConversation(widget.session.token, widget.conversationId);
      if (mounted) Navigator.pop(context);
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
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
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }


  Future<void> _startVoiceRecording() async {
    if (_sending || _recording) return;
    try {
      if (!await _recorder.hasPermission()) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('يرجى السماح للتطبيق باستخدام الميكروفون.')));
        return;
      }
      final directory = await getTemporaryDirectory();
      final path = directory.path + '/voice_' + DateTime.now().millisecondsSinceEpoch.toString() + '.m4a';
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: path);
      if (mounted) setState(() { _recording = true; _recordingPath = path; _previewPath = null; });
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر بدء التسجيل الصوتي.')));
    }
  }

  Future<void> _stopVoiceRecording() async {
    try {
      final path = await _recorder.stop();
      if (mounted) setState(() { _recording = false; _previewPath = path ?? _recordingPath; });
    } catch (_) { if (mounted) setState(() => _recording = false); }
  }

  Future<void> _discardVoiceRecording() async {
    final path = _previewPath ?? _recordingPath;
    if (_recording) await _recorder.stop();
    if (path != null) { try { await File(path).delete(); } catch (_) {} }
    if (mounted) setState(() { _recording = false; _recordingPath = null; _previewPath = null; });
  }

  Future<void> _previewVoiceRecording() async {
    if (_previewPath == null) return;
    try { await _audioPlayer.play(DeviceFileSource(_previewPath!)); }
    catch (_) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تشغيل التسجيل التجريبي.'))); }
  }

  Future<void> _sendVoiceRecording() async {
    final path = _previewPath;
    if (path == null || _sending || (widget.isGroup && (!_groupAudioEnabled || !_globalAudioEnabled))) {
      if (mounted && widget.isGroup) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرسائل الصوتية معطلة في هذه المجموعة أو من مدير التطبيق.')));
      return;
    }
    setState(() => _sending = true);
    try {
      await _api.uploadAudio(widget.session.token, widget.conversationId, path, announcement: _sendAsAnnouncement);
      await _load();
      try { await File(path).delete(); } catch (_) {}
      if (mounted) setState(() { _previewPath = null; _recordingPath = null; _sendAsAnnouncement = false; });
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _sending = false); }
  }

  Future<void> _playVoiceMessage(Map<String, dynamic> message) async {
    final filename = message['mediaPath'] as String?;
    if (filename == null) return;
    try {
      if (_playingMessageId == message['id']) {
        await _audioPlayer.stop();
        if (mounted) setState(() => _playingMessageId = null);
        return;
      }
      final cached = await _cacheAttachment(message);
      final directory = await getTemporaryDirectory();
      final file = cached ?? File(directory.path + '/' + message['id'].toString() + '.m4a');
      if (cached == null) {
        final bytes = await _api.downloadAttachment(widget.session.token, widget.conversationId, filename);
        await file.writeAsBytes(bytes, flush: true);
      }
      await _audioPlayer.play(DeviceFileSource(file.path));
      if (mounted) setState(() => _playingMessageId = message['id'] as String);
      _audioPlayer.onPlayerComplete.first.then((_) { if (mounted) setState(() => _playingMessageId = null); });
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تشغيل الرسالة الصوتية.')));
    }
  }

  Future<void> _attach() async {
    try {
      final picked = await FilePicker.platform.pickFiles(type: FileType.any, allowMultiple: false);
      if (picked == null || picked.files.isEmpty || !mounted) return;
      setState(() => _sending = true);
      await _api.uploadAttachment(widget.session.token, widget.conversationId, picked.files.single);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال المرفق.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally { if (mounted) setState(() => _sending = false); }
  }

  Future<void> _openAttachment(Map<String, dynamic> message) async {
    final filename = message['mediaPath'] as String?;
    if (filename == null) return;
    try {
      final cached = await _cacheAttachment(message);
      final directory = await getTemporaryDirectory();
      final safeName = (message['mediaName'] as String? ?? 'attachment').replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = cached ?? File('${directory.path}/${message['id']}_$safeName');
      if (cached == null) {
        final bytes = await _api.downloadAttachment(widget.session.token, widget.conversationId, filename);
        await file.writeAsBytes(bytes, flush: true);
      }
      await OpenFilex.open(file.path);
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فتح المرفق على هذا الجهاز.')));
    }
  }

  Future<void> _reportMessage(Map<String, dynamic> message) async {
    final sender = Map<String, dynamic>.from(message['sender'] as Map? ?? {});
    final targetUserId = sender['id'] as String?;
    final messageId = message['id'] as String?;
    if (targetUserId == null || messageId == null || targetUserId == widget.session.userId) return;
    final reason = await showDialog<String>(context: context, builder: (ctx) => SimpleDialog(
      title: const Text('الإبلاغ عن الرسالة'),
      children: [
        for (final item in const {
          'SPAM': 'رسائل مزعجة',
          'HARASSMENT': 'إساءة أو مضايقة',
          'INAPPROPRIATE': 'محتوى غير لائق',
          'IMPERSONATION': 'انتحال شخصية',
          'OTHER': 'سبب آخر',
        }.entries)
          SimpleDialogOption(onPressed: () => Navigator.pop(ctx, item.key), child: Text(item.value)),
      ],
    ));
    if (reason == null || !mounted) return;
    try {
      await _api.submitUserReport(
        token: widget.session.token,
        targetUserId: targetUserId,
        conversationId: widget.conversationId,
        messageId: messageId,
        reason: reason,
      );
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال بلاغ الرسالة إلى إدارة التطبيق.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _send() async {
    final value = _text.text.trim();
    if (value.isEmpty || _sending) return;
    setState(() => _sending = true);
    _text.clear();
    _typingTimer?.cancel();
    _typingSent = false;
    _realtime.setTyping(false);
    try {
      await _api.sendMessage(widget.session.token, widget.conversationId, value);
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) {
        _text.text = value;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally { if (mounted) setState(() => _sending = false); }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title), actions: [
      IconButton(
        tooltip: _autoDownloadMedia ? 'إيقاف التنزيل التلقائي' : 'تفعيل التنزيل التلقائي',
        onPressed: _toggleAutoDownloadMedia,
        icon: Icon(_autoDownloadMedia ? Icons.download_for_offline : Icons.download_for_offline_outlined)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(
        tooltip: _groupAudioEnabled ? 'تعطيل الرسائل الصوتية' : 'تفعيل الرسائل الصوتية',
        onPressed: _toggleGroupAudio,
        icon: Icon(_groupAudioEnabled ? Icons.mic : Icons.mic_off)),
      if (!widget.isGroup) IconButton(
        tooltip: 'مكالمة صوتية',
        onPressed: () => _openPrivateCall('CALL_AUDIO'),
        icon: const Icon(Icons.call)),
      if (!widget.isGroup) IconButton(
        tooltip: 'مكالمة فيديو',
        onPressed: () => _openPrivateCall('CALL_VIDEO'),
        icon: const Icon(Icons.videocam_outlined)),
      if (widget.isGroup) IconButton(tooltip: 'الاستطلاعات', onPressed: _showPolls, icon: const Icon(Icons.poll_outlined)),
      if (widget.isGroup) IconButton(tooltip: 'اضغط وتحدث', onPressed: _showPttPanel, icon: const Icon(Icons.record_voice_over_outlined)),
      if (widget.isGroup) IconButton(
        tooltip: 'البث الصوتي ومشاركة الشاشة',
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => GroupBroadcastScreen(
          session: widget.session, conversationId: widget.conversationId, myRole: widget.myRole))),
        icon: const Icon(Icons.podcasts)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(tooltip: 'إعدادات المجموعة', onPressed: _manageGroupSettings, icon: const Icon(Icons.tune)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(tooltip: 'إعدادات الوسائط', onPressed: _manageGroupMediaSettings, icon: const Icon(Icons.perm_media)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(tooltip: 'رابط الدعوة', onPressed: _manageInvite, icon: const Icon(Icons.link)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(tooltip: 'طلبات الانضمام', onPressed: _showJoinRequests, icon: const Icon(Icons.person_add_alt)),
      if (widget.isGroup && widget.myRole == 'OWNER') IconButton(tooltip: 'إنشاء استطلاع', onPressed: _createPoll, icon: const Icon(Icons.add_chart)),
      if (widget.isGroup) IconButton(tooltip: 'الرسائل المثبتة', onPressed: _showPins, icon: const Icon(Icons.push_pin_outlined)),
      if (widget.isGroup) IconButton(tooltip: 'أعضاء المجموعة', onPressed: _manageMembers, icon: const Icon(Icons.groups_outlined)),
      if (widget.isGroup && (widget.myRole == 'OWNER' || widget.myRole == 'MODERATOR')) IconButton(tooltip: 'إضافة عضو', onPressed: _addMember, icon: const Icon(Icons.person_add_alt_1)),
      if (widget.isGroup && widget.myRole != 'OWNER') IconButton(tooltip: 'مغادرة المجموعة', onPressed: _leaveGroup, icon: const Icon(Icons.exit_to_app)),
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
              final isDeleted = message['deletedAt'] != null;
              return TweenAnimationBuilder<double>(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                tween: Tween<double>(begin: 0, end: 1),
                builder: (context, progress, child) => Opacity(
                  opacity: progress,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - progress)),
                    child: child,
                  ),
                ),
                child: GestureDetector(
                onLongPress: !isDeleted && (widget.canPin || _canDeleteMessages)
                    ? () => _showMessageActions(message) : null,
                child: Align(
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
                    if (isDeleted)
                      Text('تم حذف هذه الرسالة', style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: Theme.of(context).colorScheme.onSurfaceVariant))
                    else if (message['type'] == 'IMAGE' && message['mediaPath'] != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: _cachedMediaPath(message) != null && File(_cachedMediaPath(message)!).existsSync()
                          ? Image.file(File(_cachedMediaPath(message)!), width: 220, height: 190, fit: BoxFit.cover)
                          : Image.network(
                          _api.mediaUrl(widget.conversationId, message['mediaPath'] as String),
                          headers: {'Authorization': 'Bearer ${widget.session.token}'},
                          width: 220, height: 190, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const Padding(
                            padding: EdgeInsets.all(12), child: Text('تعذر عرض الصورة')),
                        ),
                      )
                    else if (message['type'] == 'AUDIO')
                      InkWell(onTap: () => _playVoiceMessage(message), child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(_playingMessageId == message['id'] ? Icons.stop_circle_outlined : Icons.play_circle_fill, size: 34), const SizedBox(width: 8), Text(message['isAnnouncement'] == true ? 'إعلان صوتي من مدير المجموعة' : 'رسالة صوتية')]))
                    else if (message['type'] == 'VIDEO' || message['type'] == 'FILE')
                      InkWell(
                        onTap: () => _openAttachment(message),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(message['type'] == 'VIDEO' ? Icons.play_circle_outline : Icons.insert_drive_file_outlined, size: 30),
                          const SizedBox(width: 8),
                          Flexible(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(message['mediaName'] as String? ?? 'مرفق', maxLines: 2, overflow: TextOverflow.ellipsis),
                            Text('اضغط للتنزيل والفتح', style: Theme.of(context).textTheme.labelSmall),
                          ])),
                        ]),
                      ),
                    if (!isDeleted && (message['content'] as String? ?? '').isNotEmpty && message['type'] != 'FILE' && message['type'] != 'AUDIO')
                      Padding(padding: const EdgeInsets.only(top: 4), child: Text(message['content'] as String)),
                    if (mine && (message['reads'] as List<dynamic>? ?? []).isNotEmpty)
                      Text(
                        'قرأها: ${(message['reads'] as List<dynamic>).map((r) => (r as Map<String, dynamic>)['user']['displayName']).join('، ')}',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    const SizedBox(height: 3),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_time(message['createdAt'] as String?),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      if (!mine && !isDeleted) IconButton(
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        padding: EdgeInsets.zero,
                        tooltip: 'الإبلاغ عن الرسالة',
                        onPressed: () => _reportMessage(message),
                        icon: const Icon(Icons.flag_outlined, size: 16),
                      ),
                    ]),
                  ]),
                ),
              )),
              );
            },
          )),
      if (_typingName != null)
        Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Align(alignment: Alignment.centerLeft,
            child: Text('$_typingName يكتب الآن...', style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary, fontStyle: FontStyle.italic)))),
      if (widget.isGroup && _mentionQuery != null)
        SizedBox(height: 48, child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          children: [
            ActionChip(label: const Text('@الكل'), onPressed: () => _selectMention('all')),
            ..._mentionSuggestions.map((member) => Padding(
              padding: const EdgeInsetsDirectional.only(start: 6),
              child: ActionChip(
                avatar: const Icon(Icons.person_outline, size: 16),
                label: Text(member['displayName'] as String? ?? 'عضو'),
                onPressed: () => _selectMention(member['displayName'] as String? ?? 'عضو'),
              ),
            )),
          ],
        )),
      SafeArea(top: false, child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Row(children: [
          if (_previewPath != null) ...[
            IconButton(onPressed: _previewVoiceRecording, tooltip: 'استماع قبل الإرسال', icon: const Icon(Icons.play_circle_outline)),
            IconButton(onPressed: _sending ? null : _discardVoiceRecording, tooltip: 'حذف التسجيل', icon: const Icon(Icons.delete_outline)),
            if (widget.isGroup && widget.myRole == 'OWNER')
              IconButton(
                onPressed: _sending ? null : () => setState(() => _sendAsAnnouncement = !_sendAsAnnouncement),
                tooltip: 'إرسال كإعلان صوتي لجميع أعضاء المجموعة',
                color: _sendAsAnnouncement ? Theme.of(context).colorScheme.primary : null,
                icon: const Icon(Icons.campaign_outlined),
              ),
            IconButton.filled(onPressed: _sending ? null : _sendVoiceRecording, tooltip: _sendAsAnnouncement ? 'إرسال الإعلان الصوتي' : 'إرسال الرسالة الصوتية', icon: const Icon(Icons.send)),
          ] else if (_recording)
            IconButton.filled(onPressed: _stopVoiceRecording, tooltip: 'إيقاف التسجيل', icon: const Icon(Icons.stop_circle))
          else
            IconButton(onPressed: _sending ? null : _startVoiceRecording, tooltip: 'تسجيل رسالة صوتية', icon: const Icon(Icons.mic_none)),
          IconButton(onPressed: _sending || _recording || _previewPath != null ? null : _attach, tooltip: 'إرفاق صورة أو فيديو أو ملف', icon: const Icon(Icons.attach_file)),
          Expanded(child: TextField(enabled: !_recording && _previewPath == null, controller: _text, minLines: 1, maxLines: 4,
            textInputAction: TextInputAction.send, onSubmitted: (_) => _send(),
            onChanged: (value) {
              if (widget.isGroup) _updateMentionQuery(value);
              if (value.trim().isEmpty) {
                _typingTimer?.cancel();
                if (_typingSent) { _typingSent = false; _realtime.setTyping(false); }
              } else {
                if (!_typingSent) { _typingSent = true; _realtime.setTyping(true); }
                _typingTimer?.cancel();
                _typingTimer = Timer(const Duration(seconds: 2), () {
                  _typingSent = false;
                  _realtime.setTyping(false);
                });
              }
            },
            decoration: const InputDecoration(hintText: 'اكتب رسالة...', border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          IconButton.filled(
            onPressed: _sending || _recording || _previewPath != null ? null : _send,
            tooltip: 'إرسال الرسالة',
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: _sending
                  ? const SizedBox(
                      key: ValueKey<String>('sending'),
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.send,
                      key: ValueKey<String>('send'),
                    ),
            ),
          ),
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


class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});
  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen> {
  String _version = '...';

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = '${info.version} (${info.buildNumber})');
    });
  }

  void _showDocument(String title, String content) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(content)),
      actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق'))],
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('حول استراحتي')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      const SizedBox(height: 20),
      const CircleAvatar(radius: 42, child: Icon(Icons.forum_outlined, size: 42)),
      const SizedBox(height: 12),
      Text('استراحتي', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
      Text('تواصل ومحادثات جماعية', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium),
      const SizedBox(height: 8),
      Text('الإصدار $_version', textAlign: TextAlign.center),
      const SizedBox(height: 24),
      Card(child: ListTile(
        leading: const Icon(Icons.privacy_tip_outlined),
        title: const Text('سياسة الخصوصية'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => _showDocument('سياسة الخصوصية',
          'يجمع التطبيق بيانات الحساب الأساسية مثل المعرف واسم العرض والملف الشخصي، ويخزن الرسائل والمرفقات وبيانات المجموعات على خادم التطبيق لتقديم خدمات التواصل.\n\nتُستخدم بيانات الحساب لتشغيل الخدمة وإدارة المحادثات والحماية من الإساءة. قد يراجع مدير التطبيق البلاغات وطلبات الدعم وسجلات الإشراف.\n\nتخضع مدة الاحتفاظ بالرسائل لإعدادات مدير التطبيق، مع مراعاة الرسائل المثبتة والمستثناة. تُحفظ النسخ الاحتياطية في مساحة الخادم المخصصة لها.\n\nلا تشارك كلمة المرور أو إجابة سؤال الأمان مع أي شخص. يمكنك تغيير بيانات الأمان من إعدادات الحساب.'),
      )),
      Card(child: ListTile(
        leading: const Icon(Icons.gavel_outlined),
        title: const Text('شروط الاستخدام'),
        trailing: const Icon(Icons.chevron_left),
        onTap: () => _showDocument('شروط الاستخدام',
          'استخدم استراحتي للتواصل المشروع والمحترم. يُمنع إرسال التهديدات أو المضايقات أو المحتوى غير القانوني أو انتحال شخصية الآخرين أو إساءة استخدام المجموعات.\n\nيمكن للأعضاء الإبلاغ عن السلوك المخالف، ويحق لإدارة التطبيق مراجعة البلاغات واتخاذ إجراءات مثل التحذير أو تقييد الكتابة أو تعطيل الحساب.\n\nلا تحاول الوصول إلى حسابات الآخرين أو تجاوز صلاحيات المجموعات. قد تتغير الميزات والسياسات مع تحديث التطبيق.'),
      )),
      Card(child: const ListTile(
        leading: Icon(Icons.copyright_outlined),
        title: Text('حقوق التطبيق'),
        subtitle: Text('استراحتي — جميع الحقوق محفوظة.'),
      )),
    ]),
  );
}

class MentionNotificationsScreen extends StatefulWidget {
  const MentionNotificationsScreen({super.key, required this.session});
  final AuthSession session;
  @override
  State<MentionNotificationsScreen> createState() => _MentionNotificationsScreenState();
}

class _MentionNotificationsScreenState extends State<MentionNotificationsScreen> {
  final _api = AuthService();
  List<dynamic> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final values = await _api.mentionNotifications(widget.session.token);
      if (mounted) setState(() { _items = values; _loading = false; _error = null; });
    } on auth.ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _open(Map<String, dynamic> item) async {
    final message = Map<String, dynamic>.from(item['message'] as Map);
    final conversation = Map<String, dynamic>.from(message['conversation'] as Map);
    try { await _api.markMentionNotificationRead(widget.session.token, item['id'] as String); }
    on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatRoomScreen(
      session: widget.session, conversationId: conversation['id'] as String,
      title: conversation['title'] as String? ?? 'محادثة',
      isGroup: conversation['type'] == 'GROUP',
    )));
    _load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الإشعارات والإشارات'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _items.isEmpty ? const Center(child: Text('لا توجد إشارات إليك حتى الآن.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        final message = Map<String, dynamic>.from(item['message'] as Map);
        final sender = Map<String, dynamic>.from(message['sender'] as Map);
        final conversation = Map<String, dynamic>.from(message['conversation'] as Map);
        final unread = item['readAt'] == null;
        return Card(child: ListTile(
          leading: CircleAvatar(child: Icon(unread ? Icons.mark_chat_unread : Icons.alternate_email)),
          title: Text('${sender['displayName'] ?? 'عضو'} أشار إليك'),
          subtitle: Text('${conversation['title'] ?? 'محادثة'}\n${message['content'] ?? ''}'),
          isThreeLine: true,
          trailing: unread ? const Icon(Icons.circle, size: 10, color: Colors.teal) : null,
          onTap: () => _open(item),
        ));
      }),
  );
}

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key, required this.session, this.initialAnnouncementId});
  final AuthSession session;
  final String? initialAnnouncementId;
  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
  final _api = AuthService();
  final _realtime = AnnouncementRealtimeService();
  List<dynamic> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(token: widget.session.token, onAnnouncement: (item) {
      if (!mounted || _items.any((existing) => (existing as Map)['id'] == item['id'])) return;
      setState(() => _items = [item, ..._items]);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('إعلان جديد: ${item['title'] ?? ''}')));
    });
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await _api.announcements(widget.session.token);
      if (!mounted) return;
      setState(() { _items = items; _loading = false; _error = null; });
      final announcementId = widget.initialAnnouncementId;
      if (announcementId != null) {
        for (final raw in items) {
          if (raw is Map && raw['id'] == announcementId) {
            final item = Map<String, dynamic>.from(raw);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _showAnnouncement(item);
            });
            break;
          }
        }
      }
    } on auth.ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _showAnnouncement(Map<String, dynamic> item) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(item['title'] as String? ?? 'إعلان'),
        content: SingleChildScrollView(child: Text(item['body'] as String? ?? '')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إغلاق')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعلانات استراحتي'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
    ]),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _items.isEmpty ? const Center(child: Text('لا توجد إعلانات حالياً.'))
      : ListView.builder(itemCount: _items.length, itemBuilder: (context, index) {
        final item = Map<String, dynamic>.from(_items[index] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.campaign)),
          title: Text(item['title'] as String? ?? ''),
          subtitle: Text('${item['body'] ?? ''}\n${item['conversation']?['title'] ?? 'إعلان عام'}'),
          isThreeLine: true,
          onTap: () => _showAnnouncement(item),
        ));
      }),
  );
}

class SupportCenterScreen extends StatefulWidget {
  const SupportCenterScreen({super.key, required this.session});
  final AuthSession session;
  @override
  State<SupportCenterScreen> createState() => _SupportCenterScreenState();
}

class _SupportCenterScreenState extends State<SupportCenterScreen> {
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('وصل رد أو تحديث جديد من الدعم الفني.')));
    });
  }

  @override
  void dispose() { _realtime.dispose(); super.dispose(); }

  Future<void> _load() async {
    try {
      final items = await _api.supportTickets(widget.session.token);
      if (mounted) setState(() { _tickets = items; _loading = false; _error = null; });
    } on auth.ApiException catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _newTicket() async {
    final subject = TextEditingController();
    final message = TextEditingController();
    final sent = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('طلب دعم جديد'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: subject, maxLength: 120, decoration: const InputDecoration(labelText: 'عنوان الطلب')),
        TextField(controller: message, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'اشرح المشكلة أو الاقتراح')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إرسال')),
      ],
    ));
    if (sent != true || subject.text.trim().length < 3 || message.text.trim().length < 3) return;
    try {
      await _api.createSupportTicket(widget.session.token, subject.text.trim(), message.text.trim());
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _openTicket(Map<String, dynamic> ticket) async {
    final controller = TextEditingController();
    List<dynamic> messages = [];
    try { messages = await _api.supportMessages(widget.session.token, ticket['id'] as String); }
    on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
        child: SizedBox(height: MediaQuery.of(ctx).size.height * .65, child: Column(children: [
          Text(ticket['subject'] as String? ?? 'طلب دعم', style: Theme.of(ctx).textTheme.titleLarge),
          Expanded(child: ListView(children: messages.map((raw) {
            final item = Map<String, dynamic>.from(raw as Map);
            final sender = Map<String, dynamic>.from(item['sender'] as Map);
            return Align(alignment: sender['role'] == 'ADMIN' ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
              child: Card(child: Padding(padding: const EdgeInsets.all(10), child: Text(item['content'] as String? ?? ''))));
          }).toList())),
          Row(children: [
            Expanded(child: TextField(controller: controller, decoration: const InputDecoration(hintText: 'اكتب ردك...'))),
            IconButton(icon: const Icon(Icons.send), onPressed: () async {
              final value = controller.text.trim(); if (value.isEmpty) return;
              try {
                await _api.sendSupportMessage(widget.session.token, ticket['id'] as String, value);
                controller.clear();
                final updated = await _api.supportMessages(widget.session.token, ticket['id'] as String);
                setSheet(() => messages = updated);
                await _load();
              } on auth.ApiException catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
              }
            }),
          ]),
        ])),
      )),
    );
  }

  String _status(String? value) => switch (value) {
    'IN_PROGRESS' => 'قيد المعالجة',
    'REPLIED' => 'تم الرد',
    'CLOSED' => 'مغلق',
    _ => 'جديد',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الدعم الفني'), actions: [
      IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: _newTicket, icon: const Icon(Icons.add_comment_outlined)),
    ]),
    floatingActionButton: FloatingActionButton.extended(onPressed: _newTicket, icon: const Icon(Icons.add), label: const Text('طلب جديد')),
    body: _loading ? const Center(child: CircularProgressIndicator())
      : _error != null ? Center(child: Text(_error!))
      : _tickets.isEmpty ? const Center(child: Text('لا توجد طلبات دعم. اضغط «طلب جديد» للتواصل مع الإدارة.'))
      : ListView.builder(itemCount: _tickets.length, itemBuilder: (context, index) {
        final ticket = Map<String, dynamic>.from(_tickets[index] as Map);
        return Card(child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.support_agent)),
          title: Text(ticket['subject'] as String? ?? 'طلب دعم'),
          subtitle: Text('${_status(ticket['status'] as String?)} • ${ticket['_count']?['messages'] ?? 0} رسالة'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => _openTicket(ticket),
        ));
      }),
  );
}

class GroupMembersScreen extends StatefulWidget {
  const GroupMembersScreen({super.key, required this.session, required this.conversationId, required this.myRole});
  final AuthSession session;
  final String conversationId;
  final String myRole;
  @override
  State<GroupMembersScreen> createState() => _GroupMembersScreenState();
}

class _GroupMembersScreenState extends State<GroupMembersScreen> {
  String _time(String? raw) {
    if (raw == null || raw.isEmpty) return 'غير متاح';
    final value = DateTime.tryParse(raw);
    if (value == null) return 'غير متاح';
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return '$day/$month/${local.year} $hour:$minute';
  }

  Future<void> _showMemberProfile(Map<String, dynamic> member) async {
    try {
      final user = await _api.conversationUserProfile(
        widget.session.token, widget.conversationId, member['userId'] as String);
      final blockStatus = await _api.userBlockStatus(widget.session.token, member['userId'] as String);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(children: [
            CircleAvatar(child: Text(user['profileEmoji'] as String? ?? '🙂')),
            const SizedBox(width: 10),
            Expanded(child: Text(user['displayName'] as String? ?? 'عضو')),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('المعرف: ${user['publicId'] ?? 'غير محدد'}'),
            const SizedBox(height: 6),
            Text('آخر ظهور: ${user['lastSeenAt'] == null ? 'غير متاح' : _time(user['lastSeenAt'] as String?)}'),
            const SizedBox(height: 8),
            Text((user['bio'] as String? ?? '').isEmpty ? 'لا يوجد وصف شخصي.' : user['bio'] as String),
            const SizedBox(height: 8),
            Text(user['role'] == 'ADMIN' ? 'مدير التطبيق' : (member['role'] == 'OWNER' ? 'مدير المجموعة' : member['role'] == 'MODERATOR' ? 'مشرف' : 'عضو')),
          ]),
          actions: [
            TextButton(
              onPressed: () async {
                final userId = member['userId'] as String;
                Navigator.pop(ctx);
                final reason = await showDialog<String>(
                  context: context,
                  builder: (dialogContext) => SimpleDialog(
                    title: const Text('الإبلاغ عن العضو'),
                    children: [
                      for (final item in const {
                        'SPAM': 'رسائل مزعجة',
                        'HARASSMENT': 'إساءة أو مضايقة',
                        'INAPPROPRIATE': 'محتوى غير لائق',
                        'IMPERSONATION': 'انتحال شخصية',
                        'OTHER': 'سبب آخر',
                      }.entries)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(dialogContext, item.key),
                          child: Text(item.value),
                        ),
                    ],
                  ),
                );
                if (reason == null || !mounted) return;
                try {
                  await _api.submitUserReport(
                    token: widget.session.token,
                    targetUserId: userId,
                    conversationId: widget.conversationId,
                    reason: reason,
                  );
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال البلاغ إلى إدارة التطبيق.')));
                } on auth.ApiException catch (e) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                }
              },
              child: const Text('إبلاغ عن العضو'),
            ),
            if (blockStatus['blocked'] == true)
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  try {
                    await _api.unblockUser(widget.session.token, member['userId'] as String);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إلغاء الحظر.')));
                  } on auth.ApiException catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                  }
                },
                child: const Text('إلغاء الحظر'),
              )
            else
              TextButton(
                onPressed: () async {
                  final userId = member['userId'] as String;
                  Navigator.pop(ctx);
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('حظر العضو'),
                      content: const Text('لن تتمكن أنت وهذا العضو من مراسلة بعضكما في المحادثات الخاصة. سيبقى العضو في المجموعات المشتركة.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('إلغاء')),
                        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('حظر')),
                      ],
                    ),
                  );
                  if (confirm != true || !mounted) return;
                  try {
                    await _api.blockUser(widget.session.token, userId);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حظر العضو في المحادثات الخاصة.')));
                  } on auth.ApiException catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                  }
                },
                child: const Text('حظر في الخاص', style: TextStyle(color: Colors.red)),
              ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          ],
        ),
      );
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }


  final _api = AuthService();
  final _realtime = ConversationRealtimeService();
  List<dynamic> _members = [];
  final Set<String> _onlineIds = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    _realtime.connect(
      token: widget.session.token,
      conversationId: widget.conversationId,
      onMessage: (_) {},
      onTyping: (_) {},
      onPresence: (event) {
        if (!mounted) return;
        if (event['snapshot'] == true || event['userIds'] is List) {
          final ids = (event['userIds'] as List<dynamic>? ?? const []).whereType<String>().toSet();
          setState(() { _onlineIds..clear()..addAll(ids); });
        } else if (event['userId'] is String) {
          setState(() {
            final id = event['userId'] as String;
            if (event['online'] == true) {
              _onlineIds.add(id);
            } else {
              _onlineIds.remove(id);
              if (event['lastSeenAt'] is String) {
                _members = _members.map((raw) {
                  final member = Map<String, dynamic>.from(raw as Map);
                  if (member['userId'] == id) member['lastSeenAt'] = event['lastSeenAt'];
                  return member;
                }).toList();
              }
            }
          });
        }
      },
    );
  }

  @override
  void dispose() {
    _realtime.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final members = await _api.groupMembers(widget.session.token, widget.conversationId);
      if (mounted) setState(() { _members = members; _loading = false; });
    } on auth.ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _action(String action, Map<String, dynamic> member) async {
    final id = member['userId'] as String;
    try {
      switch (action) {
        case 'promote':
          await _api.setMemberRole(widget.session.token, widget.conversationId, id, 'MODERATOR');
          break;
        case 'demote':
          await _api.setMemberRole(widget.session.token, widget.conversationId, id, 'MEMBER');
          break;
        case 'pin_on':
          await _api.setPinPermission(widget.session.token, widget.conversationId, id, true);
          break;
        case 'pin_off':
          await _api.setPinPermission(widget.session.token, widget.conversationId, id, false);
          break;
        case 'ptt_on':
          await _api.setPttDirectAccess(widget.session.token, widget.conversationId, id, true);
          break;
        case 'ptt_off':
          await _api.setPttDirectAccess(widget.session.token, widget.conversationId, id, false);
          break;
        case 'remove':
          await _api.removeGroupMember(widget.session.token, widget.conversationId, id);
          break;
      }
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('أعضاء المجموعة')),
    body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        itemCount: _members.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final member = _members[index] as Map<String, dynamic>;
          final role = member['role'] as String;
          final isOwner = widget.myRole == 'OWNER';
          final isModerator = widget.myRole == 'MODERATOR';
          final canManage = isOwner || (isModerator && role == 'MEMBER');
          final options = <PopupMenuEntry<String>>[];
          if (isOwner && role == 'MEMBER') options.add(const PopupMenuItem(value: 'promote', child: Text('تعيين مشرف')));
          if (isOwner && role == 'MODERATOR') {
            options.add(const PopupMenuItem(value: 'demote', child: Text('إزالة صلاحية المشرف')));
            options.add(PopupMenuItem(value: member['canPin'] == true ? 'pin_off' : 'pin_on',
              child: Text(member['canPin'] == true ? 'سحب صلاحية تثبيت الرسائل' : 'منح صلاحية تثبيت الرسائل')));
          }
          if (isOwner && role != 'OWNER') options.add(PopupMenuItem(
            value: member['canPttDirectly'] == true ? 'ptt_off' : 'ptt_on',
            child: Text(member['canPttDirectly'] == true ? 'سحب التحدث المباشر' : 'السماح بالتحدث المباشر')));
          if (canManage) options.add(const PopupMenuItem(value: 'remove', child: Text('إزالة من المجموعة')));
          return ListTile(
            leading: CircleAvatar(child: Text(((member['displayName'] as String?)?.isNotEmpty == true ? (member['displayName'] as String).substring(0, 1) : '?'))),
            onTap: () => _showMemberProfile(member),
            title: Text(member['displayName'] as String? ?? 'عضو'),
            subtitle: Text([
              role == 'OWNER' ? 'مدير المجموعة' : role == 'MODERATOR'
                ? (member['canPin'] == true ? 'مشرف • يستطيع تثبيت الرسائل' : 'مشرف')
                : (member['canPttDirectly'] == true ? 'عضو • تحدث مباشر' : 'عضو'),
              _onlineIds.contains(member['userId'])
                ? 'متصل الآن'
                : 'آخر ظهور: ${member['lastSeenAt'] == null ? 'غير متاح' : _time(member['lastSeenAt'] as String?)}',
            ].join(' • ')),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.circle, size: 9, color: _onlineIds.contains(member['userId']) ? Colors.green : Colors.grey),
              if (options.isNotEmpty) PopupMenuButton<String>(
              onSelected: (value) => _action(value, member),
              itemBuilder: (_) => options,
              ),
            ]),
          );
        },
      ),
    ),
  );
}


class PrivateCallScreen extends StatefulWidget {
  const PrivateCallScreen({
    super.key,
    required this.session,
    required this.conversationId,
    required this.mode,
  });

  final AuthSession session;
  final String conversationId;
  final String mode;

  @override
  State<PrivateCallScreen> createState() => _PrivateCallScreenState();
}

class _PrivateCallScreenState extends State<PrivateCallScreen> {
  final RealtimeMediaService _media = RealtimeMediaService();
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  bool _ready = false;
  bool _connected = false;
  bool _ending = false;
  String? _error;

  bool get _video => widget.mode == 'CALL_VIDEO';

  @override
  void initState() {
    super.initState();
    _startCall();
  }

  Future<void> _startCall() async {
    try {
      if (_video) {
        await _localRenderer.initialize();
        await _remoteRenderer.initialize();
      }
      await _media.join(
        token: widget.session.token,
        conversationId: widget.conversationId,
        userId: widget.session.userId,
        mode: widget.mode,
        speaking: true,
        onRemoteStream: (_, stream) {
          if (!mounted) return;
          if (_video) _remoteRenderer.srcObject = stream;
          setState(() => _connected = true);
        },
        onPeerLeft: (_) {
          if (mounted) setState(() => _connected = false);
        },
        onError: (message) {
          if (mounted) setState(() => _error = message);
        },
      );
      if (_video && _media.localStream != null) {
        _localRenderer.srcObject = _media.localStream;
      }
      if (mounted) setState(() => _ready = true);
    } catch (error) {
      if (mounted) setState(() { _ready = true; _error = 'تعذر بدء المكالمة: $error'; });
    }
  }

  Future<void> _endCall() async {
    if (_ending) return;
    _ending = true;
    await _media.leave();
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    unawaited(_media.dispose());
    if (_video) {
      unawaited(_localRenderer.dispose());
      unawaited(_remoteRenderer.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_video ? 'مكالمة فيديو' : 'مكالمة صوتية'),
      automaticallyImplyLeading: false,
      actions: [
        IconButton(tooltip: 'إنهاء المكالمة', onPressed: _endCall,
          icon: const Icon(Icons.call_end, color: Colors.red)),
      ],
    ),
    body: Stack(children: [
      Positioned.fill(
        child: _video && _connected
          ? RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
          : Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircleAvatar(radius: 48, child: Icon(_video ? Icons.videocam : Icons.person, size: 48)),
                const SizedBox(height: 16),
                Text(_connected ? 'متصل' : 'بانتظار الطرف الآخر...', style: Theme.of(context).textTheme.titleMedium),
                if (!_ready) const Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
                if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, textAlign: TextAlign.center)),
              ])),
            ),
      ),
      if (_video && _ready)
        Positioned(
          right: 16, bottom: 20, width: 112, height: 160,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: RTCVideoView(_localRenderer, mirror: true,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
          ),
        ),
    ]),
  );
}

class GroupBroadcastScreen extends StatefulWidget {
  const GroupBroadcastScreen({super.key, required this.session, required this.conversationId, required this.myRole});
  final AuthSession session;
  final String conversationId;
  final String myRole;
  @override
  State<GroupBroadcastScreen> createState() => _GroupBroadcastScreenState();
}

class _GroupBroadcastScreenState extends State<GroupBroadcastScreen> {
  final AuthService _api = AuthService();
  final RealtimeMediaService _audio = RealtimeMediaService();
  final RealtimeMediaService _screen = RealtimeMediaService();
  final RTCVideoRenderer _screenRenderer = RTCVideoRenderer();
  final TextEditingController _chatController = TextEditingController();
  List<dynamic> _chatMessages = [];
  List<dynamic> _pinnedMessages = [];
  bool _sendingChat = false;
  Map<String, dynamic>? _state;
  Timer? _timer;
  bool _loading = true;
  bool _audioJoining = false, _audioJoined = false, _speaking = false;
  bool _screenJoining = false, _screenJoined = false, _sharingScreen = false;
  String? _error;

  void _handleMediaError(String message) {
    if (!mounted) return;
    setState(() {
      if (message == 'BROADCAST_FORCE_STOP' || message == 'BROADCAST_ENDED') {
        _speaking = false;
        _audioJoined = false;
      }
      if (message == 'SCREEN_FORCE_STOP') {
        _sharingScreen = false;
        _screenJoined = false;
        _screenRenderer.srcObject = null;
      }
    });
    if (message != 'BROADCAST_ENDED') {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        message == 'BROADCAST_FORCE_STOP' ? 'تم سحب صلاحية الميكروفون.' :
        message == 'SCREEN_FORCE_STOP' ? 'أوقف مدير المجموعة مشاركة الشاشة.' : message)));
    }
  }

  bool get _isOwner => widget.myRole == 'OWNER';
  Map<String, dynamic>? get _broadcast => _state?['broadcast'] as Map<String, dynamic>?;
  bool get _active => _broadcast?['isActive'] == true;
  List<dynamic> get _requests => _broadcast?['requests'] as List<dynamic>? ?? [];

  @override
  void initState() {
    super.initState();
    unawaited(_screenRenderer.initialize());
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final value = await _api.broadcastState(widget.session.token, widget.conversationId);
      final messages = await _api.messages(widget.session.token, widget.conversationId);
      final pins = await _api.pinnedMessages(widget.session.token, widget.conversationId);
      if (!mounted) return;
      setState(() { _state = value; _chatMessages = messages; _pinnedMessages = pins; _loading = false; _error = null; });
      if (value['broadcast'] != null) {
        await _ensureAudioListener();
        if (value['screenSharingEnabled'] == true) await _ensureScreenListener();
      } else {
        await _stopMedia();
      }
    } on auth.ApiException catch (e) {
      if (mounted && !silent) setState(() { _loading = false; _error = e.message; });
    }
  }

  Future<void> _ensureAudioListener() async {
    if (_audioJoining || _audioJoined || _speaking || !_active) return;
    _audioJoining = true;
    try {
      await _audio.join(
        token: widget.session.token, conversationId: widget.conversationId,
        userId: widget.session.userId, mode: 'BROADCAST', speaking: false,
        onRemoteStream: (_, __) {}, onPeerLeft: (_) {},
        onError: _handleMediaError,
      );
      _audioJoined = true;
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر الانضمام إلى البث: $error')));
    } finally { _audioJoining = false; }
  }

  Future<void> _ensureScreenListener() async {
    if (_screenJoining || _screenJoined || _sharingScreen || !_active ||
        _state?['screenSharingEnabled'] != true) return;
    _screenJoining = true;
    try {
      await _screen.join(
        token: widget.session.token, conversationId: widget.conversationId,
        userId: widget.session.userId, mode: 'SCREEN', speaking: false,
        onRemoteStream: (_, stream) { if (mounted) { _screenRenderer.srcObject = stream; setState(() {}); } },
        onPeerLeft: (_) { if (mounted) setState(() => _screenRenderer.srcObject = null); },
        onError: _handleMediaError,
      );
      _screenJoined = true;
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر عرض الشاشة: $error')));
    } finally { _screenJoining = false; }
  }

  Future<void> _startBroadcast() async {
    try {
      await _api.startBroadcast(widget.session.token, widget.conversationId);
      if (!mounted) return;
      await _load();
      await _startSpeaking();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _endBroadcast() async {
    try {
      await _api.endBroadcast(widget.session.token, widget.conversationId);
      await _stopMedia();
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _sendChatMessage() async {
    final value = _chatController.text.trim();
    if (value.isEmpty || _sendingChat) return;
    setState(() => _sendingChat = true);
    try {
      await _api.sendMessage(widget.session.token, widget.conversationId, value);
      _chatController.clear();
      await _load(silent: true);
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _sendingChat = false);
    }
  }

  Future<void> _requestToSpeak() async {
    try {
      await _api.requestBroadcastSpeaker(widget.session.token, widget.conversationId);
      await _load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إرسال طلب المشاركة إلى مدير المجموعة.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  bool get _mySpeakerGrant => _requests.any((raw) {
    final item = raw as Map<String, dynamic>;
    return item['userId'] == widget.session.userId && item['status'] == 'GRANTED';
  });

  Future<void> _startSpeaking() async {
    if (_speaking || !_active || (!_isOwner && !_mySpeakerGrant)) return;
    await _audio.leave();
    _audioJoined = false;
    try {
      await _audio.join(
        token: widget.session.token, conversationId: widget.conversationId,
        userId: widget.session.userId, mode: 'BROADCAST', speaking: true,
        onRemoteStream: (_, __) {}, onPeerLeft: (_) {},
        onError: _handleMediaError,
      );
      _speaking = true;
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر تشغيل الميكروفون: $error')));
      await _ensureAudioListener();
    }
  }

  Future<void> _stopSpeaking() async {
    if (!_speaking) return;
    _speaking = false;
    await _audio.leave();
    _audioJoined = false;
    await _ensureAudioListener();
    if (mounted) setState(() {});
  }

  Future<void> _toggleScreenShare() async {
    if (_sharingScreen) {
      await _screen.leave();
      _screenJoined = false;
      _sharingScreen = false;
      await _ensureScreenListener();
      if (mounted) setState(() {});
      return;
    }
    try {
      await _screen.leave();
      _screenJoined = false;
      await _screen.join(
        token: widget.session.token, conversationId: widget.conversationId,
        userId: widget.session.userId, mode: 'SCREEN', speaking: true,
        onRemoteStream: (_, stream) { if (mounted) { _screenRenderer.srcObject = stream; setState(() {}); } },
        onPeerLeft: (_) {},
        onError: _handleMediaError,
      );
      _sharingScreen = true;
      _screenJoined = true;
      if (mounted) setState(() {});
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذر بدء مشاركة الشاشة: $error')));
      await _ensureScreenListener();
    }
  }

  Future<void> _decide(String requestId, String decision) async {
    try {
      await _api.decideBroadcastSpeaker(widget.session.token, widget.conversationId, requestId, decision);
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _stopSpeaker(String userId) async {
    try {
      await _api.stopBroadcastSpeaker(widget.session.token, widget.conversationId, userId);
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _settings() async {
    bool enabled = _state?['enabled'] == true;
    bool screen = _state?['screenSharingEnabled'] == true;
    bool requests = _state?['allowRequests'] == true;
    final result = await showDialog<List<bool>>(context: context, builder: (ctx) =>
      StatefulBuilder(builder: (ctx, refresh) => AlertDialog(
        title: const Text('إعدادات البث'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('تفعيل البث الصوتي'),
            value: enabled, onChanged: (v) => refresh(() => enabled = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('السماح بمشاركة الشاشة'),
            value: screen, onChanged: (v) => refresh(() => screen = v)),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('السماح بطلب المشاركة بالميكروفون'),
            value: requests, onChanged: (v) => refresh(() => requests = v)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, [enabled, screen, requests]), child: const Text('حفظ')),
        ],
      )));
    if (result == null) return;
    try {
      await _api.updateBroadcastSettings(widget.session.token, widget.conversationId,
        enabled: result[0], screenSharingEnabled: result[1], allowRequests: result[2]);
      await _load();
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _stopMedia() async {
    await _audio.leave();
    await _screen.leave();
    _audioJoined = false;
    _screenJoined = false;
    _speaking = false;
    _sharingScreen = false;
    _screenRenderer.srcObject = null;
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_stopMedia());
    unawaited(_screen.dispose());
    unawaited(_audio.dispose());
    unawaited(_screenRenderer.dispose());
    _chatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending = _requests.where((raw) => (raw as Map<String, dynamic>)['status'] == 'PENDING').toList();
    final granted = _requests.where((raw) => (raw as Map<String, dynamic>)['status'] == 'GRANTED').toList();
    final screenSharerId = _broadcast?['screenSharerId'] as String?;
    final screenEnabled = _state?['screenSharingEnabled'] == true;
    return Scaffold(
      appBar: AppBar(
        title: const Text('البث الصوتي المباشر'),
        actions: [
          if (_isOwner) IconButton(tooltip: 'إعدادات البث', onPressed: _settings, icon: const Icon(Icons.settings)),
          IconButton(tooltip: 'تحديث', onPressed: _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
          ? Center(child: Text(_error!))
          : ListView(padding: const EdgeInsets.all(16), children: [
              Card(child: ListTile(
                leading: CircleAvatar(child: Icon(_active ? Icons.podcasts : Icons.podcasts_outlined)),
                title: Text(_active ? 'البث مباشر الآن' : 'لا يوجد بث مباشر'),
                subtitle: Text(_active ? 'يمكنك الاستماع أو طلب المشاركة.' : 'ابدأ بثاً صوتياً للمجموعة.'),
              )),
              if (!_active && _isOwner)
                FilledButton.icon(onPressed: _state?['enabled'] == true ? _startBroadcast : null,
                  icon: const Icon(Icons.play_arrow), label: const Text('بدء البث الصوتي')),
              if (_active && _isOwner)
                FilledButton.icon(onPressed: _endBroadcast, icon: const Icon(Icons.stop), label: const Text('إنهاء البث')),
              if (_active && !_isOwner && !_mySpeakerGrant && _state?['allowRequests'] == true)
                OutlinedButton.icon(onPressed: _requestToSpeak, icon: const Icon(Icons.front_hand), label: const Text('طلب المشاركة بالميكروفون')),
              if (_active && (_isOwner || _mySpeakerGrant))
                FilledButton.icon(
                  onPressed: _speaking ? _stopSpeaking : _startSpeaking,
                  icon: Icon(_speaking ? Icons.mic_off : Icons.mic),
                  label: Text(_speaking ? 'إيقاف الميكروفون' : 'تشغيل الميكروفون'),
                ),
              if (_active && screenEnabled) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _toggleScreenShare,
                  icon: Icon(_sharingScreen ? Icons.stop_screen_share : Icons.screen_share),
                  label: Text(_sharingScreen ? 'إيقاف مشاركة الشاشة' : 'مشاركة شاشة الهاتف'),
                ),
                if (screenSharerId != null)
                  Padding(padding: const EdgeInsets.only(top: 8),
                    child: Text(screenSharerId == widget.session.userId ? 'أنت تشارك الشاشة الآن.' : 'هناك عضو يشارك شاشته الآن.')),
                if (_isOwner && screenSharerId != null && screenSharerId != widget.session.userId)
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await _api.stopBroadcastScreenShare(widget.session.token, widget.conversationId);
                        await _load();
                      } on auth.ApiException catch (e) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                      }
                    },
                    icon: const Icon(Icons.stop_screen_share), label: const Text('إيقاف مشاركة العضو'),
                  ),
                if (_screenRenderer.srcObject != null)
                  SizedBox(height: 260, child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RTCVideoView(_screenRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain),
                  )),
              ],
              if (_isOwner && pending.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('طلبات المشاركة (${pending.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                ...pending.map((raw) {
                  final item = raw as Map<String, dynamic>;
                  final user = item['user'] as Map<String, dynamic>? ?? {};
                  return Card(child: ListTile(
                    title: Text(user['displayName'] as String? ?? 'عضو'),
                    subtitle: Text('المعرف: ${user['publicId'] ?? '---'}'),
                    trailing: Wrap(children: [
                      IconButton(onPressed: () => _decide(item['id'] as String, 'GRANT'),
                        icon: const Icon(Icons.check_circle_outline), tooltip: 'منح الميكروفون'),
                      IconButton(onPressed: () => _decide(item['id'] as String, 'REJECT'),
                        icon: const Icon(Icons.cancel_outlined), tooltip: 'رفض الطلب'),
                    ]),
                  ));
                }),
              ],
              if (_isOwner && granted.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text('المشاركون المصرح لهم (${granted.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                ...granted.map((raw) {
                  final item = raw as Map<String, dynamic>;
                  final user = item['user'] as Map<String, dynamic>? ?? {};
                  return ListTile(
                    title: Text(user['displayName'] as String? ?? 'عضو'),
                    trailing: IconButton(onPressed: () => _stopSpeaker(item['userId'] as String),
                      icon: const Icon(Icons.mic_off), tooltip: 'سحب الميكروفون'),
                  );
                }),
              ],
              const SizedBox(height: 20),
              if (_pinnedMessages.isNotEmpty) ...[
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.push_pin),
                    title: const Text('رسالة مثبتة في البث'),
                    subtitle: Text((_pinnedMessages.first as Map<String, dynamic>)['message']?['content'] as String? ?? ''),
                  ),
                ),
              ],
              const Text('دردشة البث', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
              const SizedBox(height: 8),
              Card(
                child: SizedBox(
                  height: 220,
                  child: _chatMessages.isEmpty
                    ? const Center(child: Text('لا توجد رسائل في المحادثة بعد.'))
                    : ListView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: _chatMessages.length > 12 ? 12 : _chatMessages.length,
                        itemBuilder: (context, index) {
                          final message = _chatMessages[_chatMessages.length - ( _chatMessages.length > 12 ? 12 : _chatMessages.length) + index] as Map<String, dynamic>;
                          final sender = message['sender'] as Map<String, dynamic>? ?? {};
                          final messageId = message['id'] as String;
                          final pinned = _pinnedMessages.any((raw) =>
                            (raw as Map<String, dynamic>)['messageId'] == messageId);
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text('${sender['displayName'] ?? 'عضو'}: ${message['content'] ?? ''}'),
                            trailing: _isOwner ? IconButton(
                              tooltip: pinned ? 'إزالة التثبيت' : 'تثبيت في نافذة البث',
                              icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined),
                              onPressed: () async {
                                try {
                                  if (pinned) {
                                    await _api.unpinMessage(widget.session.token, widget.conversationId, messageId);
                                  } else {
                                    await _api.pinMessage(widget.session.token, widget.conversationId, messageId);
                                  }
                                  await _load(silent: true);
                                } on auth.ApiException catch (e) {
                                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
                                }
                              },
                            ) : null,
                          );
                        },
                      ),
                ),
              ),
              Row(children: [
                Expanded(child: TextField(
                  controller: _chatController,
                  minLines: 1, maxLines: 3,
                  decoration: const InputDecoration(hintText: 'اكتب رسالة للمجموعة...', border: OutlineInputBorder()),
                  onSubmitted: (_) => _sendChatMessage(),
                )),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sendingChat ? null : _sendChatMessage,
                  icon: _sendingChat
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send),
                ),
              ]),
            ]),
    );
  }
}


class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key, required this.session});
  final AuthSession session;
  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final AuthService _api = AuthService();
  List<dynamic> _users = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final users = await _api.blockedUsers(widget.session.token);
      if (mounted) setState(() { _users = users; _loading = false; });
    } on auth.ApiException catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _unblock(Map<String, dynamic> user) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء الحظر'),
        content: Text('هل تريد إلغاء حظر ${user['displayName'] ?? 'هذا العضو'}؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إلغاء الحظر')),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      await _api.unblockUser(widget.session.token, user['userId'] as String);
      if (mounted) {
        setState(() => _users.removeWhere((item) => item['userId'] == user['userId']));
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إلغاء الحظر.')));
      }
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الحسابات المحظورة')),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : _users.isEmpty
        ? const Center(child: Text('لا توجد حسابات محظورة.'))
        : RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: _users.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final user = Map<String, dynamic>.from(_users[index] as Map);
                return ListTile(
                  leading: CircleAvatar(child: Text(user['profileEmoji'] as String? ?? '🙂')),
                  title: Text(user['displayName'] as String? ?? 'عضو'),
                  subtitle: Text('المعرف: ${user['publicId'] ?? '---'}'),
                  trailing: TextButton(onPressed: () => _unblock(user), child: const Text('إلغاء الحظر')),
                );
              },
            ),
          ),
  );
}

class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key, required this.session, required this.onAccountDeleted});
  final AuthSession session;
  final VoidCallback onAccountDeleted;
  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final AuthService _api = AuthService();
  final _name = TextEditingController();
  final _currentPassword = TextEditingController();
  final _question = TextEditingController();
  final _answer = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _name.dispose();
    _currentPassword.dispose(); _question.dispose(); _answer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await _api.myProfile(widget.session.token);
      final user = data['user'] as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _name.text = user['displayName']?.toString() ?? '';
        _question.text = user['securityQuestion']?.toString() ?? '';
        _loading = false;
      });
    } on auth.ApiException catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _saveProfile() async {
    if (_name.text.trim().isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      await _api.updateMyProfile(widget.session.token, displayName: _name.text.trim());
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم حفظ الملف الشخصي.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePassword() async {
    final current = TextEditingController();
    final next = TextEditingController();
    final confirm = TextEditingController();
    try {
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('تغيير كلمة المرور'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: current, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
          const SizedBox(height: 10),
          TextField(controller: next, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة')),
          const SizedBox(height: 10),
          TextField(controller: confirm, obscureText: true, decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تغيير')),
        ],
      ));
      if (accepted != true || !mounted) return;
      if (next.text.length < 10 || next.text != confirm.text) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تأكد من تطابق كلمتي المرور وأن تكون الجديدة 10 أحرف على الأقل.')));
        return;
      }
      await _api.changePassword(token: widget.session.token, currentPassword: current.text, newPassword: next.text);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تغيير كلمة المرور بنجاح.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      current.dispose(); next.dispose(); confirm.dispose();
    }
  }

  Future<void> _deleteAccount() async {
    final password = TextEditingController();
    try {
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('حذف الحساب نهائياً'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('سيتم تعطيل حسابك نهائياً وإزالة بياناته الشخصية. ستبقى رسائلك واستطلاعاتك السابقة في المحادثات باسم «حساب محذوف». لا يمكن التراجع عن العملية.'),
          const SizedBox(height: 10),
          TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'كلمة المرور الحالية')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error), child: const Text('حذف الحساب')),
        ],
      ));
      if (accepted != true || password.text.isEmpty) return;
      await _api.deleteMyAccount(token: widget.session.token, password: password.text);
      if (mounted) {
        widget.onAccountDeleted();
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      password.dispose();
    }
  }

  Future<void> _saveSecurity() async {
    if (_currentPassword.text.isEmpty || _question.text.trim().length < 5 || _answer.text.trim().length < 2 || _saving) return;
    setState(() => _saving = true);
    try {
      await _api.updateSecurityQuestion(token: widget.session.token, currentPassword: _currentPassword.text, question: _question.text.trim(), answer: _answer.text.trim());
      _currentPassword.clear(); _answer.clear();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم تحديث سؤال الأمان وإجابته بأمان.')));
    } on auth.ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إعدادات الحساب')),
    body: _loading
      ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(18), children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('تغيير اسمي المعروض',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    decoration: const InputDecoration(labelText: 'الاسم المعروض الجديد'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _saving ? null : _saveProfile,
                    child: const Text('حفظ الاسم المعروض'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.password),
              title: const Text('تغيير كلمة السر'),
              subtitle: const Text('تحديث كلمة مرور حسابك بعد التحقق من الحالية.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _changePassword,
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('تغيير السؤال السري مع الإجابة',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _currentPassword,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'كلمة السر الحالية'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _question,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'السؤال السري الجديد'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _answer,
                    obscureText: true,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'الإجابة السرية الجديدة'),
                  ),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: _saving ? null : _saveSecurity,
                    child: const Text('حفظ السؤال والإجابة'),
                  ),
                ],
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
              title: Text('حذف حسابي', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              subtitle: const Text('حذف الحساب بعد تأكيد كلمة السر.'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _deleteAccount,
            ),
          ),
        ]),
  );
}
