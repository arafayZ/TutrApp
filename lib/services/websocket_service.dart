// lib/services/websocket_service.dart
import 'dart:convert';
import 'package:stomp_dart_client/stomp_dart_client.dart';
import '../config/api_config.dart';
import '../models/chat_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WebSocketService {
  static WebSocketService? _instance;
  static WebSocketService get instance {
    _instance ??= WebSocketService._();
    return _instance!;
  }

  WebSocketService._();

  StompClient? _client;
  bool _isConnected = false;
  int _currentUserId = 0;
  final List<Function(Message)> _messageListeners = [];
  final List<Function(Map<String, dynamic>)> _deliveryReceiptListeners = [];
  final List<Function(Map<String, dynamic>)> _readReceiptListeners = [];
  bool _isConnecting = false;

  bool get isConnected => _isConnected;
  int get currentUserId => _currentUserId;


  Future<void> connect(int userId) async {
    if (_isConnected && _currentUserId == userId) return;
    if (_isConnecting && _currentUserId == userId) return;

    _currentUserId = userId;
    _disconnect();
    _isConnecting = true;

    try {
      // 👇 Fetch JWT from shared prefs (key must match your AuthService)
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('auth_token');

      if (token == null || token.isEmpty) {
        print('❌ No JWT in prefs — cannot connect STOMP with auth');
        _isConnecting = false;
        return;
      }

      final url = ApiConfig.wsUrl;
      print('🔌 WebSocket connecting to: $url for user: $userId');
      print('🔑 STOMP token: ${token.substring(0, token.length > 20 ? 20 : token.length)}...');

      final headers = {
        'Authorization': 'Bearer $token',
      };

      _client = StompClient(
        config: StompConfig(
          url: url,
          stompConnectHeaders: headers,          // 👈 STOMP CONNECT headers
          webSocketConnectHeaders: headers,      // 👈 also for raw WS handshake
          connectionTimeout: const Duration(seconds: 10),
          onConnect: (frame) {
            _isConnected = true;
            _isConnecting = false;
            print('✅ WebSocket connected successfully for user: $userId');
            _subscribeToUserQueue(userId);
          },
          onDisconnect: (frame) {
            print('🔌 WebSocket disconnected');
            _isConnected = false;
            _isConnecting = false;

            // 👇 Auto-reconnect after 5 seconds
            Future.delayed(const Duration(seconds: 5), () {
              if (!_isConnected && !_isConnecting) {
                print('🔄 Auto-reconnecting after disconnect...');
                connect(_currentUserId);
              }
            });
          },
          onWebSocketError: (error) {
            print('🔌 WebSocket error: $error');
            _isConnected = false;
            _isConnecting = false;
            Future.delayed(const Duration(seconds: 5), () {
              if (!_isConnected && !_isConnecting) {
                print('🔌 Attempting to reconnect...');
                connect(_currentUserId);
              }
            });
          },
          heartbeatOutgoing: const Duration(seconds: 5),
          heartbeatIncoming: const Duration(seconds: 5),
        ),
      );

      _client!.activate();

      Future.delayed(const Duration(seconds: 10), () {
        if (!_isConnected) {
          _isConnecting = false;
          print('❌ WebSocket connection timeout');
        }
      });

    } catch (e) {
      print('❌ WebSocket connection failed: $e');
      _isConnected = false;
      _isConnecting = false;
      Future.delayed(const Duration(seconds: 5), () {
        if (!_isConnected && !_isConnecting) {
          print('🔌 Attempting to reconnect...');
          connect(_currentUserId);
        }
      });
    }
  }

  void _subscribeToUserQueue(int userId) {
    if (_client == null || !_isConnected) return;

    // Messages
    _client!.subscribe(
      destination: '/user/$userId/queue/messages',
      callback: (frame) {
        try {
          if (frame.body == null) return;
          final data = json.decode(frame.body!);
          final messageObj = Message.fromJson(data);
          messageObj.isOwn = messageObj.senderId == _currentUserId;
          _notifyListeners(messageObj);
        } catch (e) {
          print('Error parsing message: $e');
        }
      },
    );

    // Delivery receipts
    _client!.subscribe(
      destination: '/user/$userId/queue/delivery-receipts',
      callback: (frame) {
        try {
          if (frame.body == null) return;
          final data = json.decode(frame.body!) as Map<String, dynamic>;
          _notifyDeliveryReceiptListeners(data);
        } catch (e) {
          print('Error parsing delivery receipt: $e');
        }
      },
    );

    // Read receipts
    _client!.subscribe(
      destination: '/user/$userId/queue/read-receipts',
      callback: (frame) {
        try {
          if (frame.body == null) return;
          final data = json.decode(frame.body!) as Map<String, dynamic>;
          _notifyReadReceiptListeners(data);
        } catch (e) {
          print('Error parsing read receipt: $e');
        }
      },
    );

    print('📡 Subscribed to messages + delivery-receipts + read-receipts');
  }

  void addDeliveryReceiptListener(Function(Map<String, dynamic>) listener) {
    if (!_deliveryReceiptListeners.contains(listener)) _deliveryReceiptListeners.add(listener);
  }
  void removeDeliveryReceiptListener(Function(Map<String, dynamic>) listener) {
    _deliveryReceiptListeners.remove(listener);
  }
  void _notifyDeliveryReceiptListeners(Map<String, dynamic> data) {
    for (var l in _deliveryReceiptListeners) {
      try { l(data); } catch (e) { print('Delivery receipt listener error: $e'); }
    }
  }

  void addReadReceiptListener(Function(Map<String, dynamic>) listener) {
    if (!_readReceiptListeners.contains(listener)) _readReceiptListeners.add(listener);
  }
  void removeReadReceiptListener(Function(Map<String, dynamic>) listener) {
    _readReceiptListeners.remove(listener);
  }
  void _notifyReadReceiptListeners(Map<String, dynamic> data) {
    for (var l in _readReceiptListeners) {
      try { l(data); } catch (e) { print('Read receipt listener error: $e'); }
    }
  }

  void sendMessage(Message message) {
    if (_client == null || !_isConnected) {
      print('⚠️ WebSocket not connected, message will be sent via API only');
      return;
    }

    try {
      final payload = json.encode({
        'chatRoomId': message.chatRoomId,
        'senderId': message.senderId,
        'recipientId': message.recipientId,
        'content': message.content,
      });

      _client!.send(
        destination: '/app/chat/send',
        body: payload,
      );
      print('📤 WebSocket message sent');
    } catch (e) {
      // 👇 Catch StompBadStateException so it doesn't crash the UI
      print('⚠️ Failed to send WS echo: $e');
    }
  }

  void addListener(Function(Message) listener) {
    if (!_messageListeners.contains(listener)) {
      _messageListeners.add(listener);
    }
  }

  void removeListener(Function(Message) listener) {
    _messageListeners.remove(listener);
  }

  void _notifyListeners(Message message) {
    for (var listener in _messageListeners) {
      listener(message);
    }
  }

  void disconnect() {
    _disconnect();
    _messageListeners.clear();
    _deliveryReceiptListeners.clear();
    _readReceiptListeners.clear();
    _currentUserId = 0;
    print('🔌 WebSocket disconnected + listeners cleared (logout)');
  }

  void _disconnect() {
    _isConnecting = false;
    if (_client != null) {
      try {
        _client!.deactivate();
      } catch (e) {
        print('Error disconnecting: $e');
      }
      _client = null;
    }
    _isConnected = false;
    print('🔌 WebSocket disconnected');
  }
}