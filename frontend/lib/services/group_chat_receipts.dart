import 'dart:async';
import 'dart:math';

import 'api_service.dart';

enum ChatReceipt { sent, delivered, read }

class GroupChatReceipts {
  GroupChatReceipts(this._api, this._kind, this._roomId, this._onChanged);

  final ApiService _api;
  final String _kind;
  final String _roomId;
  final void Function() _onChanged;
  Timer? _timer;
  bool _disposed = false;
  bool _syncing = false;
  bool _syncAgain = false;
  int _delivered = 0;
  int _read = 0;
  int _peerDelivered = 0;
  int _peerRead = 0;

  ChatReceipt forMessage(int seq) {
    if (seq <= _peerRead) return ChatReceipt.read;
    if (seq <= _peerDelivered) return ChatReceipt.delivered;
    return ChatReceipt.sent;
  }

  void refresh(int syncedThrough) {
    _delivered = max(_delivered, syncedThrough);
    _schedule();
  }

  void markVisible(int seq) {
    if (seq <= _read) return;
    _read = seq;
    _delivered = max(_delivered, seq);
    _schedule();
  }

  void _schedule() {
    if (_disposed) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _timer ??= Timer(const Duration(milliseconds: 120), _sync);
  }

  Future<void> _sync() async {
    _timer = null;
    _syncing = true;
    try {
      final peers = await _api.syncGroupChatReceipts(
        _kind,
        _roomId,
        delivered: _delivered,
        read: _read,
      );
      if (_disposed) return;
      if (peers.delivered != _peerDelivered || peers.read != _peerRead) {
        _peerDelivered = peers.delivered;
        _peerRead = peers.read;
        _onChanged();
      }
    } catch (_) {
      // The next live signal or history poll retries without interrupting chat.
    } finally {
      _syncing = false;
      if (_syncAgain) {
        _syncAgain = false;
        _schedule();
      }
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
