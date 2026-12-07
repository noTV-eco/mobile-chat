import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/io.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/chat_auth.dart';
import '../models/chat_models.dart';

enum WsConnectionState { disconnected, connecting, connected, reconnecting }

typedef WsChannelFactory = WebSocketChannel Function(
  Uri uri,
  Map<String, dynamic> headers,
);

/// Manages the live `/ws` WebSocket connection to `chat.noemt.dev`
/// with authenticated Cookie + Origin headers and exponential backoff reconnect.
class ChatWsService {
  ChatWsService({
    required this.auth,
    this.wsOrigin = kChatWsOrigin,
    WsChannelFactory? channelFactory,
  }) : _channelFactory =
           channelFactory ??
           ((uri, headers) =>
               IOWebSocketChannel.connect(uri, headers: headers));

  final ChatAuthClient auth;
  final String wsOrigin;
  final WsChannelFactory _channelFactory;

  final _eventsCtrl = StreamController<ChatWsEvent>.broadcast();
  final _stateCtrl = StreamController<WsConnectionState>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription? _sub;
  Timer? _reconnectTimer;
  bool _running = false;
  bool _disposed = false;
  int _attempt = 0;
  WsConnectionState _state = WsConnectionState.disconnected;

  Stream<ChatWsEvent> get events => _eventsCtrl.stream;
  Stream<WsConnectionState> get connectionState => _stateCtrl.stream;
  WsConnectionState get currentState => _state;

  /// Pure helper for computing exponential backoff duration (1s -> 2s -> 4s ... capped at 30s).
  static Duration backoffForAttempt(int attempt) {
    final clamped = attempt.clamp(0, 10);
    final seconds = min(30, 1 << clamped);
    return Duration(seconds: seconds);
  }

  void _setState(WsConnectionState next) {
    if (_state == next || _disposed) return;
    _state = next;
    _stateCtrl.add(next);
  }

  void start() {
    if (_running || _disposed) return;
    _running = true;
    _attempt = 0;
    _connect();
  }

  void stop() {
    _running = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _sub?.cancel();
    _sub = null;
    _channel?.sink.close();
    _channel = null;
    _setState(WsConnectionState.disconnected);
  }

  /// Reconnects right away (e.g. when the app returns to the foreground).
  void reconnectNow() {
    if (!_running || _disposed) return;
    if (_state == WsConnectionState.connected) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _attempt = 0;
    _connect();
  }

  void _connect() {
    if (!_running || _disposed) return;
    _sub?.cancel();
    _sub = null;
    _setState(
      _attempt == 0
          ? WsConnectionState.connecting
          : WsConnectionState.reconnecting,
    );

    final uri = Uri.parse('$wsOrigin/ws');
    final headers = <String, dynamic>{...auth.authHeaders()};

    final WebSocketChannel channel;
    try {
      channel = _channelFactory(uri, headers);
    } catch (_) {
      _scheduleReconnect();
      return;
    }
    _channel = channel;

    // Only a finished handshake counts as connected (the server rejects bad sessions/origins
    // during the upgrade).
    channel.ready.then(
      (_) {
        if (!identical(_channel, channel) || !_running || _disposed) return;
        _attempt = 0;
        _setState(WsConnectionState.connected);
      },
      onError: (_) {
        if (identical(_channel, channel)) _scheduleReconnect();
      },
    );

    _sub = channel.stream.listen(
      (raw) {
        if (raw is! String) return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            final ev = ChatWsEvent.tryParse(decoded);
            if (ev != null && !_disposed) {
              _eventsCtrl.add(ev);
            }
          }
        } catch (_) {}
      },
      onError: (_) {
        if (identical(_channel, channel)) _scheduleReconnect();
      },
      onDone: () {
        if (identical(_channel, channel)) _scheduleReconnect();
      },
      cancelOnError: true,
    );
  }

  void _scheduleReconnect() {
    if (!_running || _disposed) return;
    _sub?.cancel();
    _sub = null;
    try {
      _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _setState(WsConnectionState.reconnecting);
    final delay = backoffForAttempt(_attempt);
    _attempt += 1;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, _connect);
  }

  void dispose() {
    _disposed = true;
    stop();
    _eventsCtrl.close();
    _stateCtrl.close();
  }
}
