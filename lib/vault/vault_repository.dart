import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:kdbx/kdbx.dart';
import 'package:path/path.dart' as p;

/// Why a vault could not be opened. The screens word each one (see l10n).
enum OpenVaultError { wrongPassword, notFound, notAVault, unsupported }

class OpenVaultException implements Exception {
  OpenVaultException(this.error, [this.detail]);
  final OpenVaultError error;

  /// Technical detail for logs. Never contains secrets.
  final String? detail;

  @override
  String toString() => 'OpenVaultException(${error.name}${detail == null ? '' : ': $detail'})';
}

/// Why a save failed. In every case the vault file on disk is left as it was
/// and the changes stay in the app, so the user can try again.
enum SaveVaultError { fileMissing, passwordChangedElsewhere, unreadableOnDisk, checkFailed, writeFailed }

class SaveVaultException implements Exception {
  SaveVaultException(this.error, [this.detail, this.keptCopyPath]);
  final SaveVaultError error;
  final String? detail;

  /// When the write failed: an encrypted copy that holds the changes.
  final String? keptCopyPath;

  @override
  String toString() => 'SaveVaultException(${error.name}${detail == null ? '' : ': $detail'})';
}

/// Why a new vault could not be created.
enum CreateVaultError { alreadyExists, writeFailed }

class CreateVaultException implements Exception {
  CreateVaultException(this.error, [this.detail]);
  final CreateVaultError error;
  final String? detail;

  @override
  String toString() => 'CreateVaultException(${error.name}${detail == null ? '' : ': $detail'})';
}

class SaveResult {
  SaveResult({required this.mergedChanges, required this.backupPath});

  /// Changes from another device that were combined in before saving.
  final int mergedChanges;

  /// Where the copy of the file as it was before this save was kept.
  final String? backupPath;
}

/// An unlocked vault.
class OpenedVault {
  OpenedVault(this.path, this.file, this._diskHash) : _diskCredentials = file.credentials;

  final String path;
  final KdbxFile file;

  /// Hash of the file as we last read or wrote it, to notice changes made by
  /// another device (through a cloud sync service) since then.
  String _diskHash;

  /// Set when a save failed after the library already counted the changes as
  /// saved, so the app still knows there is something to save.
  bool _saveFailed = false;

  /// Set when a vault setting (history limit, master password) changed. The
  /// library doesn't count those as unsaved changes on its own.
  bool _settingsChanged = false;

  /// The master password the file on disk was last saved with. Differs from
  /// [file]'s own after the password is changed and before that is saved.
  Credentials _diskCredentials;

  /// How many earlier versions of each entry are kept. Null or negative means
  /// no limit.
  int? get historyLimit => file.body.meta.historyMaxItems.get();

  String get name => p.basenameWithoutExtension(path);

  KdbxGroup get rootGroup => file.body.rootGroup;

  KdbxGroup? get recycleBin => file.recycleBin;

  bool get hasUnsavedChanges => file.isDirty || _saveFailed || _settingsChanged;

  /// Files already looked at as possible conflict copies, by path, with the
  /// size and time they had then, so each one is only opened once.
  final _checkedCopies = <String, (int, DateTime)>{};

  /// Clears the decrypted data held in memory as far as the library allows.
  void close() => file.dispose();
}

String _hash(List<int> bytes) => sha256.convert(bytes).toString();

/// Opens and saves KDBX vault files.
class VaultRepository {
  VaultRepository({KdbxFormat? format, this.backupRoot, this.backupsToKeep = 10})
      : _format = format ?? KdbxFormat();

  final KdbxFormat _format;

  /// Folder for backup copies made before each save. No backups when null.
  final Directory? backupRoot;
  final int backupsToKeep;

  Completer<void>? _saving;

  /// Completes when no save is running. Closing a vault in the middle of a
  /// save would lose that save, so locking and quitting wait for this.
  Future<void> whenIdle() async {
    while (_saving != null) {
      await _saving!.future;
    }
  }

  /// Settings for new vaults. Argon2d with 64 MiB takes about half a second
  /// to unlock on a typical PC; KeePass and KeePassXC open it fine.
  static const newVaultKdfMemory = 64 * 1024 * 1024;
  static const newVaultKdfIterations = 2;
  static const newVaultKdfParallelism = 2;
  static const newVaultHistoryItems = 10; // KeePass's default
  static const newVaultHistorySize = 6 * 1024 * 1024; // KeePass's default

