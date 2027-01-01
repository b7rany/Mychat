import 'dart:convert';
import 'dart:io';
import 'package:http_parser/http_parser.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class AuthSession {
  const AuthSession({
    required this.token,
    required this.userId,
    required this.username,
    required this.displayName,
    required this.role,
    required this.mustChangePassword,
    this.publicId,
  });

  final String token;
  final String userId;
  final String username;
  final String displayName;
  final String role;
  final bool mustChangePassword;
  final String? publicId;

  bool get isAdmin => role == 'ADMIN';

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>? ?? {};
    return AuthSession(
      token: json['token'] as String,
      userId: user['id'] as String,
      username: user['username'] as String? ?? '',
      displayName: user['displayName'] as String? ?? '',
      role: user['role'] as String? ?? 'MEMBER',
      publicId: user['publicId'] as String?,
      mustChangePassword: json['mustChangePassword'] as bool? ?? false,
    );
  }
}

class AuthService {
  AuthService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://mychat-8aig.onrender.com',
  );

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

  Future<bool> checkServer() async {
    try {
      final response = await _client.get(_uri('/health'))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return false;
      final data = jsonDecode(response.body);
      return data is Map<String, dynamic> && data['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    late http.Response response;
    try {
      response = await _client
          .post(
            _uri(path),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم. تحقق من الإنترنت أو عنوان الخادم.');
    }
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      throw ApiException('استجابة غير مفهومة من الخادم.', statusCode: response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
    }
    return data;
  }

  String _messageFor(String? code) {
    switch (code) {
      case 'PUBLIC_ID_TAKEN':
        return 'هذا المعرف مستخدم بالفعل. اختر معرفاً آخر.';
      case 'INVALID_CREDENTIALS':
        return 'المعرف أو كلمة المرور غير صحيحة.';
      case 'RECOVERY_VERIFICATION_FAILED':
        return 'إجابة سؤال الأمان غير صحيحة.';
      case 'RECOVERY_NOT_AVAILABLE':
        return 'لا تتوفر طريقة استعادة لهذا الحساب.';
      case 'ACCOUNT_HISTORY_POLICY_REQUIRED':
        return 'لا يمكن حذف الحساب حالياً لأن له رسائل أو استطلاعات أو مجموعات. نحتاج تحديد مصير هذه البيانات أولاً.';
      case 'CURRENT_PASSWORD_INCORRECT':
        return 'كلمة المرور الحالية غير صحيحة.';
      case 'ADMIN_ONLY':
        return 'هذه الصفحة مخصصة لمدير التطبيق.';
      case 'AUDIO_MESSAGES_DISABLED_GLOBALLY':
      case 'AUDIO_MESSAGES_DISABLED':
        return 'الرسائل الصوتية معطلة من مدير التطبيق أو مدير المجموعة.';
      case 'PRIVATE_GROUP_NOT_FOUND':
        return 'المجموعة الخاصة غير موجودة أو لم تعد متاحة.';
      case 'JOIN_REQUEST_PENDING':
        return 'طلب الانضمام قيد المراجعة بالفعل.';
      case 'JOIN_REQUEST_NOT_FOUND':
        return 'طلب الانضمام غير موجود أو تمت معالجته.';
      case 'PTT_DISABLED': return 'ميزة اضغط وتحدث معطلة حالياً.';
      case 'PTT_BUSY': return 'الميكروفون مشغول حالياً، انتظر دورك.';
      case 'PTT_MUTED': return 'تم كتمك من استخدام ميزة اضغط وتحدث في هذه المجموعة.';
      case 'PTT_TEMPORARILY_BLOCKED': return 'تم منعك مؤقتاً من طلب الميكروفون في هذه المجموعة.';
      case 'PTT_REQUEST_NOT_FOUND': return 'طلب التحدث غير موجود أو تمت معالجته.';
      case 'INVITE_NOT_FOUND':
        return 'رابط الدعوة غير صالح أو تم إلغاؤه.';
      case 'GROUP_NOT_FOUND':
        return 'المجموعة غير موجودة.';
      case 'PUBLIC_GROUP_NOT_FOUND':
        return 'المجموعة العامة غير موجودة أو لم تعد متاحة.';
      case 'USER_NOT_FOUND':
        return 'لم يتم العثور على العضو بهذا المعرف.';
      case 'CANNOT_MESSAGE_SELF':
        return 'لا يمكنك بدء محادثة مع حسابك نفسه.';
      case 'USER_BLOCKED':
        return 'لا يمكن التواصل مع هذا العضو بسبب وجود حظر شخصي بينكما.';
      case 'ANNOUNCEMENT_OWNER_ONLY':
        return 'الإعلان الصوتي متاح لمدير المجموعة فقط، ويجب أن يكون الملف صوتياً.';
      case 'CANNOT_BLOCK_SELF':
        return 'لا يمكنك حظر حسابك نفسه.';
      case 'WRITING_RESTRICTED':
        return 'تم تقييد إرسال الرسائل لهذا الحساب من إدارة التطبيق.';
      case 'ACCOUNT_DISABLED':
        return 'تم تعطيل هذا الحساب. تواصل مع إدارة التطبيق.';
      case 'CANNOT_REPORT_SELF':
        return 'لا يمكنك الإبلاغ عن حسابك نفسه.';
      case 'TICKET_CLOSED':
        return 'تم إغلاق طلب الدعم ولا يمكن إضافة رد جديد.';
      case 'TICKET_NOT_FOUND':
        return 'طلب الدعم غير موجود.';
      case 'CANNOT_MODERATE_SELF':
        return 'لا يمكنك تطبيق إجراء إداري على حسابك نفسه.';
      case 'NOT_A_MEMBER':
        return 'لم تعد عضواً في هذه المحادثة.';
      case 'GROUP_MODERATOR_ONLY':
        return 'إضافة الأعضاء متاحة لمدير المجموعة والمشرفين فقط.';
      case 'MEMBER_MUTED':
        return 'تم تقييد إرسال الرسائل في هذه المجموعة.';
      case 'OWNER_CANNOT_LEAVE':
        return 'يجب تعيين مدير آخر للمجموعة قبل المغادرة.';
      case 'ALREADY_MEMBER':
        return 'هذا العضو موجود في المجموعة بالفعل.';
      case 'GROUP_OWNER_ONLY':
        return 'هذه الصلاحية متاحة لمدير المجموعة فقط.';
      case 'MEMBER_NOT_FOUND':
        return 'لم يتم العثور على العضو في المجموعة.';
      case 'MODERATOR_NOT_FOUND':
        return 'لم يتم العثور على المشرف.';
      case 'CANNOT_REMOVE_MODERATOR':
        return 'لا يمكن للمشرف إزالة مشرف آخر.';
      case 'PIN_PERMISSION_REQUIRED':
        return 'ليس لديك صلاحية تثبيت الرسائل.';
      case 'MESSAGE_NOT_FOUND':
        return 'الرسالة غير موجودة أو لا يمكنك الوصول إليها.';
      case 'POLL_CREATOR_OWNER_ONLY':
        return 'إنشاء الاستطلاع متاح لمدير المجموعة فقط.';
      case 'INVALID_POLL':
        return 'تحقق من سؤال الاستطلاع والخيارات (من خيارين إلى 8 خيارات).';
      case 'POLL_ALREADY_VOTED':
        return 'لقد صوّت في هذا الاستطلاع مسبقاً.';
      case 'POLL_NOT_FOUND':
        return 'الاستطلاع غير موجود أو لا يمكنك الوصول إليه.';
      case 'INVALID_POLL_OPTION':
        return 'الخيار المحدد غير صالح.';
      case 'FILE_TOO_LARGE':
        return 'حجم الملف يتجاوز الحد المسموح به (50 ميجابايت).';
      case 'INVALID_FILE':
        return 'نوع الملف غير مدعوم أو تعذر قراءته.';
      case 'MEDIA_NOT_FOUND':
        return 'الملف غير موجود أو لا يمكنك الوصول إليه.';
      case 'INVALID_INPUT':
        return 'تحقق من البيانات المدخلة.';
      default:
        return 'تعذر إكمال الطلب. حاول مرة أخرى.';
    }
  }

  Future<AuthSession> login(String username, String password) async {
    final data = await _post('/api/auth/login', {
      'username': username.trim(),
      'password': password,
    });
    return AuthSession.fromJson(data);
  }

  Future<void> register({
    required String publicId,
    required String displayName,
    required String password,
    required String securityQuestion,
    required String securityAnswer,
  }) async {
    await _post('/api/auth/register', {
      'publicId': publicId,
      'displayName': displayName,
      'password': password,
      'securityQuestion': securityQuestion,
      'securityAnswer': securityAnswer,
    });
  }

  Future<String> recoveryQuestion(String identifier) async {
    final data = await _post('/api/auth/recovery-question', {'identifier': identifier});
    return data['securityQuestion'] as String;
  }

  Future<void> recover({
    required String identifier,
    required String securityAnswer,
    required String newPassword,
  }) async {
    await _post('/api/auth/recover', {
      'identifier': identifier,
      'securityAnswer': securityAnswer,
      'newPassword': newPassword,
    });
  }

  Future<Map<String, dynamic>> myProfile(String token) async =>
      _authorizedGet('/api/me', token);

  Future<void> updateMyPublicId(String token, String publicId) async {
    await _authorizedPatch('/api/me/public-id', token, {'publicId': publicId});
  }

  Future<Map<String, dynamic>> updateMyProfile(String token, {String? displayName, String? profileEmoji, String? bio}) async =>
      _authorizedPatch('/api/me/profile', token, {
        if (displayName != null) 'displayName': displayName,
        if (profileEmoji != null) 'profileEmoji': profileEmoji,
        if (bio != null) 'bio': bio,
      });

  Future<void> updateSecurityQuestion({required String token, required String currentPassword, required String question, required String answer}) async {
    await _authorizedPatch('/api/me/security-question', token, {
      'currentPassword': currentPassword,
      'securityQuestion': question,
      'securityAnswer': answer,
    });
  }

  Future<void> deleteMyAccount({required String token, required String password}) async {
    await _authorizedPost('/api/me/delete', token, {'password': password});
  }

  Map<String, dynamic> _decodeAuthorizedResponse(http.Response response) {
    Map<String, dynamic> data;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) throw const FormatException();
      data = decoded;
    } catch (_) {
      throw ApiException('استجابة غير مفهومة من الخادم.', statusCode: response.statusCode);
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
    }
    return data;
  }

  Future<void> changePassword({
    required String token,
    required String currentPassword,
    required String newPassword,
  }) async {
    final request = http.Request('POST', _uri('/api/auth/change-password'))
      ..headers.addAll({
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      })
      ..body = jsonEncode({
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      });
    try {
      final streamed = await _client.send(request).timeout(const Duration(seconds: 20));
      final response = await http.Response.fromStream(streamed);
      _decodeAuthorizedResponse(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
  }

  Future<Map<String, dynamic>> _authorizedGet(String path, String token) async {
    try {
      final response = await _client.get(
        _uri(path),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 20));
      return _decodeAuthorizedResponse(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
  }

  Future<Map<String, dynamic>> _authorizedPost(String path, String token, Map<String, dynamic> body) async {
    try {
      final response = await _client.post(
        _uri(path),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 20));
      return _decodeAuthorizedResponse(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
  }

  Future<Map<String, dynamic>> enterGeneralRoom(String token) async =>
      _authorizedPost('/api/rooms/general/enter', token, {});

  Future<Map<String, dynamic>> adminEnterRoom(String token, String conversationId) async =>
      _authorizedPost('/api/admin/conversations/$conversationId/enter', token, {});

  Future<List<dynamic>> conversations(String token) async =>
      (await _authorizedGet('/api/conversations', token))['conversations'] as List<dynamic>;

  Future<String> openPrivateConversation(String token, String publicId) async =>
      (await _authorizedPost('/api/conversations/private', token, {'publicId': publicId}))['conversationId'] as String;

  Future<String> createGroup(String token, String title, String description, {bool isPublic = false}) async =>
      ((await _authorizedPost('/api/conversations/groups', token,
        {'title': title, 'description': description, 'isPublic': isPublic}))['conversation'] as Map<String, dynamic>)['id'] as String;

  Future<List<dynamic>> publicGroups(String token) async =>
      (await _authorizedGet('/api/groups/public', token))['groups'] as List<dynamic>;

  Future<void> joinPublicGroup(String token, String groupId) async {
    await _authorizedPost('/api/groups/$groupId/join', token, {});
  }

  Future<List<dynamic>> messages(String token, String conversationId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/messages', token))['messages'] as List<dynamic>;

  Future<void> sendMessage(String token, String conversationId, String content) async {
    await _authorizedPost('/api/conversations/$conversationId/messages', token, {'content': content});
  }

  Future<void> markMessagesRead(String token, String conversationId, List<String> messageIds) async {
    if (messageIds.isEmpty) return;
    await _authorizedPost('/api/conversations/$conversationId/read', token, {'messageIds': messageIds});
  }

  Future<void> addGroupMember(String token, String conversationId, String publicId) async {
    await _authorizedPost('/api/conversations/$conversationId/members', token, {'publicId': publicId});
  }

  Future<Map<String, dynamic>> audioSettings(String token, String conversationId) async =>
      _authorizedGet('/api/conversations/$conversationId/audio-settings', token);

  Future<void> setGroupAudioEnabled(String token, String conversationId, bool enabled) async {
    await _authorizedPatch('/api/conversations/$conversationId/audio-settings', token, {'enabled': enabled});
  }

  Future<Map<String, dynamic>> rtcIceServers(String token) async =>
      _authorizedGet('/api/rtc/ice-servers', token);

  Future<void> registerPushToken(String token, String pushToken, {String platform = 'ANDROID'}) async {
    await _authorizedPost('/api/push-tokens', token, {'token': pushToken, 'platform': platform});
  }

  Future<void> removePushToken(String token, String pushToken) async {
    await _authorizedDelete('/api/push-tokens', token, body: {'token': pushToken});
  }

  Future<void> setAdminMediaFeatures(String token, {bool? imagesEnabled, bool? videosEnabled, bool? filesEnabled}) async {
    await _authorizedPatch('/api/admin/media-features', token, {
      if (imagesEnabled != null) 'imagesEnabled': imagesEnabled,
      if (videosEnabled != null) 'videosEnabled': videosEnabled,
      if (filesEnabled != null) 'filesEnabled': filesEnabled,
    });
  }

  Future<Map<String, dynamic>> mediaSettings(String token, String groupId) async =>
      _authorizedGet('/api/conversations/$groupId/media-settings', token);

  Future<Map<String, dynamic>> updateMediaSettings(String token, String groupId, {bool? imagesEnabled, bool? videosEnabled, bool? filesEnabled}) async =>
      _authorizedPatch('/api/conversations/$groupId/media-settings', token, {
        if (imagesEnabled != null) 'imagesEnabled': imagesEnabled,
        if (videosEnabled != null) 'videosEnabled': videosEnabled,
        if (filesEnabled != null) 'filesEnabled': filesEnabled,
      });

  Future<Map<String, dynamic>> adminFeatures(String token) async =>
      _authorizedGet('/api/features', token);

  Future<void> setAdminAudioEnabled(String token, bool enabled) async {
    await _authorizedPatch('/api/admin/features', token, {'audioMessagesEnabled': enabled});
  }

  Future<void> setAdminCallFeatures(String token, {bool? voiceCallsEnabled, bool? videoCallsEnabled}) async {
    await _authorizedPatch('/api/admin/calls', token, {
      if (voiceCallsEnabled != null) 'voiceCallsEnabled': voiceCallsEnabled,
      if (videoCallsEnabled != null) 'videoCallsEnabled': videoCallsEnabled,
    });
  }

  Future<void> setAdminBroadcastFeatures(String token, {bool? liveBroadcastEnabled, bool? screenSharingEnabled}) async {
    await _authorizedPatch('/api/admin/broadcast', token, {
      if (liveBroadcastEnabled != null) 'liveBroadcastEnabled': liveBroadcastEnabled,
      if (screenSharingEnabled != null) 'screenSharingEnabled': screenSharingEnabled,
    });
  }

  Future<Map<String, dynamic>> broadcastState(String token, String groupId) async =>
      _authorizedGet('/api/conversations/$groupId/broadcast', token);

  Future<Map<String, dynamic>> updateBroadcastSettings(String token, String groupId, {
    bool? enabled, bool? screenSharingEnabled, bool? allowRequests,
  }) async => _authorizedPatch('/api/conversations/$groupId/broadcast/settings', token, {
    if (enabled != null) 'enabled': enabled,
    if (screenSharingEnabled != null) 'screenSharingEnabled': screenSharingEnabled,
    if (allowRequests != null) 'allowRequests': allowRequests,
  });

  Future<Map<String, dynamic>> startBroadcast(String token, String groupId) async =>
      _authorizedPost('/api/conversations/$groupId/broadcast/start', token, {});

  Future<void> endBroadcast(String token, String groupId) async {
    await _authorizedPost('/api/conversations/$groupId/broadcast/end', token, {});
  }

  Future<Map<String, dynamic>> requestBroadcastSpeaker(String token, String groupId) async =>
      _authorizedPost('/api/conversations/$groupId/broadcast/request', token, {});

  Future<Map<String, dynamic>> decideBroadcastSpeaker(String token, String groupId, String requestId, String decision) async =>
      _authorizedPatch('/api/conversations/$groupId/broadcast/requests/$requestId', token, {'decision': decision});

  Future<void> stopBroadcastSpeaker(String token, String groupId, String userId) async {
    await _authorizedPost('/api/conversations/$groupId/broadcast/stop-speaker', token, {'userId': userId});
  }

  Future<void> stopBroadcastScreenShare(String token, String groupId) async {
    await _authorizedPost('/api/conversations/$groupId/broadcast/stop-screen', token, {});
  }



  Future<Map<String, dynamic>> groupSettings(String token, String groupId) async =>
      _authorizedGet('/api/conversations/$groupId/group-settings', token);

  Future<Map<String, dynamic>> updateGroupSettings(String token, String groupId, {
    bool? memberEventsEnabled, bool? welcomeEnabled, String? welcomeText,
  }) async => _authorizedPatch('/api/conversations/$groupId/group-settings', token, {
    if (memberEventsEnabled != null) 'memberEventsEnabled': memberEventsEnabled,
    if (welcomeEnabled != null) 'welcomeEnabled': welcomeEnabled,
    if (welcomeText != null) 'welcomeText': welcomeText,
  });

  Future<Map<String, dynamic>> pttState(String token, String groupId) async =>
      _authorizedGet('/api/conversations/$groupId/ptt', token);

  Future<Map<String, dynamic>> updatePttSettings(String token, String groupId,
      {bool? enabled, String? mode, int? durationSeconds}) async =>
      _authorizedPatch('/api/conversations/$groupId/ptt/settings', token, {
        if (enabled != null) 'enabled': enabled,
        if (mode != null) 'mode': mode,
        if (durationSeconds != null) 'durationSeconds': durationSeconds,
      });

  Future<Map<String, dynamic>> requestPtt(String token, String groupId) async =>
      _authorizedPost('/api/conversations/$groupId/ptt/request', token, {});

  Future<void> cancelPttRequest(String token, String groupId) async =>
      _authorizedDelete('/api/conversations/$groupId/ptt/request', token);

  Future<Map<String, dynamic>> decidePttRequest(String token, String groupId,
      String requestId, String decision) async =>
      _authorizedPatch('/api/conversations/$groupId/ptt/requests/$requestId', token, {'decision': decision});

  Future<void> stopPttSpeaker(String token, String groupId, String userId) async =>
      _authorizedPost('/api/conversations/$groupId/ptt/stop-speaker', token, {'userId': userId});

  Future<void> setPttDirectAccess(String token, String groupId, String userId, bool allowed) async =>
      _authorizedPatch('/api/conversations/$groupId/ptt/direct-access', token, {'userId': userId, 'allowed': allowed});

  Future<Map<String, dynamic>> setPttMemberControls(String token, String groupId, String userId,
      {bool? muted, int? blockMinutes, bool unblock = false}) async =>
      _authorizedPatch('/api/conversations/$groupId/ptt/member-controls', token, {
        'userId': userId,
        if (muted != null) 'muted': muted,
        if (blockMinutes != null) 'blockMinutes': blockMinutes,
        if (unblock) 'unblock': true,
      });

  Future<void> setAdminPttEnabled(String token, bool enabled) async =>
      _authorizedPatch('/api/admin/ptt', token, {'enabled': enabled});

  Future<Map<String, dynamic>> groupInvite(String token, String groupId) async =>
      _authorizedGet('/api/conversations/$groupId/invite', token);

  Future<Map<String, dynamic>> createGroupInvite(String token, String groupId) async =>
      _authorizedPost('/api/conversations/$groupId/invite', token, {});

  Future<void> revokeGroupInvite(String token, String groupId) async =>
      _authorizedDelete('/api/conversations/$groupId/invite', token);

  Future<Map<String, dynamic>> joinByInvite(String token, String inviteCode) async =>
      _authorizedPost('/api/invites/$inviteCode/join', token, {});

  Future<void> requestPrivateGroupJoin(String token, String groupId) async {
    await _authorizedPost('/api/groups/$groupId/request', token, {});
  }

  Future<List<dynamic>> groupJoinRequests(String token, String conversationId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/join-requests', token))['requests'] as List<dynamic>;

  Future<void> decideGroupJoinRequest(String token, String conversationId, String requestId, bool approve) async {
    await _authorizedPatch('/api/conversations/$conversationId/join-requests/$requestId', token,
      {'decision': approve ? 'APPROVE' : 'REJECT'});
  }

  Future<Map<String, dynamic>> conversationUserProfile(String token, String conversationId, String userId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/users/$userId/profile', token))['user'] as Map<String, dynamic>;

  Future<Map<String, dynamic>> submitUserReport({
    required String token,
    required String targetUserId,
    required String reason,
    String? conversationId,
    String? messageId,
    String details = '',
  }) async => _authorizedPost('/api/reports', token, {
    'targetUserId': targetUserId,
    'reason': reason,
    if (conversationId != null) 'conversationId': conversationId,
    if (messageId != null) 'messageId': messageId,
    'details': details,
  });

  Future<List<dynamic>> blockedUsers(String token) async =>
      (await _authorizedGet('/api/users/blocked', token))['users'] as List<dynamic>;

  Future<Map<String, dynamic>> userBlockStatus(String token, String userId) async =>
      _authorizedGet('/api/users/$userId/block-status', token);

  Future<void> blockUser(String token, String userId) async {
    await _authorizedPost('/api/users/$userId/block', token, {});
  }

  Future<void> unblockUser(String token, String userId) async {
    await _authorizedDelete('/api/users/$userId/block', token);
  }

  Future<List<dynamic>> groupMembers(String token, String conversationId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/members', token))['members'] as List<dynamic>;

  Future<void> setMemberRole(String token, String conversationId, String userId, String role) async {
    await _authorizedPatch('/api/conversations/$conversationId/members/$userId/role', token, {'role': role});
  }

  Future<void> setPinPermission(String token, String conversationId, String userId, bool canPin) async {
    await _authorizedPatch('/api/conversations/$conversationId/members/$userId/pin-permission', token, {'canPin': canPin});
  }

  Future<void> removeGroupMember(String token, String conversationId, String userId) async {
    await _authorizedDelete('/api/conversations/$conversationId/members/$userId', token);
  }

  Future<List<dynamic>> polls(String token, String conversationId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/polls', token))['polls'] as List<dynamic>;

  Future<void> createPoll(String token, String conversationId, String question, List<String> options) async {
    await _authorizedPost('/api/conversations/$conversationId/polls', token,
      {'question': question, 'options': options});
  }

  Future<void> votePoll(String token, String conversationId, String pollId, String optionId) async {
    await _authorizedPost('/api/conversations/$conversationId/polls/$pollId/vote', token,
      {'optionId': optionId});
  }

  Future<List<dynamic>> pinnedMessages(String token, String conversationId) async =>
      (await _authorizedGet('/api/conversations/$conversationId/pins', token))['pins'] as List<dynamic>;

  Future<void> pinMessage(String token, String conversationId, String messageId) async {
    await _authorizedPost('/api/conversations/$conversationId/messages/$messageId/pin', token, {});
  }

  Future<void> unpinMessage(String token, String conversationId, String messageId) async {
    await _authorizedDelete('/api/conversations/$conversationId/messages/$messageId/pin', token);
  }

  Future<Map<String, dynamic>> deleteModeratedMessage(String token, String conversationId, String messageId) async {
    return _authorizedDelete('/api/conversations/$conversationId/messages/$messageId', token);
  }

  Future<Map<String, dynamic>> _authorizedPatch(String path, String token, Map<String, dynamic> body) async {
    try {
      final response = await _client.patch(
        _uri(path),
        headers: {'Content-Type': 'application/json', 'Authorization': 'Bearer $token'},
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 20));
      return _decodeAuthorizedResponse(response);
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
  }

  Future<Map<String, dynamic>> _authorizedDelete(String path, String token, {Map<String, dynamic>? body}) async {
    late http.Response response;
    try {
      response = await _client.delete(
        _uri(path),
        headers: {
          'Authorization': 'Bearer $token',
          if (body != null) 'Content-Type': 'application/json',
        },
        body: body == null ? null : jsonEncode(body),
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
    Map<String, dynamic> data = {};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) data = decoded;
      } catch (_) {
        if (response.statusCode >= 200 && response.statusCode < 300) {
          throw ApiException('استجابة الخادم غير مفهومة.', statusCode: response.statusCode);
        }
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
    }
    return data;
  }

  Future<Map<String, dynamic>> uploadAttachment(
    String token, String conversationId, PlatformFile file, {String caption = ''}) async {
    if (file.path == null) throw ApiException('تعذر الوصول إلى الملف المحدد.');
    final request = http.MultipartRequest('POST', _uri('/api/conversations/$conversationId/attachments'));
    request.headers['Authorization'] = 'Bearer $token';
    request.fields['caption'] = caption;
    request.files.add(await http.MultipartFile.fromPath('file', file.path!, filename: file.name));
    try {
      final streamed = await request.send().timeout(const Duration(minutes: 3));
      final response = await http.Response.fromStream(streamed);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
      }
      return data['message'] as Map<String, dynamic>;
    } on ApiException { rethrow; } catch (_) {
      throw ApiException('تعذر رفع الملف. تحقق من الاتصال وحاول مجدداً.');
    }
  }

  Future<Map<String, dynamic>> uploadAudio(String token, String conversationId, String filePath, {bool announcement = false}) async {
    if (!await File(filePath).exists()) throw ApiException('تعذر العثور على التسجيل الصوتي.');
    final request = http.MultipartRequest('POST', _uri('/api/conversations/$conversationId/attachments'));
    request.headers['Authorization'] = 'Bearer $token';
    if (announcement) request.fields['announcement'] = 'true';
    request.files.add(await http.MultipartFile.fromPath(
      'file', filePath, filename: filePath.split('/').last,
      contentType: MediaType('audio', 'mp4'),
    ));
    try {
      final streamed = await request.send().timeout(const Duration(minutes: 3));
      final response = await http.Response.fromStream(streamed);
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
      }
      return data['message'] as Map<String, dynamic>;
    } on ApiException { rethrow; } catch (_) {
      throw ApiException('تعذر إرسال الرسالة الصوتية. تحقق من الاتصال وحاول مجدداً.');
    }
  }

  Future<List<int>> downloadAttachment(String token, String conversationId, String filename) async {
    try {
      final response = await _client.get(
        _uri('/api/conversations/$conversationId/media/${Uri.encodeComponent(filename)}'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(minutes: 3));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Map<String, dynamic> data = {};
        try { data = jsonDecode(response.body) as Map<String, dynamic>; } catch (_) {}
        throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
      }
      return response.bodyBytes;
    } on ApiException { rethrow; } catch (_) { throw ApiException('تعذر تنزيل الملف.'); }
  }

  String mediaUrl(String conversationId, String filename) =>
      '$baseUrl/api/conversations/$conversationId/media/${Uri.encodeComponent(filename)}';

  Future<void> leaveConversation(String token, String conversationId) async {
    await _authorizedPost('/api/conversations/$conversationId/leave', token, {});
  }

  Future<List<dynamic>> mentionNotifications(String token) async =>
      (await _authorizedGet('/api/notifications/mentions', token))['mentions'] as List<dynamic>;

  Future<void> markMentionNotificationRead(String token, String id) async {
    await _authorizedPatch('/api/notifications/mentions/$id/read', token, {});
  }

  Future<List<dynamic>> announcements(String token) async =>
      (await _authorizedGet('/api/announcements', token))['announcements'] as List<dynamic>;

  Future<void> createAdminAnnouncement(
    String token,
    String title,
    String body, {
    String audience = 'ALL',
    List<String> conversationIds = const [],
    List<String> recipientUserIds = const [],
  }) async {
    await _authorizedPost('/api/admin/announcements', token, {
      'title': title,
      'body': body,
      'audience': audience,
      'conversationIds': conversationIds,
      'recipientUserIds': recipientUserIds,
    });
  }

  Future<List<dynamic>> adminAnnouncements(String token) async =>
      (await _authorizedGet('/api/admin/announcements', token))['announcements'] as List<dynamic>;

  Future<void> deleteAdminAnnouncement(String token, String id) async {
    await _authorizedDelete('/api/admin/announcements/$id', token);
  }

  Future<List<dynamic>> supportTickets(String token) async =>
      (await _authorizedGet('/api/support/tickets', token))['tickets'] as List<dynamic>;

  Future<List<dynamic>> supportMessages(String token, String ticketId) async =>
      (await _authorizedGet('/api/support/tickets/$ticketId/messages', token))['messages'] as List<dynamic>;

  Future<void> createSupportTicket(String token, String subject, String message) async {
    await _authorizedPost('/api/support/tickets', token, {'subject': subject, 'message': message});
  }

  Future<void> sendSupportMessage(String token, String ticketId, String content) async {
    await _authorizedPost('/api/support/tickets/$ticketId/messages', token, {'content': content});
  }

  Future<List<dynamic>> adminSupportTickets(String token) async =>
      (await _authorizedGet('/api/admin/support/tickets', token))['tickets'] as List<dynamic>;

  Future<List<dynamic>> adminSupportMessages(String token, String ticketId) async =>
      supportMessages(token, ticketId);

  Future<void> adminReplySupport(String token, String ticketId, String content) async {
    await sendSupportMessage(token, ticketId, content);
  }

  Future<void> setAdminSupportTicketStatus(String token, String ticketId, String status) async {
    await _authorizedPatch('/api/admin/support/tickets/$ticketId', token, {'status': status});
  }

  Future<List<dynamic>> adminUsers(String token, {String? query}) async {
    final suffix = query == null || query.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(query)}';
    return (await _authorizedGet('/api/admin/users$suffix', token))['users'] as List<dynamic>;
  }

  Future<List<dynamic>> adminGroupMembers(String token, String groupId) async =>
      (await _authorizedGet('/api/admin/groups/$groupId/members', token))['members'] as List<dynamic>;

  Future<void> adminSetGroupMemberRole(String token, String groupId, String userId, String role) async {
    await _authorizedPatch('/api/admin/groups/$groupId/members/$userId/role', token, {'role': role});
  }

  Future<String> adminCreateGroup(String token, String title, String description, {bool isPublic = true}) async {
    final result = await _authorizedPost('/api/admin/groups', token, {
      'title': title, 'description': description, 'isPublic': isPublic,
    });
    return (result['group'] as Map<String, dynamic>)['id'] as String;
  }

  Future<void> adminRemoveGroupMember(String token, String groupId, String userId) async {
    await _authorizedDelete('/api/admin/groups/$groupId/members/$userId', token);
  }

  Future<List<dynamic>> adminGroups(String token) async =>
      (await _authorizedGet('/api/admin/groups', token))['groups'] as List<dynamic>;

  Future<void> adminUpdateGroup(String token, String id, Map<String, dynamic> changes) async {
    await _authorizedPatch('/api/admin/groups/$id', token, changes);
  }

  Future<void> adminDeleteGroup(String token, String id) async {
    await _authorizedDelete('/api/admin/groups/$id', token);
  }

  Future<String> adminResetUserPassword(String token, String userId) async {
    final result = await _authorizedPost('/api/admin/users/$userId/reset-password', token, {});
    return result['temporaryPassword'] as String;
  }

  Future<void> adminResetSecurityAnswer(String token, String userId, {required String question, required String answer}) async {
    await _authorizedPatch('/api/admin/users/$userId/security-answer', token, {
      'question': question, 'answer': answer,
    });
  }

  Future<void> adminDeleteUser(String token, String userId) async {
    await _authorizedDelete('/api/admin/users/$userId', token);
  }

  Future<List<dynamic>> adminUserActions(String token, String userId) async =>
      (await _authorizedGet('/api/admin/users/$userId/actions', token))['actions'] as List<dynamic>;

  Future<void> adminModerateUser(String token, String userId, String action, {String note = ''}) async {
    await _authorizedPatch('/api/admin/users/$userId/action', token, {'action': action, 'note': note});
  }

  Future<List<dynamic>> adminReports(String token, {String? status}) async {
    final query = status == null ? '' : '?status=${Uri.encodeQueryComponent(status)}';
    return (await _authorizedGet('/api/admin/reports$query', token))['reports'] as List<dynamic>;
  }

  Future<void> updateAdminReportStatus(String token, String reportId, String status) async {
    await _authorizedPatch('/api/admin/reports/$reportId', token, {'status': status});
  }

  Future<Map<String, dynamic>> appVersion(String token, int versionCode) async =>
      _authorizedGet('/api/app/version?versionCode=$versionCode', token);

  Future<void> setAdminAppVersion(String token, {
    required String versionName,
    required int versionCode,
    required String downloadUrl,
    required String changelog,
    required bool forceUpdate,
  }) async {
    await _authorizedPatch('/api/admin/app-version', token, {
      'versionName': versionName, 'versionCode': versionCode,
      'downloadUrl': downloadUrl, 'changelog': changelog, 'forceUpdate': forceUpdate,
    });
  }

  Future<Map<String, dynamic>> adminRetention(String token) async =>
      _authorizedGet('/api/admin/retention', token);

  Future<void> setAdminRetentionDays(String token, int days) async {
    await _authorizedPatch('/api/admin/retention', token, {'days': days});
  }

  Future<void> setMessageRetentionExemption(String token, String messageId, bool exempt) async {
    await _authorizedPatch('/api/admin/messages/$messageId/retention-exemption', token, {'exempt': exempt});
  }

  Future<int> deleteAllRetentionExemptMessages(String token) async =>
      (await _authorizedDelete('/api/admin/retention-exempt-messages', token, body: {'confirm': true}))['deleted'] as int;

  Future<List<dynamic>> adminBackups(String token) async =>
      (await _authorizedGet('/api/admin/backups', token))['backups'] as List<dynamic>;

  Future<Map<String, dynamic>> createAdminBackup(String token) async =>
      (await _authorizedPost('/api/admin/backups', token, {}))['backup'] as Map<String, dynamic>;

  Future<void> restoreAdminBackup(String token, String filename) async {
    await _authorizedPost('/api/admin/backups/${Uri.encodeComponent(filename)}/restore', token, {'confirm': true});
  }

  Future<Map<String, dynamic>> adminHealth(String token) async =>
      _authorizedGet('/api/admin/health', token);

  Future<List<dynamic>> adminCalls(String token) async =>
      (await _authorizedGet('/api/admin/calls', token))['calls'] as List<dynamic>;

  Future<List<dynamic>> adminMessages(String token, {String period = 'all'}) async =>
      (await _authorizedGet('/api/admin/messages?period=${Uri.encodeQueryComponent(period)}', token))['messages'] as List<dynamic>;

  Future<List<dynamic>> adminBroadcasts(String token, {String period = 'all'}) async =>
      (await _authorizedGet('/api/admin/broadcasts?period=${Uri.encodeQueryComponent(period)}', token))['broadcasts'] as List<dynamic>;

  Future<Map<String, dynamic>> adminOverview(String token) async {
    late http.Response response;
    try {
      response = await _client.get(
        _uri('/api/admin/overview'),
        headers: {'Authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
    }
    return data;
  }
}
