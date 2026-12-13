// lib/services/offline_message_queue.dart
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/chat_models.dart';

/// Represents a message waiting to be sent (offline).
class QueuedMessage {
  final String localId;          // unique identifier for this queued item
  final int tempId;              // negative ID used in the UI list
  final int chatRoomId;
  final int senderId;
  final int recipientId;
  final String content;
  final String? audioUrl;        // already-uploaded path if any
  final int? audioDuration;
  final String? fileUrl;
  final String? fileName;
  final int? fileSize;
  final String? fileType;
  final int? replyToMessageId;
  final double? latitude;
  final double? longitude;

  QueuedMessage({
    required this.localId,
    required this.tempId,
    required this.chatRoomId,
    required this.senderId,
    required this.recipientId,
    required this.content,
    this.audioUrl,
    this.audioDuration,
    this.fileUrl,
    this.fileName,
    this.fileSize,
    this.fileType,
    this.replyToMessageId,
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toJson() => {
    'localId': localId,
    'tempId': tempId,
    'chatRoomId': chatRoomId,
    'senderId': senderId,
    'recipientId': recipientId,
    'content': content,
    'audioUrl': audioUrl,
    'audioDuration': audioDuration,
    'fileUrl': fileUrl,
    'fileName': fileName,
    'fileSize': fileSize,
    'fileType': fileType,
    'replyToMessageId': replyToMessageId,
    'latitude': latitude,
    'longitude': longitude,
  };

  factory QueuedMessage.fromJson(Map<String, dynamic> json) => QueuedMessage(
    localId: json['localId'],
    tempId: json['tempId'],
    chatRoomId: json['chatRoomId'],
    senderId: json['senderId'],
    recipientId: json['recipientId'],
    content: json['content'],
    audioUrl: json['audioUrl'],
    audioDuration: json['audioDuration'],
    fileUrl: json['fileUrl'],
    fileName: json['fileName'],
    fileSize: json['fileSize'],
    fileType: json['fileType'],
    replyToMessageId: json['replyToMessageId'],
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
  );

  SendMessageRequest toRequest() => SendMessageRequest(
    chatRoomId: chatRoomId,
    senderId: senderId,
    recipientId: recipientId,
    content: content,
    audioUrl: audioUrl,
    audioDuration: audioDuration,
    fileUrl: fileUrl,
    fileName: fileName,
    fileSize: fileSize,
    fileType: fileType,
    replyToMessageId: replyToMessageId,
    latitude: latitude,
    longitude: longitude,
  );
}

class OfflineMessageQueue {
  static const String _prefsKey = 'offline_message_queue_v1';

  static Future<List<QueuedMessage>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    return raw
        .map((s) => QueuedMessage.fromJson(json.decode(s)))
        .toList();
  }

  static Future<void> add(QueuedMessage msg) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    raw.add(json.encode(msg.toJson()));
    await prefs.setStringList(_prefsKey, raw);
    print('📥 Queued offline message: ${msg.localId}');
  }

  static Future<void> remove(String localId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? [];
    raw.removeWhere((s) {
      final m = json.decode(s) as Map<String, dynamic>;
      return m['localId'] == localId;
    });
    await prefs.setStringList(_prefsKey, raw);
    print('🗑️ Removed queued message: $localId');
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefsKey);
  }
}