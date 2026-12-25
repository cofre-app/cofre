import 'dart:async';

import 'package:flutter/services.dart';

/// Copies text and clears the clipboard after [clearAfter], but only if the
/// clipboard still holds what we put there (so we never wipe something the
/// user copied from elsewhere in the meantime).
class SecureClipboard {
  SecureClipboard({this.clearAfter = const Duration(seconds: 12)});

  Duration clearAfter;
  Timer? _timer;
  String? _copied;

  Future<void> copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    _copied = text;
    _timer?.cancel();
    _timer = Timer(clearAfter, clearNow);
  }

  Future<void> clearNow() async {
    _timer?.cancel();
    _timer = null;
    final ours = _copied;
    _copied = null;
    if (ours == null) return;
    final current = await Clipboard.getData(Clipboard.kTextPlain);
    if (current?.text == ours) {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  }

  void dispose() => _timer?.cancel();
}
