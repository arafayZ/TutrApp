// lib/services/inbox_refresh_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'notification_service.dart';

class InboxRefreshService {
  static final InboxRefreshService _instance = InboxRefreshService._internal();
  factory InboxRefreshService() => _instance;
  InboxRefreshService._internal();

  final _controller = StreamController<bool>.broadcast();
  Stream<bool> get onRefreshInbox => _controller.stream;

  bool isOnInbox = false;

  void notifyRefresh() {
    isOnInbox = true;
    NotificationService.isUserOnInbox = true;
    _controller.add(true);
  }

  void notifyLeaveInbox() {
    isOnInbox = false;
    NotificationService.isUserOnInbox = false;
  }

  void dispose() {
    _controller.close();
  }
}