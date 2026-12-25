/// Decides whether a saved website belongs to the page open in the browser.
///
/// Deliberately strict: a wrong "yes" could hand a password to a fake site.
/// - The page's host must be the saved host or a subdomain of it
///   ("bank.com" covers "login.bank.com", never "bank.com.evil.net").
/// - A leading "www." in the saved address is ignored.
/// - IP addresses and names without a dot must be exactly the same.
/// - If a port was saved, it must be the same.
/// - On an unencrypted http page, only addresses saved as http:// match,
///   except on the local network, where http is normal.
bool siteMatches(String saved, Uri page) => matchQuality(saved, page) > 0;

/// 0: no match, 1: the page is a subdomain, 2: exactly the saved host.
int matchQuality(String saved, Uri page) {
  if (page.scheme != 'https' && page.scheme != 'http') return 0;
  final pageHost = _host(page);
  if (pageHost.isEmpty) return 0;

  var text = saved.trim();
  if (text.isEmpty) return 0;
  final hasScheme = text.contains('://');
  if (!hasScheme) text = 'https://$text';
  final site = Uri.tryParse(text);
  if (site == null || (site.scheme != 'https' && site.scheme != 'http')) return 0;
  var host = _host(site);
  if (host.isEmpty) return 0;

  if (page.scheme == 'http' && site.scheme != 'http' && !(_isLocal(pageHost) && !hasScheme)) return 0;
  if (_hasPort(text) && site.port != page.port) return 0;

  if (pageHost == host) return 2;
  if (_isAddress(host) || _isAddress(pageHost)) return 0;
  if (host.startsWith('www.') && host.indexOf('.', 4) > 0) host = host.substring(4);
  if (!host.contains('.')) return 0;
  if (pageHost == host || pageHost == 'www.$host') return 2;
  return pageHost.endsWith('.$host') ? 1 : 0;
}

String _host(Uri u) {
  final h = u.host.toLowerCase();
  return h.endsWith('.') ? h.substring(0, h.length - 1) : h;
}

/// Uri drops a default port (":443"), so look at the text itself.
bool _hasPort(String url) => RegExp(r'^[a-z]+://(?:[^/?#@]*@)?(?:\[[^\]]*\]|[^/?#:]*):\d+', caseSensitive: false).hasMatch(url);

bool _isAddress(String host) => host.contains(':') || RegExp(r'^[\d.]+$').hasMatch(host);

bool _isLocal(String host) =>
    !host.contains('.') && !host.contains(':') ||
    host.endsWith('.local') ||
    host.endsWith('.localhost') ||
    host == '::1' ||
    RegExp(r'^(127|10)\.\d+\.\d+\.\d+$').hasMatch(host) ||
    RegExp(r'^192\.168\.\d+\.\d+$').hasMatch(host) ||
    RegExp(r'^172\.(1[6-9]|2\d|3[01])\.\d+\.\d+$').hasMatch(host);
