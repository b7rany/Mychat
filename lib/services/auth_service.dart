import 'dart:convert';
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
    required this.username,
    required this.displayName,
    required this.role,
    required this.mustChangePassword,
    this.publicId,
  });

  final String token;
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
    defaultValue: 'http://10.0.2.2:8080',
  );

  Uri _uri(String path) => Uri.parse('$baseUrl$path');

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
      case 'CURRENT_PASSWORD_INCORRECT':
        return 'كلمة المرور الحالية غير صحيحة.';
      case 'ADMIN_ONLY':
        return 'هذه الصفحة مخصصة لمدير التطبيق.';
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

  Future<String> recoveryQuestion(String publicId) async {
    final data = await _post('/api/auth/recovery-question', {'publicId': publicId});
    return data['securityQuestion'] as String;
  }

  Future<void> recover({
    required String publicId,
    required String securityAnswer,
    required String newPassword,
  }) async {
    await _post('/api/auth/recover', {
      'publicId': publicId,
      'securityAnswer': securityAnswer,
      'newPassword': newPassword,
    });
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
    late http.StreamedResponse streamed;
    try {
      streamed = await _client.send(request).timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ApiException('تعذر الاتصال بالخادم.');
    }
    final response = await http.Response.fromStream(streamed);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      Map<String, dynamic> data = {};
      try { data = jsonDecode(response.body) as Map<String, dynamic>; } catch (_) {}
      throw ApiException(_messageFor(data['error'] as String?), statusCode: response.statusCode);
    }
  }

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
