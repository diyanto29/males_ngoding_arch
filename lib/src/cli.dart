import 'dart:io';

Future<int> runCli(List<String> args, {Directory? currentDirectory}) {
  final cli = MalesNgodingArchCli(
    args,
    currentDirectory: currentDirectory ?? Directory.current,
  );
  return cli.run();
}

class MalesNgodingArchCli {
  MalesNgodingArchCli(this.args, {required this.currentDirectory});

  final List<String> args;
  final Directory currentDirectory;

  Future<int> run() async {
    if (args.isEmpty || args.first == 'help' || args.first == '--help') {
      _printHelp();
      return 0;
    }

    final command = args.first;
    final parsedArgs = ParsedArgs.parse(args.skip(1).toList());

    try {
      switch (command) {
        case 'bootstrap':
          return _runBootstrap(parsedArgs);
        case 'feature':
          return _runFeature(parsedArgs);
        default:
          stderr.writeln('Unknown command: $command');
          _printHelp();
          return 64;
      }
    } on FormatException catch (error) {
      stderr.writeln(error.message);
      return 64;
    } on FileSystemException catch (error) {
      stderr.writeln(error.message);
      return 73;
    } on StateError catch (error) {
      stderr.writeln(error.message);
      return 78;
    }
  }

  Future<int> _runBootstrap(ParsedArgs args) async {
    final context = await _loadProjectContext(args);
    final files = _buildBootstrapFiles(context.packageName);
    final dryRun = args.hasFlag('dry-run');
    final force = args.hasFlag('force');

    final pubspecFile = File(_joinPaths(context.root.path, 'pubspec.yaml'));
    final pubspecContent = await pubspecFile.readAsString();
    final mergedPubspec = mergeArchitectureDependencies(pubspecContent);

    await _writeGeneratedFiles(
      root: context.root,
      files: files,
      dryRun: dryRun,
      force: force,
    );

    await _writeTextFile(
      root: context.root,
      relativePath: 'pubspec.yaml',
      content: mergedPubspec,
      dryRun: dryRun,
      force: true,
    );

    stdout.writeln('');
    stdout.writeln(
      dryRun
          ? 'Dry run complete for bootstrap at ${context.root.path}'
          : 'Architecture bootstrap complete at ${context.root.path}',
    );
    stdout.writeln('Next steps:');
    stdout.writeln('  1. cd ${context.root.path}');
    stdout.writeln('  2. flutter pub get');
    stdout.writeln(
      '  3. dart run build_runner build --delete-conflicting-outputs',
    );
    stdout.writeln('  4. males_ngoding_arch feature your_feature --root .');

    return 0;
  }

  Future<int> _runFeature(ParsedArgs args) async {
    if (args.positionals.isEmpty) {
      throw const FormatException(
        'Feature name is required.\n'
        'Example: males_ngoding_arch feature user_profile',
      );
    }

    final feature = FeatureNames.fromInput(args.positionals.first);
    final context = await _loadProjectContext(args);
    final dryRun = args.hasFlag('dry-run');
    final force = args.hasFlag('force');

    final files = _buildFeatureFiles(
      packageName: context.packageName,
      feature: feature,
    );

    await _writeGeneratedFiles(
      root: context.root,
      files: files,
      dryRun: dryRun,
      force: force,
    );

    await _upsertRepositoryRegistry(
      root: context.root,
      packageName: context.packageName,
      feature: feature,
      dryRun: dryRun,
    );

    stdout.writeln('');
    stdout.writeln(
      dryRun
          ? 'Dry run complete for feature ${feature.snakeCase}'
          : 'Feature ${feature.snakeCase} generated successfully.',
    );
    stdout.writeln('Route snippet:');
    stdout.writeln(
      "  GoRoute(name: RouteNames.${feature.camelCase}, path: RoutesPath.${feature.camelCase}, builder: (context, state) => const ${feature.pascalCase}Screen()),",
    );
    stdout.writeln('Next steps:');
    stdout.writeln(
      '  1. dart run build_runner build --delete-conflicting-outputs',
    );
    stdout.writeln('  2. Register route constants in lib/core/routes');
    stdout.writeln('  3. Add the screen to your GoRouter configuration');

    return 0;
  }

