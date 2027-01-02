import 'dart:async';

/// Keeps a live list usable through a connection loss.
///
/// A Supabase `.stream()` reports every lost connection as an error, which
/// empties the `StreamBuilder` showing it, and it ends for good when the reload
/// that follows the reconnection fails. Here the last data stays on screen and
/// the source is opened again, more and more slowly, until it answers.
///
/// Errors that are not connection losses are passed on unchanged, and so is a
/// connection loss met before any data: the screen then has nothing to keep.
Stream<T> keepLiveStream<T>(
  Stream<T> Function() open, {
  required bool Function(Object error) isConnectionError,
  bool Function()? canReopen,
  List<Duration> retryDelays = const [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
    Duration(seconds: 30),
  ],
}) {
  assert(retryDelays.isNotEmpty);
  return _KeepLive<T>(
    open,
    isConnectionError,
    canReopen ?? () => true,
    retryDelays,
  )._controller.stream;
}

class _KeepLive<T> {
  _KeepLive(
    this._open,
    this._isConnectionError,
    this._canReopen,
    this._retryDelays,
  );

  final Stream<T> Function() _open;
  final bool Function(Object error) _isConnectionError;
  final bool Function() _canReopen;
  final List<Duration> _retryDelays;

  late final StreamController<T> _controller = StreamController<T>(
    onListen: _listen,
    onCancel: _cancel,
  );
  StreamSubscription<T>? _subscription;
  Timer? _retryTimer;
  bool _hasData = false;
  bool _connectionLost = false;
  int _attempt = 0;

  void _listen() {
    _connectionLost = false;
    _subscription = _open().listen(
      (data) {
        _hasData = true;
        _connectionLost = false;
        _attempt = 0;
        _controller.add(data);
      },
      onError: (Object error, StackTrace stackTrace) {
        _connectionLost = _isConnectionError(error);
        if (_connectionLost && _hasData) return;
        _controller.addError(error, stackTrace);
      },
      onDone: () {
        _subscription = null;
        if (_connectionLost) {
          _scheduleReopen();
        } else {
          _controller.close();
        }
      },
    );
  }

  void _scheduleReopen() {
    final last = _retryDelays.length - 1;
    final delay = _retryDelays[_attempt < last ? _attempt : last];
    _retryTimer = Timer(delay, () {
      if (!_canReopen()) {
        _scheduleReopen();
        return;
      }
      _attempt += 1;
      _listen();
    });
  }

  Future<void> _cancel() async {
    _retryTimer?.cancel();
    await _subscription?.cancel();
  }
}
