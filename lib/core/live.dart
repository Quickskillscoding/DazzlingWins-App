import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api.dart';
import 'app_state.dart';

/// Live signals from the website's database (the same Supabase Realtime broadcasts the website
/// listens to): `wallet-changed`, `request-changed` and `site-changed`. A signal carries no
/// amounts; it only says "something changed, refetch". Screens listen to [events].
///
/// Minimal Phoenix (Realtime v1) client on dart:io WebSocket: join each topic, heartbeat every
/// 25s, reconnect with backoff. The socket URL and topics come from GET /api/app/realtime.
class LiveSignals {
  LiveSignals._();
  static final LiveSignals instance = LiveSignals._();

  final _events = StreamController<String>.broadcast();

  /// 'wallet-changed' | 'request-changed' | 'site-changed'
  Stream<String> get events => _events.stream;

  WebSocket? _socket;
  Timer? _fallback;
  LiveStamps? _stamps;
  bool _checking = false;
  Timer? _heartbeat;
  Timer? _retry;
  int _ref = 0;
  int _attempt = 0;
  bool _running = false;

  /// Start after sign-in (idempotent).
  Future<void> start() async {
    if (_running) return;
    _running = true;
    // While the socket is down (e.g. a network that blocks supabase.co), check the change
    // counters at /api/live every 2 seconds instead.
    _fallback?.cancel();
    _fallback = Timer.periodic(const Duration(seconds: 2), (_) => _checkStamps());
    await _connect();
  }

  /// Stop on sign-out.
  void stop() {
    _running = false;
    _fallback?.cancel();
    _stamps = null;
    _retry?.cancel();
    _heartbeat?.cancel();
    _socket?.close();
    _socket = null;
  }

  Future<void> _connect() async {
    if (!_running) return;
    try {
      final cfg = await ApiClient.instance.get('/api/app/realtime');
      final url = strOf(cfg['socketUrl']);
      final topics = (cfg['topics'] is List ? (cfg['topics'] as List).whereType<String>().toList() : <String>[]);
      if (url.isEmpty || topics.isEmpty) throw StateError('no live config');

      final socket = await WebSocket.connect(url).timeout(const Duration(seconds: 15));
      if (!_running) {
        await socket.close();
        return;
      }
      _socket = socket;
      _attempt = 0;
      for (final topic in topics) {
        _send('realtime:$topic', 'phx_join', {
          'config': {
            'broadcast': {'self': false, 'ack': false},
            'presence': {'key': ''},
            'private': false,
          },
        });
      }
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) => _send('phoenix', 'heartbeat', const {}));
      socket.listen(_onMessage, onDone: _scheduleRetry, onError: (_) => _scheduleRetry(), cancelOnError: true);
      // Anything missed while disconnected: refetch once.
      _emit('wallet-changed');
    } catch (_) {
      _scheduleRetry();
    }
  }

  void _send(String topic, String event, Map<String, dynamic> payload) {
    try {
      _socket?.add(jsonEncode({'topic': topic, 'event': event, 'payload': payload, 'ref': '${++_ref}'}));
    } catch (_) {
      // The socket is closing; the retry reconnects.
    }
  }

  void _onMessage(dynamic raw) {
    try {
      final msg = jsonDecode(raw as String);
      if (msg is! Map || msg['event'] != 'broadcast') return;
      final payload = msg['payload'];
      final event = payload is Map ? strOf(payload['event']) : '';
      if (event == 'wallet-changed' || event == 'request-changed' || event == 'site-changed') _emit(event);
    } catch (_) {
      // Ignore anything that is not a broadcast.
    }
  }

  void _emit(String event) {
    if (event != 'site-changed') unawaited(AppState.instance.refreshWallet().catchError((_) {}));
    _events.add(event);
  }

  Future<void> _checkStamps() async {
    if (!_running || _socket != null || _checking) return;
    _checking = true;
    try {
      final next = LiveStamps.fromJson(await ApiClient.instance.get('/api/live'));
      for (final event in liveEventsFromStamps(_stamps, next)) {
        _emit(event);
      }
      _stamps = next;
    } catch (_) {
      // Offline: try again on the next tick.
    } finally {
      _checking = false;
    }
  }

  void _scheduleRetry() {
    _heartbeat?.cancel();
    _socket = null;
    if (!_running) return;
    _retry?.cancel();
    final seconds = const [1, 2, 5, 10, 30][_attempt < 4 ? _attempt : 4];
    _attempt++;
    _retry = Timer(Duration(seconds: seconds), _connect);
  }
}

/// The caller's change counters from GET /api/live (same as the website's lib/site-live.ts).
class LiveStamps {
  const LiveStamps({required this.player, required this.site, this.playerEvent});

  factory LiveStamps.fromJson(Map<String, dynamic> j) =>
      LiveStamps(player: numOf(j['player']).toInt(), site: numOf(j['site']).toInt(), playerEvent: j['playerEvent'] as String?);

  final int player;
  final int site;
  final String? playerEvent;
}

/// Which signals a counter change stands for (none on the first read).
List<String> liveEventsFromStamps(LiveStamps? prev, LiveStamps next) {
  if (prev == null) return const [];
  final events = <String>[];
  if (next.player != prev.player) {
    events.add('wallet-changed');
    if (next.playerEvent == 'request-changed') events.add('request-changed');
  }
  if (next.site != prev.site) events.add('site-changed');
  return events;
}