  Future<ProjectContext> _loadProjectContext(ParsedArgs args) async {
    final rootOption = args.readOption('root');
    final root =
        rootOption == null
            ? currentDirectory.absolute
            : Directory(rootOption).absolute;

    final pubspecFile = File(_joinPaths(root.path, 'pubspec.yaml'));

    if (!pubspecFile.existsSync()) {
      throw const FormatException(
        'pubspec.yaml was not found in the target root.\n'
        'Run this command from a Flutter project root or pass --root <path>.',
      );
    }

    final pubspecContent = await pubspecFile.readAsString();
    final packageName = readPackageName(pubspecContent);

    return ProjectContext(root: root, packageName: packageName);
  }

  void _printHelp() {
    stdout.writeln('Males Ngoding Arch');
    stdout.writeln('');
    stdout.writeln('Commands:');
    stdout.writeln(
      '  males_ngoding_arch bootstrap --root <flutter-project-path> [--force] [--dry-run]',
    );
    stdout.writeln(
      '  males_ngoding_arch feature <feature_name> [--root <flutter-project-path>] [--force] [--dry-run]',
    );
    stdout.writeln('');
    stdout.writeln('Examples:');
    stdout.writeln('  flutter create my_new_app');
    stdout.writeln(
      '  males_ngoding_arch bootstrap --root ./my_new_app --force',
    );
    stdout.writeln(
      '  males_ngoding_arch feature notification_center --root ./my_new_app',
    );
    stdout.writeln(
      '  males_ngoding_arch feature quarterly_report --root ./my_new_app --dry-run',
    );
    stdout.writeln('');
    stdout.writeln(
      'Bootstrap prepares a clean Flutter project with the base architecture.',
    );
    stdout.writeln(
      'Feature generates a new module under lib/presentations/<feature_name>.',
    );
  }
}

class ParsedArgs {
  ParsedArgs({
    required this.positionals,
    required this.options,
    required this.flags,
  });

  final List<String> positionals;
  final Map<String, String> options;
  final Set<String> flags;

  static const _optionsWithValues = {'root'};

  static ParsedArgs parse(List<String> args) {
    final positionals = <String>[];
    final options = <String, String>{};
    final flags = <String>{};

    for (var index = 0; index < args.length; index++) {
      final argument = args[index];

      if (!argument.startsWith('--')) {
        positionals.add(argument);
        continue;
      }

      final key = argument.substring(2);
      if (key.contains('=')) {
        final splitIndex = key.indexOf('=');
        options[key.substring(0, splitIndex)] = key.substring(splitIndex + 1);
        continue;
      }

      if (_optionsWithValues.contains(key)) {
        if (index + 1 >= args.length) {
          throw FormatException('Missing value for option --$key');
        }

        options[key] = args[index + 1];
        index++;
        continue;
      }

      flags.add(key);
    }

    return ParsedArgs(positionals: positionals, options: options, flags: flags);
  }

  bool hasFlag(String key) => flags.contains(key);

  String? readOption(String key) => options[key];
}

class ProjectContext {
  const ProjectContext({required this.root, required this.packageName});

  final Directory root;
  final String packageName;
}

class GeneratedFile {
  const GeneratedFile({required this.relativePath, required this.content});

  final String relativePath;
  final String content;
}

class FeatureNames {
  const FeatureNames({
    required this.snakeCase,
    required this.camelCase,
    required this.pascalCase,
    required this.titleCase,
  });

  final String snakeCase;
  final String camelCase;
  final String pascalCase;
  final String titleCase;

  static FeatureNames fromInput(String input) {
    final normalized =
        input
            .replaceAllMapped(
              RegExp(r'([a-z0-9])([A-Z])'),
              (match) => '${match.group(1)} ${match.group(2)}',
            )
            .replaceAll(RegExp(r'[^A-Za-z0-9]+'), ' ')
            .trim();

    final words =
        normalized
            .split(RegExp(r'\s+'))
            .where((word) => word.isNotEmpty)
            .map((word) => word.toLowerCase())
            .toList();

    if (words.isEmpty) {
      throw const FormatException('Feature name cannot be empty.');
    }

    final pascalCase = words.map(_capitalize).join();
    final camelCase = '${words.first}${words.skip(1).map(_capitalize).join()}';

    return FeatureNames(
      snakeCase: words.join('_'),
      camelCase: camelCase,
      pascalCase: pascalCase,
      titleCase: words.map(_capitalize).join(' '),
    );
  }
}

