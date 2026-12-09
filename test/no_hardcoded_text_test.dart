@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards translations: user-visible text in the panel must come from
/// PocketLogStrings, not from literals in the widgets.
void main() {
  test('no English literals in lib/src/ui widgets', () {
    final pattern = RegExp(
      r'''(Text\(\s*'[A-Za-z]|tooltip: '[A-Za-z]|hintText: '[A-Za-z]|labelText: '[A-Za-z]|helperText: '[A-Za-z]|title: '[A-Za-z]|subtitle: '[A-Za-z]|say\('[A-Za-z]|label: '[A-Za-z]|semanticLabel: '[A-Za-z])''',
    );
    final offenders = <String>[];
    for (final file in Directory('lib/src/ui').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('pocket_log_strings.dart')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.trimLeft().startsWith('///')) continue;
        if (pattern.hasMatch(line)) {
          offenders.add('${file.path}:${i + 1}: $line');
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
