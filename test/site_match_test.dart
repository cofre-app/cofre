import 'package:flutter_test/flutter_test.dart';
import 'package:pass/vault/site_match.dart';

void main() {
  void yes(String saved, String page) => expect(siteMatches(saved, Uri.parse(page)), isTrue, reason: '$saved on $page');
  void no(String saved, String page) => expect(siteMatches(saved, Uri.parse(page)), isFalse, reason: '$saved on $page');

  test('the saved site and its subdomains match', () {
    yes('https://bank.com/login?x=1', 'https://bank.com');
    yes('bank.com', 'https://bank.com');
    yes('www.bank.com', 'https://login.bank.com');
    yes('https://www.bank.com', 'https://bank.com');
    yes('bank.com', 'https://www.bank.com');
    yes(' HTTPS://Bank.COM ', 'https://bank.com');
    yes('http://bank.com', 'https://bank.com');
    expect(matchQuality('bank.com', Uri.parse('https://www.bank.com')), 2);
    expect(matchQuality('bank.com', Uri.parse('https://id.bank.com')), 1);
  });

  test('look-alike sites do not', () {
    no('bank.com', 'https://bank.com.evil.net');
    no('bank.com', 'https://evilbank.com');
    no('bank.com', 'https://bank.co');
    no('bank.com', 'https://evil.net/bank.com');
    no('bank.com', 'https://bank.com@evil.net');
    no('https://bank.com@evil.net', 'https://bank.com');
    no('login.bank.com', 'https://bank.com');
    no('login.bank.com', 'https://other.bank.com');
    no('com', 'https://bank.com');
    no('www.com', 'https://bank.com');
  });

  test('entries without a usable website never match', () {
    for (final s in ['', ' ', 'my bank', 'ftp://bank.com', 'javascript:alert(1)', 'cmd://bank.com', 'https://', '{REF:A@I:1}']) {
      no(s, 'https://bank.com');
    }
    no('bank.com', 'file:///c:/bank.com');
    no('bank.com', 'chrome://settings');
  });

  test('unencrypted pages only get entries saved for them', () {
    no('https://bank.com', 'http://bank.com');
    no('bank.com', 'http://bank.com');
    yes('http://bank.com', 'http://bank.com');
    yes('192.168.1.1', 'http://192.168.1.1');
    yes('localhost:3000', 'http://localhost:3000');
    no('https://192.168.1.1', 'http://192.168.1.1');
  });

  test('addresses and ports must be the same', () {
    no('1.1', 'https://192.168.1.1');
    no('192.168.1.1', 'https://192.168.1.10');
    no('bank.com:8443', 'https://bank.com');
    no('https://bank.com:443', 'https://bank.com:8443');
    yes('https://bank.com:8443/x', 'https://bank.com:8443');
    yes('bank.com', 'https://bank.com:8443');
  });
}
