import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class ChatNotifications {
  ChatNotifications._();
  static final ChatNotifications instance = ChatNotifications._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  final Set<String> _seenIds = {};
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _plugin.initialize(const InitializationSettings(android: androidInit, iOS: iosInit));
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {
      // Ignore initialization errors in headless / unit test environments.
    }
  }

  Future<void> notifyIncoming({
    required String dedupeKey,
    required String title,
    required String body,
  }) async {
    if (!_ready || !_seenIds.add(dedupeKey)) return;
    if (_seenIds.length > 500) {
      _seenIds.clear();
      _seenIds.add(dedupeKey);
    }
    try {
      await _plugin.show(
        dedupeKey.hashCode & 0x7FFFFFFF,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'noemt_chat_messages',
            'Chat Messages',
            channelDescription: 'Incoming Telegram and WhatsApp bridge messages',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (_) {}
  }
}