  /// Creates a new, empty vault at [path] and returns it unlocked. Never
  /// overwrites an existing file.
  Future<OpenedVault> create(String path, String masterPassword) async {
    if (masterPassword.isEmpty) {
      throw ArgumentError('The master password must not be empty.');
    }
    final target = File(path);
    if (await target.exists()) throw CreateVaultException(CreateVaultError.alreadyExists);

    final credentials = Credentials(ProtectedValue.fromString(masterPassword));
    final kdbx = _format.create(credentials, p.basenameWithoutExtension(path));
    final kdf = kdbx.header.readKdfParameters;
    KdfField.memory.write(kdf, newVaultKdfMemory);
    KdfField.iterations.write(kdf, newVaultKdfIterations);
    KdfField.parallelism.write(kdf, newVaultKdfParallelism);
    kdbx.header.writeKdfParameters(kdf);
    final meta = kdbx.body.meta;
    meta.historyMaxItems.set(newVaultHistoryItems);
    meta.historyMaxSize.set(newVaultHistorySize);

    final bytes = await kdbx.save();
    // Check it opens with the password before writing it anywhere.
    (await _format.read(bytes, credentials)).dispose();

    try {
      await target.create(exclusive: true); // fails if it appeared meanwhile
    } on FileSystemException catch (e) {
      if (await target.exists()) throw CreateVaultException(CreateVaultError.alreadyExists);
      throw CreateVaultException(CreateVaultError.writeFailed, e.osError?.message);
    }
    try {
      await target.writeAsBytes(bytes, flush: true);
    } on FileSystemException catch (e) {
      try {
        await target.delete();
      } catch (_) {}
      throw CreateVaultException(CreateVaultError.writeFailed, e.osError?.message);
    }
    return OpenedVault(path, kdbx, _hash(bytes));
  }

