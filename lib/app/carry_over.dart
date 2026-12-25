import 'dart:io';

import 'package:path/path.dart' as p;

/// Copies settings and backups from the folder the app used under its earlier
/// name. Does nothing if [to] is already in use, and leaves [from] as it is.
/// Never throws: a problem here must not keep the app from starting.
Future<void> carryOverData(Directory from, Directory to) async {
  try {
    if (!await from.exists()) return;
    if (await to.exists() && !await to.list().isEmpty) return;
    await _copy(from, to);
  } on FileSystemException {
    // Start with default settings; the old folder is still there.
  }
}

Future<void> _copy(Directory from, Directory to) async {
  await to.create(recursive: true);
  await for (final item in from.list(followLinks: false)) {
    final target = p.join(to.path, p.basename(item.path));
    if (item is Directory) await _copy(item, Directory(target));
    if (item is File) await item.copy(target);
  }
}
