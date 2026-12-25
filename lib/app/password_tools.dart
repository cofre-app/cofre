import 'dart:math';

const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _lower = 'abcdefghijklmnopqrstuvwxyz';
const _digits = '0123456789';
const _symbols = r'!#$%&*+-=?@^_~.,:;()[]{}';
const _lookAlikes = 'Il1O0o';

class GeneratorOptions {
  const GeneratorOptions({
    this.length = 16,
    this.upper = true,
    this.lower = true,
    this.digits = true,
    this.symbols = true,
    this.avoidLookAlikes = false,
  });

  final int length;
  final bool upper, lower, digits, symbols, avoidLookAlikes;

  GeneratorOptions copyWith({int? length, bool? upper, bool? lower, bool? digits, bool? symbols, bool? avoidLookAlikes}) =>
      GeneratorOptions(
        length: length ?? this.length,
        upper: upper ?? this.upper,
        lower: lower ?? this.lower,
        digits: digits ?? this.digits,
        symbols: symbols ?? this.symbols,
        avoidLookAlikes: avoidLookAlikes ?? this.avoidLookAlikes,
      );

  List<String> get _sets {
    String clean(String s) => avoidLookAlikes ? s.split('').where((c) => !_lookAlikes.contains(c)).join() : s;
    return [
      if (upper) clean(_upper),
      if (lower) clean(_lower),
      if (digits) clean(_digits),
      if (symbols) _symbols,
    ];
  }

  bool get isValid => _sets.isNotEmpty && length >= _sets.length;

  /// Strength of passwords these options produce, in bits.
  double get bits {
    final pool = _sets.fold<int>(0, (n, s) => n + s.length);
    return pool == 0 ? 0 : length * log(pool) / ln2;
  }
}

/// Makes a random password with a secure random source. Every chosen kind of
/// character appears at least once.
String generatePassword(GeneratorOptions o, {Random? random}) {
  if (!o.isValid) throw ArgumentError('Pick at least one kind of character.');
  final r = random ?? Random.secure();
  final sets = o._sets;
  final all = sets.join();
  final chars = <String>[
    for (final s in sets) s[r.nextInt(s.length)],
    for (var i = sets.length; i < o.length; i++) all[r.nextInt(all.length)],
  ];
  // Shuffle so the guaranteed characters aren't always at the start.
  for (var i = chars.length - 1; i > 0; i--) {
    final j = r.nextInt(i + 1);
    final t = chars[i];
    chars[i] = chars[j];
    chars[j] = t;
  }
  return chars.join();
}

enum Strength {
  empty(0),
  weak(1),
  fair(2),
  good(3),
  strong(4);

  const Strength(this.bars);
  final int bars;

  static Strength fromBits(double bits) {
    if (bits <= 0) return empty;
    if (bits < 40) return weak;
    if (bits < 60) return fair;
    if (bits < 80) return good;
    return strong;
  }
}

/// Rough strength of a typed password: length times the size of the kinds of
/// characters it uses, with a penalty for repeats like "aaaa" or "1111".
double estimateBits(String password) {
  if (password.isEmpty) return 0;
  var pool = 0;
  if (password.contains(RegExp('[a-z]'))) pool += 26;
  if (password.contains(RegExp('[A-Z]'))) pool += 26;
  if (password.contains(RegExp('[0-9]'))) pool += 10;
  if (password.contains(RegExp('[^a-zA-Z0-9]'))) pool += 33;
  final distinct = password.split('').toSet().length;
  final effectiveLength = min(password.length, distinct * 2);
  return effectiveLength * log(pool) / ln2;
}
