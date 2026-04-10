import 'package:males_ngoding_arch/males_ngoding_arch.dart';
import 'package:test/test.dart';

void main() {
  group('FeatureNames', () {
    test('normalizes mixed case input', () {
      final feature = FeatureNames.fromInput('NotificationCenter');

      expect(feature.snakeCase, 'notification_center');
      expect(feature.camelCase, 'notificationCenter');
      expect(feature.pascalCase, 'NotificationCenter');
      expect(feature.titleCase, 'Notification Center');
    });

    test('normalizes kebab case input', () {
      final feature = FeatureNames.fromInput('quarterly-report');

      expect(feature.snakeCase, 'quarterly_report');
      expect(feature.camelCase, 'quarterlyReport');
      expect(feature.pascalCase, 'QuarterlyReport');
    });
  });

  group('mergeArchitectureDependencies', () {
    test('adds missing dependency sections', () {
      const pubspec = '''
name: sample_app
description: A sample app.
version: 1.0.0
''';

      final merged = mergeArchitectureDependencies(pubspec);

      expect(merged, contains('dependencies:'));
      expect(merged, contains('go_router: ^16.2.5'));
      expect(merged, contains('dev_dependencies:'));
      expect(merged, contains('build_runner: ^2.4.13'));
    });

    test('preserves existing dependency entries', () {
      const pubspec = '''
name: sample_app
dependencies:
  flutter:
    sdk: flutter
  go_router: ^1.0.0
dev_dependencies:
  flutter_test:
    sdk: flutter
''';

      final merged = mergeArchitectureDependencies(pubspec);

      expect(merged, contains('go_router: ^1.0.0'));
      expect(merged, contains('riverpod: ^2.6.1'));
      expect(merged, contains('flutter_test:'));
    });
  });
}
