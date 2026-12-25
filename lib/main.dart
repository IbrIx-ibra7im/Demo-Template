import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'services/notification_service.dart';
import 'services/update_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const IbrixApp());
  // Initialize local storage services after the first frame so startup is instant.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(UpdateService.initialize());
    unawaited(NotificationService.initialize());
  });
}
