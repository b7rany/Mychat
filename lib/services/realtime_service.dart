import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'auth_service.dart';

class ConversationRealtimeService {
  IO.Socket? _socket;
  String? _conversationId;

  void connect({
    required String token,
    required String conversationId,
    required void Function(Map<String, dynamic>) onMessage,
    required void Function(Map<String, dynamic>) onTyping,
    void Function(Map<String, dynamic>)? onRead,
    void Function(Map<String, dynamic>)? onMention,
    void Function(Map<String, dynamic>)? onPresence,
    void Function(Map<String, dynamic>)? onIncomingCall,
    void Function(Map<String, dynamic>)? onBroadcastStarted,
    void Function(Map<String, dynamic>)? onBroadcastEnded,
    void Function(Map<String, dynamic>)? onSupportMessage,
    void Function(Map<String, dynamic>)? onReport,
    void Function(Map<String, dynamic>)? onMessageDeleted,
  }) {
    dispose();
    _conversationId = conversationId;
    final socket = IO.io(
      AuthService.baseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .build(),
    );
    _socket = socket;
    socket.onConnect((_) => socket.emit('conversation:join', conversationId));
    socket.on('message:new', (dynamic raw) {
      if (raw is Map) onMessage(Map<String, dynamic>.from(raw));
    });
    if (onMessageDeleted != null) {
      socket.on('message:deleted', (dynamic raw) {
        if (raw is Map) onMessageDeleted(Map<String, dynamic>.from(raw));
      });
    }
    socket.on('typing:update', (dynamic raw) {
      if (raw is Map) onTyping(Map<String, dynamic>.from(raw));
    });
    if (onRead != null) {
      socket.on('messages:read', (dynamic raw) {
        if (raw is Map) onRead(Map<String, dynamic>.from(raw));
      });
    }
    if (onMention != null) {
      socket.on('mention:new', (dynamic raw) {
        if (raw is Map) onMention(Map<String, dynamic>.from(raw));
      });
    }
    if (onSupportMessage != null) {
      socket.on('support:message', (dynamic raw) {
        if (raw is Map) onSupportMessage(Map<String, dynamic>.from(raw));
      });
    }
    if (onReport != null) {
      socket.on('report:new', (dynamic raw) {
        if (raw is Map) onReport(Map<String, dynamic>.from(raw));
      });
    }
    if (onPresence != null) {
      socket.on('presence:changed', (dynamic raw) {
        if (raw is Map) onPresence(Map<String, dynamic>.from(raw));
      });
      socket.on('presence:snapshot', (dynamic raw) {
        if (raw is Map) onPresence(Map<String, dynamic>.from(raw));
      });
    }
    if (onIncomingCall != null) {
      socket.on('rtc:incoming-call', (dynamic raw) {
        if (raw is Map) onIncomingCall(Map<String, dynamic>.from(raw));
      });
    }
    if (onBroadcastStarted != null) {
      socket.on('broadcast:started', (dynamic raw) {
        if (raw is Map) onBroadcastStarted(Map<String, dynamic>.from(raw));
      });
    }
    if (onBroadcastEnded != null) {
      socket.on('broadcast:ended', (dynamic raw) {
        if (raw is Map) onBroadcastEnded(Map<String, dynamic>.from(raw));
      });
    }
    socket.connect();
  }

  void setTyping(bool typing) {
    final socket = _socket;
    final conversationId = _conversationId;
    if (socket == null || !socket.connected || conversationId == null) return;
    socket.emit(typing ? 'typing:start' : 'typing:stop', conversationId);
  }

  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    _conversationId = null;
  }
}


class AnnouncementRealtimeService {
  IO.Socket? _socket;

  void connect({
    required String token,
    void Function(Map<String, dynamic>)? onAnnouncement,
    void Function(Map<String, dynamic>)? onMention,
    void Function(Map<String, dynamic>)? onSupportMessage,
    void Function(Map<String, dynamic>)? onReport,
    void Function(Map<String, dynamic>)? onConversationRefresh,
  }) {
    dispose();
    final socket = IO.io(
      AuthService.baseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .disableAutoConnect()
          .build(),
    );
    _socket = socket;
    if (onAnnouncement != null) {
      socket.on('announcement:new', (dynamic raw) {
        if (raw is Map) onAnnouncement(Map<String, dynamic>.from(raw));
      });
    }
    if (onMention != null) {
      socket.on('mention:new', (dynamic raw) {
        if (raw is Map) onMention(Map<String, dynamic>.from(raw));
      });
    }
    if (onConversationRefresh != null) {
      socket.on('conversation:refresh', (dynamic raw) {
        if (raw is Map) onConversationRefresh(Map<String, dynamic>.from(raw));
      });
    }
    socket.connect();
  }

  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}