  /// Whether [password] is the vault's current master password.
  bool isMasterPassword(OpenedVault vault, String password) {
    final a = Credentials(ProtectedValue.fromString(password)).getHash();
    final b = vault.file.credentials.getHash();
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Changes how many earlier versions of each entry are kept, and saves.
  /// Entries are trimmed to the new limit the next time each one is changed.
  Future<SaveResult> setHistoryLimit(OpenedVault vault, int limit) {
    final meta = vault.file.body.meta;
    meta.historyMaxItems.set(limit);
    meta.settingsChanged.setToNow();
    vault._settingsChanged = true;
    return save(vault);
  }

  /// Changes the master password and saves. If the save fails, the new
  /// password is still used for the next try; the file on disk keeps the old
  /// one until a save works.
  Future<SaveResult> changeMasterPassword(OpenedVault vault, String newPassword) {
    if (newPassword.isEmpty) {
      throw ArgumentError('The master password must not be empty.');
    }
    vault.file.credentials = Credentials(ProtectedValue.fromString(newPassword));
    vault.file.body.meta.masterKeyChanged.setToNow();
    vault._settingsChanged = true;
    return save(vault);
  }

  Future<OpenedVault> open(String path, String masterPassword) async {
    final file = File(path);
    if (!await file.exists()) {
      throw OpenVaultException(OpenVaultError.notFound);
    }
    final bytes = await file.readAsBytes();
    final credentials = Credentials(ProtectedValue.fromString(masterPassword));
    try {
      final kdbx = await _format.read(bytes, credentials);
      return OpenedVault(path, kdbx, _hash(bytes));
    } on KdbxInvalidKeyException {
      throw OpenVaultException(OpenVaultError.wrongPassword);
    } on KdbxUnsupportedException catch (e) {
      throw OpenVaultException(OpenVaultError.unsupported, e.toString());
    } on KdbxException catch (e) {
      throw OpenVaultException(OpenVaultError.notAVault, e.runtimeType.toString());
    } catch (e) {
      // Anything else while parsing means the bytes aren't a readable vault.
      throw OpenVaultException(OpenVaultError.notAVault, e.runtimeType.toString());
    }
  }

  /// Saves [vault] safely:
  /// 1. If the file changed on disk since we read it (another device synced
  ///    through a cloud sync service), combine those changes in first.
  /// 2. Build the new file in memory and check it opens with the same
  ///    password and holds the same folders and entries.
  /// 3. Keep a backup of the file as it was.
  /// 4. Write to a temporary file next to the vault, then swap it in, so a
  ///    crash mid-write can't leave a half-written vault.
  Future<SaveResult> save(OpenedVault vault) async {
    if (_saving != null) throw StateError('A save is already running.');
    final running = _saving = Completer<void>();
    try {
      return await _save(vault);
    } finally {
      _saving = null;
      running.complete();
    }
  }

  Future<SaveResult> _save(OpenedVault vault) async {
    final target = File(vault.path);
    if (!await target.exists()) {
      throw SaveVaultException(SaveVaultError.fileMissing);
    }
    final Uint8List diskBytes;
    try {
      diskBytes = await target.readAsBytes();
    } on FileSystemException catch (e) {
      throw SaveVaultException(SaveVaultError.writeFailed, e.osError?.message);
    }

    var merged = 0;
    if (_hash(diskBytes) != vault._diskHash) {
      final KdbxFile onDisk;
      try {
        onDisk = await _format.read(diskBytes, vault._diskCredentials);
      } on KdbxInvalidKeyException {
        throw SaveVaultException(SaveVaultError.passwordChangedElsewhere);
      } catch (e) {
        throw SaveVaultException(SaveVaultError.unreadableOnDisk, e.runtimeType.toString());
      }
      try {
        merged = vault.file.merge(onDisk).totalChanges();
      } catch (e) {
        throw SaveVaultException(SaveVaultError.unreadableOnDisk, 'merge: ${e.runtimeType}');
      } finally {
        onDisk.dispose();
      }
    }

    // From here the library treats the changes as saved, so any failure must
    // remember that they are not on disk yet.
    vault._saveFailed = true;
    final bytes = await vault.file.save();

    try {
      final check = await _format.read(bytes, vault.file.credentials);
      final same = _shape(check) == _shape(vault.file);
      check.dispose();
      if (!same) throw SaveVaultException(SaveVaultError.checkFailed, 'shape differs');
    } on SaveVaultException {
      rethrow;
    } catch (e) {
      throw SaveVaultException(SaveVaultError.checkFailed, e.runtimeType.toString());
    }

    final backupPath = await _backup(vault, diskBytes);

    final temp = File('${vault.path}.saving');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(vault.path);
    } on FileSystemException catch (e) {
      try {
        if (await temp.exists()) await temp.delete();
      } catch (_) {}
      // Keep the checked, encrypted copy with the user's changes so they
      // are never lost, even if the app is closed before a retry works.
      final kept = await _keepUnsaved(vault, bytes);
      throw SaveVaultException(SaveVaultError.writeFailed, e.osError?.message, kept);
    }

    vault._diskHash = _hash(bytes);
    vault._diskCredentials = vault.file.credentials;
    vault._saveFailed = false;
    vault._settingsChanged = false;
    return SaveResult(mergedChanges: merged, backupPath: backupPath);
  }

  /// Finds copies of [vault] that a cloud sync service (OneDrive, Google
  /// Drive, Dropbox, iCloud, Nextcloud, Syncthing…) made next to it when two
  /// devices saved at about the same time.
  ///
  /// Services name these copies differently ("Vault-PC.kdbx", "Vault (1).kdbx",
  /// "Vault (Ana's conflicted copy).kdbx", "Vault.sync-conflict-….kdbx"), but
  /// all start with the vault's own name. So rather than knowing every
  /// service's pattern, this looks at the vault files in the same folder whose
  /// name starts with the vault's name, and counts one only if it opens with
  /// the same master password and is the same vault (same root folder id).
  Future<List<String>> findConflictCopies(OpenedVault vault) async {
    final dir = Directory(p.dirname(vault.path));
    final prefix = vault.name.toLowerCase();
    final own = p.normalize(vault.path).toLowerCase();
    final List<File> candidates;
    try {
      candidates = dir
          .listSync()
          .whereType<File>()
          .where((f) {
            final name = p.basename(f.path).toLowerCase();
            return name.endsWith('.kdbx') && name.startsWith(prefix) && p.normalize(f.path).toLowerCase() != own;
          })
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    } on FileSystemException {
      return const [];
    }

    final found = <String>[];
    for (final f in candidates) {
      final FileStat stat;
      try {
        stat = await f.stat();
      } on FileSystemException {
        continue;
      }
      final seen = vault._checkedCopies[f.path];
      if (seen != null && seen.$1 == stat.size && seen.$2 == stat.modified) continue; // not a copy last time
      if (await _isCopyOf(vault, f)) {
        found.add(f.path);
      } else {
        vault._checkedCopies[f.path] = (stat.size, stat.modified);
      }
    }
    return found;
  }

