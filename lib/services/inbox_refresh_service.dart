// lib/services/inbox_refresh_service.dart
import 'dart:async';

import 'package:flutter/foundation.dart';

class InboxRefreshService {
  static final InboxRefreshService _instance = InboxRefreshService._internal();
  factory InboxRefreshService() => _instance;
  InboxRefreshService._internal();

  final _controller = StreamController<bool>.broadcast();
  Stream<bool> get onRefreshInbox => _controller.stream;

  void notifyRefresh() {
    _controller.add(true);
  }

  void dispose() {
    _controller.close();
  }
}