Future<void> _writeGeneratedFiles({
  required Directory root,
  required List<GeneratedFile> files,
  required bool dryRun,
  required bool force,
}) async {
  final conflicts = <String>[];

  for (final file in files) {
    final target = File(_joinPaths(root.path, file.relativePath));
    if (!target.existsSync()) {
      continue;
    }

    final currentContent = await target.readAsString();
    if (currentContent != file.content && !force) {
      conflicts.add(file.relativePath);
    }
  }

  if (conflicts.isNotEmpty) {
    throw StateError(
      'The following files already exist and would be overwritten:\n'
      '${conflicts.map((path) => '  - $path').join('\n')}\n'
      'Re-run with --force to overwrite them.',
    );
  }

  for (final file in files) {
    await _writeTextFile(
      root: root,
      relativePath: file.relativePath,
      content: file.content,
      dryRun: dryRun,
      force: true,
    );
  }
}

Future<void> _writeTextFile({
  required Directory root,
  required String relativePath,
  required String content,
  required bool dryRun,
  required bool force,
}) async {
  final target = File(_joinPaths(root.path, relativePath));

  if (target.existsSync()) {
    final currentContent = await target.readAsString();
    if (currentContent == content) {
      stdout.writeln('skip  $relativePath');
      return;
    }

    if (!force) {
      throw StateError('Refusing to overwrite $relativePath without --force.');
    }
  }

  if (dryRun) {
    stdout.writeln('${target.existsSync() ? 'write' : 'create'} $relativePath');
    return;
  }

  final existedBeforeWrite = target.existsSync();
  target.parent.createSync(recursive: true);
  await target.writeAsString(content);
  stdout.writeln('${existedBeforeWrite ? 'write' : 'create'} $relativePath');
}

Future<void> _upsertRepositoryRegistry({
  required Directory root,
  required String packageName,
  required FeatureNames feature,
  required bool dryRun,
}) async {
  final relativePath = 'lib/repositories.dart';
  final target = File(_joinPaths(root.path, relativePath));

  var content =
      target.existsSync()
          ? await target.readAsString()
          : "import 'package:riverpod/riverpod.dart';\n";

  final riverpodImport = "import 'package:riverpod/riverpod.dart';";
  final repositoryImport =
      "import 'package:$packageName/presentations/${feature.snakeCase}/repository/${feature.snakeCase}_repository.dart';";
  final providerBlock = '''

final ${feature.camelCase}RepositoryProvider = Provider<${feature.pascalCase}Repository>((ref) {
  return ${feature.pascalCase}Repository();
});
''';

  if (!content.contains(riverpodImport)) {
    content = '$riverpodImport\n$content';
  }

  if (!content.contains(repositoryImport)) {
    final lines = content.split('\n');
    final lastImportIndex = lines.lastIndexWhere(
      (line) => line.startsWith('import '),
    );
    final insertIndex = lastImportIndex == -1 ? 0 : lastImportIndex + 1;
    lines.insert(insertIndex, repositoryImport);
    content = lines.join('\n');
  }

  if (!content.contains('final ${feature.camelCase}RepositoryProvider =')) {
    if (!content.endsWith('\n')) {
      content = '$content\n';
    }
    content = '$content$providerBlock';
  }

  await _writeTextFile(
    root: root,
    relativePath: relativePath,
    content: content,
    dryRun: dryRun,
    force: true,
  );
}

String readPackageName(String pubspecContent) {
  final match = RegExp(
    r'^name:\s*([a-z0-9_]+)\s*$',
    multiLine: true,
  ).firstMatch(pubspecContent);

  if (match == null) {
    throw const FormatException(
      'Unable to read the package name from pubspec.yaml.',
    );
  }

  return match.group(1)!;
}

String mergeArchitectureDependencies(String content) {
  const dependencies = {
    'go_router': '^16.2.5',
    'riverpod': '^2.6.1',
    'hooks_riverpod': '^2.6.1',
    'riverpod_annotation': '^2.6.1',
    'flutter_riverpod': '^2.6.1',
    'dio': '^5.8.0',
    'dartz': '^0.10.1',
    'shared_preferences': '^2.5.3',
    'pretty_dio_logger': '^1.4.0',
    'get_it': '^8.2.0',
  };

  const devDependencies = {
    'build_runner': '^2.4.13',
    'riverpod_generator': '^2.4.0',
  };

  var merged = _mergeYamlSection(
    content: content,
    sectionName: 'dependencies',
    entries: dependencies,
  );
  merged = _mergeYamlSection(
    content: merged,
    sectionName: 'dev_dependencies',
    entries: devDependencies,
  );

  return merged.endsWith('\n') ? merged : '$merged\n';
}

