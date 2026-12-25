import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:kdbx/kdbx.dart';

import '../vault/entry_view.dart';
import '../vault/site_match.dart';
import '../vault/vault_repository.dart';
import 'app_settings.dart';

/// Answers the Cofre browser extension (see extension/ and windows/bridge/).
///
/// Each request is one JSON message and gets one JSON reply with a "status".
/// Nothing about the vault is sent to a browser the user hasn't allowed, and a
/// password is only sent for an entry whose website matches the page. The
/// browser can't change the vault: a login it wants saved is only shown to the
/// user, who saves it (or not) in Cofre.
class BrowserLink {
  BrowserLink({
    required this.settings,
    required this.vault,
    required this.askToAllow,
    required this.offerToSave,
    required this.show,
    required this.used,
  });

  final AppSettings settings;

  /// The open vault, or null while locked.
  final OpenedVault? Function() vault;

  /// Asks the user whether to allow this browser. Null means no answer, for
  /// example because the vault was locked meanwhile; it is then asked again.
  final Future<bool?> Function(String browser) askToAllow;

  /// Shows a login typed in the browser so the user can check and save it.
  /// Returns false when Cofre is in the middle of something else.
  final bool Function(BrowserLogin login) offerToSave;

  /// Brings the window to the front.
  final void Function() show;

  /// Called when a login was handed out or offered; counts as using the app.
  final void Function() used;

  static const _maxEntries = 50;
  static const _maxLength = 1000;

  bool _asking = false;
  final _declined = <String>{}; // until the app is restarted

  Future<String> handle(String message) async {
    Map<String, Object?> reply;
    try {
      final request = jsonDecode(message);
      reply = request is Map<String, dynamic> ? _answer(request) : _error;
    } catch (_) {
      reply = _error; // never let details of a failure reach the browser
    }
    return jsonEncode(reply);
  }

  static const _error = {'status': 'error'};

  Map<String, Object?> _answer(Map<String, dynamic> request) {
    final type = request['type'];
    if (type == 'open') {
      show();
      return {'status': 'ok'};
    }
    final token = request['token'];
    if (token is! String || token.length < 32 || token.length > 200) return _error;

    final v = vault();
    if (v == null) return {'status': 'locked'};

    final id = sha256.convert(utf8.encode(token)).toString();
    final browser = settings.browsers.where((b) => b.id == id).firstOrNull;
    if (browser == null) {
      if (_declined.contains(id)) return {'status': 'declined'};
      unawaited(_ask(id, request['browser'] == 'Edge' ? 'Edge' : 'Chrome'));
      return {'status': 'approvalNeeded'};
    }

    final url = request['url'];
    final page = url is String ? Uri.tryParse(url) : null;
    if (page == null) return _error;

    switch (type) {
      case 'find':
        final found = _find(v, page);
        return {
          'status': 'ok',
          'entries': [
            for (final e in found.take(_maxEntries))
              {'id': e.entry.uuid.uuid, 'title': e.title, 'user': e.userName, 'folder': e.folderName},
          ],
        };
      case 'login':
        // Checked again here: the page or the entry may have changed.
        final e = _find(v, page).where((e) => e.entry.uuid.uuid == request['entry']).firstOrNull;
        if (e == null) return _error;
        used();
        return {'status': 'ok', 'user': e.userName, 'password': e.password};
      case 'check':
        // Whether the login typed on the page is one Cofre already has.
        final typed = _typed(request);
        if (typed == null) return _error;
        final (user, password) = typed;
        final same = _find(v, page).any((e) => e.password == password && (user.isEmpty || _sameUser(e.userName, user)));
        return {'status': 'ok', 'saved': same};
      case 'save':
        final typed = _typed(request);
        if (typed == null || page.host.isEmpty || (page.scheme != 'https' && page.scheme != 'http')) return _error;
        KdbxEntry? entry;
        if (request['entry'] != null) {
          // Only an entry that belongs to this site can be updated from it.
          entry = _find(v, page).where((e) => e.entry.uuid.uuid == request['entry']).firstOrNull?.entry;
          if (entry == null) return _error;
        }
        final shown = offerToSave(BrowserLogin(
          browser: browser.name,
          url: page.origin,
          userName: typed.$1,
          password: typed.$2,
          entry: entry,
        ));
        show();
        if (shown) used();
        return {'status': shown ? 'ok' : 'busy'};
      default:
        return _error;
    }
  }

  static bool _sameUser(String a, String b) => a.trim().toLowerCase() == b.trim().toLowerCase();

  /// The user name and password in a request, or null if they can't be real.
  static (String, String)? _typed(Map<String, dynamic> request) {
    final user = request['user'], password = request['password'];
    if (user is! String || password is! String || password.isEmpty) return null;
    if (user.length > _maxLength || password.length > _maxLength) return null;
    // A one-line box can't hold these, and a vault file can't store them all.
    final control = RegExp(r'[\x00-\x1f\x7f]');
    if (control.hasMatch(user) || control.hasMatch(password)) return null;
    return (user.trim(), password);
  }

  Future<void> _ask(String id, String browser) async {
    show();
    if (_asking) return;
    _asking = true;
    try {
      final yes = await askToAllow(browser);
      if (yes == true) await settings.allowBrowser(AllowedBrowser(id, browser, DateTime.now()));
      if (yes == false) _declined.add(id);
    } finally {
      _asking = false;
    }
  }

  List<EntryView> _find(OpenedVault v, Uri page) {
    final bin = v.recycleBin;
    bool inBin(KdbxGroup? g) {
      for (; g != null; g = g.parent) {
        if (bin != null && g.uuid == bin.uuid) return true;
      }
      return false;
    }

    final found = <(int, EntryView)>[];
    for (final entry in v.rootGroup.getAllEntries()) {
      if (inBin(entry.parent)) continue;
      final e = EntryView(entry);
      if (e.password.isEmpty && e.userName.isEmpty) continue;
      var best = matchQuality(e.url, page);
      // Extra addresses, the way other KeePass apps store them.
      for (final f in e.customFields) {
        if (!f.hidden && f.name.startsWith('KP2A_URL')) {
          final q = matchQuality(f.value, page);
          if (q > best) best = q;
        }
      }
      if (best > 0) found.add((best, e));
    }
    found.sort((a, b) {
      final byQuality = b.$1.compareTo(a.$1);
      return byQuality != 0 ? byQuality : a.$2.title.toLowerCase().compareTo(b.$2.title.toLowerCase());
    });
    return [for (final f in found) f.$2];
  }
}

/// A login typed on a web page that the user asked to save.
class BrowserLogin {
  BrowserLogin({
    required this.browser,
    required this.url,
    required this.userName,
    required this.password,
    this.entry,
  });

  final String browser;

  /// The site only ("https://shop.example"), without the rest of the address.
  final String url;
  final String userName;
  final String password;

  /// The entry to update, or null to make a new one.
  final KdbxEntry? entry;

  /// The site's name, without "www.".
  String get site {
    final host = Uri.parse(url).host;
    return host.startsWith('www.') && host.indexOf('.', 4) > 0 ? host.substring(4) : host;
  }
}
