# males_ngoding_arch

`males_ngoding_arch` is a Dart CLI package for bootstrapping an opinionated
Flutter architecture and generating feature modules with a consistent structure.

## Install

After publishing to pub.dev:

```bash
dart install males_ngoding_arch
```

During local development:

```bash
dart run bin/males_ngoding_arch.dart help
```

## Commands

```bash
males_ngoding_arch bootstrap --root <flutter-project-path> --force
males_ngoding_arch feature <feature_name> --root <flutter-project-path>
males_ngoding_arch help
```

Available options:

- `--dry-run` previews generated files without writing them
- `--force` overwrites files managed by the generator
- `--root <path>` targets a project outside the current directory

## Bootstrap a New Flutter Project

Start from a clean Flutter app:

```bash
flutter create my_new_app
males_ngoding_arch bootstrap --root ./my_new_app --force
cd my_new_app
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

The bootstrap command creates:

- `lib/core/` for routes, helpers, theme, and network
- `lib/presentations/home/` as a sample feature
- `lib/repositories.dart` for repository provider registration

## Generate a Feature

```bash
males_ngoding_arch feature notification_center --root ./my_new_app
```

This creates:

```text
lib/presentations/notification_center/
  models/
  repository/
  pod/
  screens/
  widgets/
```

Then run:

```bash
dart run build_runner build --delete-conflicting-outputs
```

After generation, add the new route constants and GoRouter registration
manually because routing details are intentionally app-specific.

## Publish Checklist

Before publishing:

```bash
dart pub get
dart format .
dart analyze
dart test
dart pub publish --dry-run
```

Then publish:

```bash
dart pub publish
```

## Notes

- Use a consistent name for the package, executable, and repository:
  `males_ngoding_arch`
- The generated Flutter starter adds only the dependencies required by the
  generated files
- The package focuses on generic architecture scaffolding; application-specific
  routing, auth guards, and business rules remain manual