String _mergeYamlSection({
  required String content,
  required String sectionName,
  required Map<String, String> entries,
}) {
  final lines = content.split('\n');
  final sectionIndex = lines.indexWhere(
    (line) => line.trimRight() == '$sectionName:',
  );

  if (sectionIndex == -1) {
    if (lines.isNotEmpty && lines.last.trim().isNotEmpty) {
      lines.add('');
    }
    lines.add('$sectionName:');
    for (final entry in entries.entries) {
      lines.add('  ${entry.key}: ${entry.value}');
    }
    return lines.join('\n');
  }

  var sectionEnd = sectionIndex + 1;
  while (sectionEnd < lines.length) {
    final line = lines[sectionEnd];
    if (line.isNotEmpty && !line.startsWith(' ')) {
      break;
    }
    sectionEnd++;
  }

  final existingKeys = <String>{};
  final dependencyPattern = RegExp(r'^\s{2}([a-zA-Z0-9_]+):');

  for (var index = sectionIndex + 1; index < sectionEnd; index++) {
    final match = dependencyPattern.firstMatch(lines[index]);
    if (match != null) {
      existingKeys.add(match.group(1)!);
    }
  }

  final missingLines = <String>[];
  for (final entry in entries.entries) {
    if (existingKeys.contains(entry.key)) {
      continue;
    }
    missingLines.add('  ${entry.key}: ${entry.value}');
  }

  if (missingLines.isEmpty) {
    return lines.join('\n');
  }

  lines.insertAll(sectionEnd, missingLines);
  return lines.join('\n');
}

List<GeneratedFile> _buildBootstrapFiles(String packageName) {
  return [
    GeneratedFile(
      relativePath: 'lib/main.dart',
      content: _mainTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/app.dart',
      content: _appTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/repositories.dart',
      content: _repositoriesTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/core/theme/app_theme.dart',
      content: _appThemeTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/helpers/injection_config.dart',
      content: _injectionConfigTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/core/helpers/shared_preference.dart',
      content: _sharedPreferenceTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/network/dio_services.dart',
      content: _dioServicesTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/network/response_message.dart',
      content: _responseMessageTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/network/remote_data_source.dart',
      content: _remoteDataSourceTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/core/routes/routes_name.dart',
      content: _routesNameTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/routes/routes_path.dart',
      content: _routesPathTemplate(),
    ),
    GeneratedFile(
      relativePath: 'lib/core/routes/app_router.dart',
      content: _appRouterTemplate(packageName),
    ),
    GeneratedFile(
      relativePath: 'lib/core/routes/router_provider.dart',
      content: _routerProviderTemplate(packageName),
    ),
    ..._buildFeatureFiles(
      packageName: packageName,
      feature: FeatureNames.fromInput('home'),
    ),
    const GeneratedFile(relativePath: 'assets/images/.gitkeep', content: ''),
    const GeneratedFile(relativePath: 'assets/icons/.gitkeep', content: ''),
  ];
}

List<GeneratedFile> _buildFeatureFiles({
  required String packageName,
  required FeatureNames feature,
}) {
  return [
    GeneratedFile(
      relativePath:
          'lib/presentations/${feature.snakeCase}/models/${feature.snakeCase}_model.dart',
      content: _featureModelTemplate(feature),
    ),
    GeneratedFile(
      relativePath:
          'lib/presentations/${feature.snakeCase}/repository/${feature.snakeCase}_repository.dart',
      content: _featureRepositoryTemplate(
        packageName: packageName,
        feature: feature,
      ),
    ),
    GeneratedFile(
      relativePath:
          'lib/presentations/${feature.snakeCase}/pod/${feature.snakeCase}_pod.dart',
      content: _featurePodTemplate(packageName: packageName, feature: feature),
    ),
    GeneratedFile(
      relativePath:
          'lib/presentations/${feature.snakeCase}/screens/${feature.snakeCase}_screen.dart',
      content: _featureScreenTemplate(
        packageName: packageName,
        feature: feature,
      ),
    ),
    GeneratedFile(
      relativePath:
          'lib/presentations/${feature.snakeCase}/widgets/${feature.snakeCase}_body.dart',
      content: _featureBodyTemplate(packageName: packageName, feature: feature),
    ),
  ];
}

