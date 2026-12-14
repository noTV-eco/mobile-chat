import 'package:flutter_test/flutter_test.dart';
import 'package:noemt_chat/i18n/chat_l10n.dart';

void main() {
  test('Russian covers the English catalog and preserves parameters', () {
    const source = ChatL10n.enStrings;
    const translated = ChatL10n.ruStrings;
    expect(translated.keys, unorderedEquals(source.keys));
    final parameter = RegExp(r'\{\w+\}');
    for (final entry in source.entries) {
      final value = translated[entry.key]!;
      expect(value.trim(), isNotEmpty, reason: entry.key);
      expect(parameter.allMatches(value).map((m) => m[0]),
          unorderedEquals(parameter.allMatches(entry.value).map((m) => m[0])),
          reason: entry.key);
    }
  });
}