  Future<bool> _isCopyOf(OpenedVault vault, File f) async {
    try {
      final other = await _format.read(await f.readAsBytes(), vault.file.credentials);
      final same = other.body.rootGroup.uuid == vault.rootGroup.uuid;
      other.dispose();
      return same;
    } catch (_) {
      return false; // another person's vault, another password, or not a vault
    }
  }

  /// Combines the conflict copies at [paths] into [vault] and saves. Then
  /// moves each copy out of the synced folder into this app's backups, so the
  /// sync service removes it from your other devices too. If saving fails,
  /// the copies are left where they are.
  Future<SaveResult> combineConflictCopies(OpenedVault vault, List<String> paths) async {
    var merged = 0;
    for (final path in paths) {
      final KdbxFile other;
      try {
        other = await _format.read(await File(path).readAsBytes(), vault.file.credentials);
      } catch (e) {
        throw SaveVaultException(SaveVaultError.unreadableOnDisk, 'conflict copy: ${e.runtimeType}');
      }
      try {
        if (other.body.rootGroup.uuid != vault.rootGroup.uuid) continue;
        merged += vault.file.merge(other).totalChanges();
      } finally {
        other.dispose();
      }
    }
    vault._settingsChanged = true; // save even if the copies held nothing new
    final result = await save(vault);
    for (final path in paths) {
      await _moveAway(vault, path);
    }
    return SaveResult(mergedChanges: result.mergedChanges + merged, backupPath: result.backupPath);
  }

  Future<void> _moveAway(OpenedVault vault, String path) async {
    final file = File(path);
    final root = backupRoot;
    try {
      if (root == null) return; // nowhere to keep it, so leave it alone
      final dir = Directory(p.join(root.path, vault.name, 'conflict copies'));
      await dir.create(recursive: true);
      final target = p.join(dir.path, '${p.basenameWithoutExtension(path)} ${_stamp()}.kdbx');
      try {
        await file.rename(target);
      } on FileSystemException {
        await file.copy(target); // another drive: copy, then remove
        await file.delete();
      }
    } on FileSystemException {
      // Left in place; it will be offered again and combining it is harmless.
    }
  }

  /// Folder and entry ids with each entry's history length: enough to catch a
  /// save that dropped or duplicated something.
  static String _shape(KdbxFile f) {
    final root = f.body.rootGroup;
    final groups = root.getAllGroups().map((g) => g.uuid.uuid).toList()..sort();
    final entries = root.getAllEntries().map((e) => '${e.uuid.uuid}:${e.history.length}').toList()..sort();
    return '${groups.join(',')}|${entries.join(',')}';
  }

  static String _stamp() => DateTime.now().toIso8601String().replaceAll(':', '-').split('.').first;

  Future<String?> _keepUnsaved(OpenedVault vault, Uint8List bytes) async {
    final root = backupRoot;
    if (root == null) return null;
    try {
      final dir = Directory(p.join(root.path, vault.name, 'unsaved'));
      await dir.create(recursive: true);
      final file = File(p.join(dir.path, '${vault.name} ${_stamp()}.kdbx'));
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _backup(OpenedVault vault, Uint8List bytes) async {
    final root = backupRoot;
    if (root == null) return null;
    final dir = Directory(p.join(root.path, vault.name));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, '${vault.name} ${_stamp()}.kdbx'));
    await file.writeAsBytes(bytes, flush: true);

    final all = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.kdbx')).toList()
      ..sort((a, b) => b.path.compareTo(a.path)); // newest first: names sort by time
    for (final old in all.skip(backupsToKeep)) {
      try {
        await old.delete();
      } catch (_) {}
    }
    return file.path;
  }
}