String _mainTemplate(String packageName) => '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:$packageName/app.dart';
import 'package:$packageName/core/helpers/injection_config.dart';
import 'package:$packageName/core/helpers/shared_preference.dart';
import 'package:$packageName/core/routes/router_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  setupLocator();
  await sl<SharedPrefs>().init();

  runApp(const ProviderScope(child: MyRootApp()));
}

class MyRootApp extends ConsumerWidget {
  const MyRootApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    return App(router: router);
  }
}
''';

String _appTemplate(String packageName) => '''
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:$packageName/core/theme/app_theme.dart';

class App extends StatelessWidget {
  const App({required this.router, super.key});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Starter App',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      routeInformationProvider: router.routeInformationProvider,
      routeInformationParser: router.routeInformationParser,
      routerDelegate: router.routerDelegate,
    );
  }
}
''';

String _repositoriesTemplate(String packageName) => '''
import 'package:riverpod/riverpod.dart';
import 'package:$packageName/presentations/home/repository/home_repository.dart';

final homeRepositoryProvider = Provider<HomeRepository>((ref) {
  return HomeRepository();
});
''';

String _appThemeTemplate() => '''
import 'package:flutter/material.dart';

abstract final class AppTheme {
  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B5D8B)),
      scaffoldBackgroundColor: const Color(0xFFF7F9FC),
      appBarTheme: const AppBarTheme(centerTitle: false),
    );
  }
}
''';

String _injectionConfigTemplate(String packageName) => '''
import 'package:get_it/get_it.dart';
import 'package:$packageName/core/helpers/shared_preference.dart';
import 'package:$packageName/core/network/remote_data_source.dart';

final sl = GetIt.instance;

void setupLocator() {
  if (!sl.isRegistered<SharedPrefs>()) {
    sl.registerLazySingleton(SharedPrefs.new);
  }

  if (!sl.isRegistered<RemoteDataSource>()) {
    sl.registerLazySingleton(RemoteDataSource.new);
  }
}
''';

String _sharedPreferenceTemplate() => '''
import 'package:shared_preferences/shared_preferences.dart';

class SharedPrefs {
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  String? getString(String key) => _prefs?.getString(key);

  Future<bool> setString(String key, String value) async {
    return _prefs?.setString(key, value) ?? false;
  }

  Future<bool> remove(String key) async {
    return _prefs?.remove(key) ?? false;
  }
}
''';

String _dioServicesTemplate() => '''
import 'package:dio/dio.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

class DioService {
  late final Dio dio = _createDio();

  Dio _createDio() {
    final options = BaseOptions(
      baseUrl: '',
      connectTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: const {'Content-Type': 'application/json'},
    );

    final client = Dio(options);
    client.interceptors.add(
      PrettyDioLogger(requestBody: true, responseBody: true),
    );

    return client;
  }
}
''';

String _responseMessageTemplate() => '''
import 'package:dio/dio.dart';

class ResponseMessage {
  const ResponseMessage({
    required this.message,
    required this.statusCode,
    this.data,
  });

  final String message;
  final int statusCode;
  final dynamic data;

  factory ResponseMessage.fromDioException(DioException error) {
    return ResponseMessage(
      message: error.message ?? 'Request failed',
      statusCode: error.response?.statusCode ?? 500,
      data: error.response?.data,
    );
  }
}
''';

String _remoteDataSourceTemplate(String packageName) => '''
import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:$packageName/core/network/dio_services.dart';
import 'package:$packageName/core/network/response_message.dart';

class RemoteDataSource extends DioService {
  Future<Either<ResponseMessage, Response<dynamic>>> get({
    required String path,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: options,
      );
      return Right(response);
    } on DioException catch (error) {
      return Left(ResponseMessage.fromDioException(error));
    } catch (error) {
      return Left(ResponseMessage(message: error.toString(), statusCode: 500));
    }
  }

  Future<Either<ResponseMessage, Response<dynamic>>> post({
    required String path,
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    try {
      final response = await dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      );
      return Right(response);
    } on DioException catch (error) {
      return Left(ResponseMessage.fromDioException(error));
    } catch (error) {
      return Left(ResponseMessage(message: error.toString(), statusCode: 500));
    }
  }
}
''';

String _routesNameTemplate() => '''
class RouteNames {
  static const home = 'home';
}
''';

String _routesPathTemplate() => '''
class RoutesPath {
  static const home = '/';
}
''';

String _appRouterTemplate(String packageName) => '''
import 'package:go_router/go_router.dart';
import 'package:$packageName/core/routes/routes_name.dart';
import 'package:$packageName/core/routes/routes_path.dart';
import 'package:$packageName/presentations/home/screens/home_screen.dart';

