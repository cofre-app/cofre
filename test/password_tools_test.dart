import 'package:flutter_test/flutter_test.dart';
import 'package:pass/app/password_tools.dart';

void main() {
  test('generated passwords have the right length and every chosen kind', () {
    for (var i = 0; i < 200; i++) {
      final pw = generatePassword(const GeneratorOptions(length: 12));
      expect(pw.length, 12);
      expect(pw, matches(RegExp('[A-Z]')));
      expect(pw, matches(RegExp('[a-z]')));
      expect(pw, matches(RegExp('[0-9]')));
      expect(pw, matches(RegExp('[^A-Za-z0-9]')));
    }
  });

  test('only chosen kinds appear, and look-alikes can be avoided', () {
    const o = GeneratorOptions(length: 64, upper: false, symbols: false, avoidLookAlikes: true);
    for (var i = 0; i < 100; i++) {
      final pw = generatePassword(o);
      expect(pw, matches(RegExp(r'^[a-z0-9]+$')));
      expect(pw, isNot(matches(RegExp('[Il1O0o]'))));
    }
  });

  test('no kinds chosen is refused', () {
    const none = GeneratorOptions(upper: false, lower: false, digits: false, symbols: false);
    expect(none.isValid, isFalse);
    expect(() => generatePassword(none), throwsArgumentError);
  });

  test('strength ratings', () {
    expect(Strength.fromBits(const GeneratorOptions().bits), Strength.strong); // 16 chars, all kinds
    expect(Strength.fromBits(estimateBits('password')), Strength.weak);
    expect(Strength.fromBits(estimateBits('aaaaaaaaaaaaaaaaaaaa')), Strength.weak);
    expect(Strength.fromBits(estimateBits('v7#Qm2-Lx9!pRt4w')), Strength.strong);
    expect(Strength.fromBits(estimateBits('')), Strength.empty);
  });
}
