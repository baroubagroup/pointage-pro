import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Client WebSocket léger vers Supabase Realtime (Phoenix Channels) pour
/// rafraîchir instantanément le Cockpit Gérant, les Alertes Anti-Fraude, les
/// Justificatifs et le Personnel dès qu'un événement survient (style WhatsApp).
class ManagerRealtimeService {
  static final ManagerRealtimeService _instance = ManagerRealtimeService._internal();
  factory ManagerRealtimeService() => _instance;
  ManagerRealtimeService._internal();

  WebSocket? _socket;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  Timer? _debounceTimer;
  bool _disposed = false;
  int _backoffSeconds = 2;
  int _refCounter = 1;

  String? _supabaseUrl;
  String? _anonKey;
  String? _orgId;

  final _eventsController = StreamController<String>.broadcast();
  Stream<String> get eventsStream => _eventsController.stream;

  void start({
    required String supabaseUrl,
    required String anonKey,
    required String orgId,
  }) {
    if (orgId.trim().isEmpty || anonKey.trim().isEmpty) return;
    final changed = _supabaseUrl != supabaseUrl || _anonKey != anonKey || _orgId != orgId;
    _supabaseUrl = supabaseUrl.trim();
    _anonKey = anonKey.trim();
    _orgId = orgId.trim();
    _disposed = false;

    if (!changed && _socket != null && _socket!.readyState == WebSocket.open) {
      return;
    }
    _connect();
  }

  Future<void> _connect() async {
    if (_disposed || _supabaseUrl == null || _anonKey == null || _orgId == null) return;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;

    try {
      final base = _supabaseUrl!
          .replaceFirst('https://', 'wss://')
          .replaceFirst('http://', 'ws://')
          .replaceAll(RegExp(r'/+$'), '');
      final wsUrl = '$base/realtime/v1/websocket?apikey=${Uri.encodeQueryComponent(_anonKey!)}&vsn=1.0.0';

      _socket = await WebSocket.connect(wsUrl).timeout(const Duration(seconds: 10));
      _backoffSeconds = 2;

      final topic = 'realtime:watillo_mgr_$_orgId';
      _send({
        'topic': topic,
        'event': 'phx_join',
        'payload': {
          'config': {
            'broadcast': {'self': false},
            'presence': {'key': ''},
            'postgres_changes': [
              {'event': '*', 'schema': 'public', 'table': 'pointage_logs', 'filter': 'org_id=eq.$_orgId'},
              {'event': '*', 'schema': 'public', 'table': 'pointage_audit_logs', 'filter': 'org_id=eq.$_orgId'},
              {'event': '*', 'schema': 'public', 'table': 'pointage_justifications', 'filter': 'org_id=eq.$_orgId'},
              {'event': '*', 'schema': 'public', 'table': 'pointage_employees', 'filter': 'org_id=eq.$_orgId'},
              {'event': 'UPDATE', 'schema': 'public', 'table': 'pointage_organizations', 'filter': 'id=eq.$_orgId'},
            ],
          },
          'access_token': _anonKey,
        },
        'ref': '${_refCounter++}',
      });

      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _send({
          'topic': 'phoenix',
          'event': 'heartbeat',
          'payload': {},
          'ref': '${_refCounter++}',
        });
      });

      _socket!.listen(
        (raw) {
          try {
            final decoded = jsonDecode(raw.toString());
            if (decoded is Map && decoded['event'] == 'postgres_changes') {
              final payload = decoded['payload'];
              final data = payload is Map ? payload['data'] : null;
              final table = (data is Map ? data['table'] : null)?.toString() ?? 'unknown';
              _emitDebounced(table);
            }
          } catch (_) {}
        },
        onDone: _scheduleReconnect,
        onError: (_) => _scheduleReconnect(),
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _emitDebounced(String table) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      if (!_eventsController.isClosed) {
        _eventsController.add(table);
      }
    });
  }

  void _send(Map<String, dynamic> frame) {
    try {
      if (_socket != null && _socket!.readyState == WebSocket.open) {
        _socket!.add(jsonEncode(frame));
      }
    } catch (_) {}
  }

  void _scheduleReconnect() {
    _heartbeatTimer?.cancel();
    if (_disposed) return;
    _reconnectTimer?.cancel();
    final delay = Duration(seconds: _backoffSeconds);
    _backoffSeconds = (_backoffSeconds * 2).clamp(2, 30);
    _reconnectTimer = Timer(delay, _connect);
  }

  Future<void> stop() async {
    _disposed = true;
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _debounceTimer?.cancel();
    try {
      await _socket?.close();
    } catch (_) {}
    _socket = null;
  }
}