class AppRouter {
  static GoRouter create() {
    return GoRouter(
      initialLocation: RoutesPath.home,
      routes: [
        GoRoute(
          name: RouteNames.home,
          path: RoutesPath.home,
          builder: (context, state) => const HomeScreen(),
        ),
      ],
    );
  }
}
''';

String _routerProviderTemplate(String packageName) => '''
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:$packageName/core/routes/app_router.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return AppRouter.create();
});
''';

String _featureModelTemplate(FeatureNames feature) => '''
class ${feature.pascalCase}Model {
  const ${feature.pascalCase}Model({required this.title});

  final String title;
}
''';

String _featureRepositoryTemplate({
  required String packageName,
  required FeatureNames feature,
}) => '''
import 'package:$packageName/presentations/${feature.snakeCase}/models/${feature.snakeCase}_model.dart';

class ${feature.pascalCase}Repository {
  Future<${feature.pascalCase}Model> get${feature.pascalCase}() async {
    return const ${feature.pascalCase}Model(title: '${feature.titleCase} ready');
  }
}
''';

String _featurePodTemplate({
  required String packageName,
  required FeatureNames feature,
}) => '''
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:$packageName/presentations/${feature.snakeCase}/models/${feature.snakeCase}_model.dart';
import 'package:$packageName/repositories.dart';

part '${feature.snakeCase}_pod.g.dart';

@Riverpod(keepAlive: true)
class ${feature.pascalCase}Pod extends _\$${feature.pascalCase}Pod {
  @override
  AsyncValue<${feature.pascalCase}Model?> build() {
    return const AsyncValue.data(null);
  }

  Future<String?> init() async {
    state = const AsyncValue.loading();

    try {
      final result = await ref
          .read(${feature.camelCase}RepositoryProvider)
          .get${feature.pascalCase}();
      state = AsyncValue.data(result);
      return null;
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
      return error.toString();
    }
  }
}
''';

String _featureScreenTemplate({
  required String packageName,
  required FeatureNames feature,
}) => '''
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:$packageName/presentations/${feature.snakeCase}/pod/${feature.snakeCase}_pod.dart';
import 'package:$packageName/presentations/${feature.snakeCase}/widgets/${feature.snakeCase}_body.dart';

class ${feature.pascalCase}Screen extends ConsumerStatefulWidget {
  const ${feature.pascalCase}Screen({super.key});

  @override
  ConsumerState<${feature.pascalCase}Screen> createState() => _${feature.pascalCase}ScreenState();
}

class _${feature.pascalCase}ScreenState extends ConsumerState<${feature.pascalCase}Screen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(${feature.camelCase}PodProvider.notifier).init();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(${feature.camelCase}PodProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('${feature.titleCase}')),
      body: state.when(
        data: (model) {
          if (model == null) {
            return const Center(child: Text('No data available yet.'));
          }

          return ${feature.pascalCase}Body(model: model);
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => Center(child: Text(error.toString())),
      ),
    );
  }
}
''';

String _featureBodyTemplate({
  required String packageName,
  required FeatureNames feature,
}) => '''
import 'package:flutter/material.dart';
import 'package:$packageName/presentations/${feature.snakeCase}/models/${feature.snakeCase}_model.dart';

class ${feature.pascalCase}Body extends StatelessWidget {
  const ${feature.pascalCase}Body({required this.model, super.key});

  final ${feature.pascalCase}Model model;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          model.title,
          style: Theme.of(context).textTheme.headlineMedium,
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
''';

String _joinPaths(String first, String second) {
  if (first.endsWith(Platform.pathSeparator)) {
    return '$first$second';
  }
  return '$first${Platform.pathSeparator}$second';
}

String _capitalize(String value) {
  if (value.isEmpty) {
    return value;
  }

  return '${value[0].toUpperCase()}${value.substring(1)}';
}
