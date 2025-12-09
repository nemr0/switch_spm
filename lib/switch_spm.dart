/*
Utilities to toggle Swift Package Manager (SPM) for Flutter projects.

This library exposes the `SwitchSpm` class which can detect whether the
current directory contains a Flutter app or a mono-repo (melos), read the
current `flutter config` value for SPM, and enable/disable SPM by invoking
`flutter config` commands. It streams command output and returns structured
`Result` objects for success/failure reporting.
*/
import 'dart:convert';
import 'dart:io' as io;

import 'package:args/args.dart';
import 'package:mason_logger/mason_logger.dart';
import 'package:switch_spm/src/project_type.dart';
import 'package:switch_spm/src/result.dart';

/// Callback used to report status updates from operations.
///
/// The callback receives a [Result] and an optional named boolean `info` that
/// indicates whether the message should be treated as informational (true)
/// rather than success/failure styling.
typedef OnUpdate = void Function(Result, {bool? info});

/// A utility class that encapsulates the logic for switching Swift Package
/// Manager on or off for Flutter projects.
///
/// Usage example:
///
/// ```dart
/// final sw = SwitchSpm();
/// await sw.run(['-v']); // run with verbose logging
/// ```
class SwitchSpm {
  bool _verbose = false;

  /// Parse CLI arguments and update internal flags.
  ///
  /// Currently supports the `-v|--verbose` flag which enables verbose error
  /// output when commands fail.
  Result _parseArgs(List<String> arguments) {
    try {
      var parser = ArgParser();
      parser.addFlag('verbose', abbr: 'v');
      final result = parser.parse(arguments);
      _verbose = result.flag('verbose');
      return Result.success();
    } catch (e, s) {
      return Result.failure(
        message: "❌ Can't parse arguments...\n $e",
        stackTrace: s,
      );
    }
  }

  final logger = Logger();

  /// Generic update handler that routes [Result] messages to the logger.
  ///
  /// When [info] is true the message is logged as informational. Otherwise
  /// success/failure styling is applied. If verbose mode is enabled, failures
  /// will include the stack trace.
  void _onUpdate(Result result, {bool? info}) {
    if (info == true) {
      logger.info(result.message);
    } else if (result.success) {
      logger.success(result.message);
    } else {
      logger.err(result.message);
      if (_verbose) {
        logger.err('StackTrace: ${result.stackTrace}');
      }
    }
  }

  /// Convenience wrapper to log informational messages.
  void _onInfo(String message) {
    logger.info(message);
  }

  /// Prompt the user for a yes/no confirmation using the logger UI.
  bool _confirm(String message) {
    return logger.confirm(message);
  }

  /// Entry point to run the full SPM switch flow.
  ///
  /// Parses CLI arguments (supports `-v|--verbose`), detects the project type
  /// (Flutter app or melos mono-repo), checks current SPM status, prompts
  /// the user for confirmation, enables/disables SPM, and refreshes
  /// dependencies (runs `flutter pub get` or `melos bootstrap` as required).
  Future<void> run(List<String> arguments) async {
    _onInfo('Switching Swift Package Manager...');

    final isParsed = _parseArgs(arguments);
    if (isParsed.success == false) {
      _onUpdate(isParsed);
      return;
    }
    final projectType = _findFlutterProjectDir();
    if (projectType == ProjectType.none) {
      _onUpdate(
        Result.failure(
          message: '❌ No Flutter project found in the current directory.',
          stackTrace: StackTrace.current,
        ),
      );
      return;
    }
    final isSPMEnabledResult = _isSPMEnabled();
    if (isSPMEnabledResult.success == false) {
      _onUpdate(isSPMEnabledResult);
      return;
    }
    _onUpdate(isSPMEnabledResult, info: true);
    final isSPMEnabledd = isSPMEnabledResult.data! as bool;

    final areYouSure = _confirm(
      'Are you sure you want to ${isSPMEnabledd ? 'disable' : 'enable'} SPM?',
    );

    if (areYouSure == false) {
      _onInfo('❌ Operation cancelled by user.');
      return;
    }
    if (isSPMEnabledd) {
      final res = await _disableSPM();
      if (res.success == false) {
        _onUpdate(res);
        return;
      }
      _onUpdate(res);
    } else {
      final res = await _enableSPM();
      if (res.success == false) {
        _onUpdate(res);
        return;
      }
      _onUpdate(res);
    }
    if (projectType == ProjectType.flutterApp) {
      final res = await _cleanAndGetFlutterProject();
      if (res.success == false) {
        _onUpdate(res);
        return;
      }
      _onUpdate(res);
    } else {
      final res = await _cleanAndGetMonoRepoProjects();
      if (res.success == false) {
        _onUpdate(res);
        return;
      }
      _onUpdate(res);
    }
    _onUpdate(
      Result.success(message: '✅ Swift Package Manager switched successfully.'),
    );
  }

  /// Clean and fetch dependencies for a single Flutter project.
  ///
  /// Runs `flutter clean` followed by `flutter pub get`. Streaming output is
  /// reported through [onUpdate].
  Future<Result> _cleanAndGetFlutterProject() async {
    final clean = await _runAndStream(['flutter', 'clean']);
    if (clean.success == false) return clean;
    _onUpdate(Result.success(message: '✅ Flutter project: clean succeeded.'));
    final getDeps = await _runAndStream(['flutter', 'pub', 'get']);
    if (getDeps.success == false) return getDeps;

    return Result.success(message: '✅ Flutter project: pub get succeeded.');
  }

  /// Enable Swift Package Manager in the global `flutter` config.
  ///
  /// Invokes `flutter config --enable-swift-package-manager` and reports
  /// status via [onUpdate]. Returns a [Result] representing success/failure.
  Future<Result> _enableSPM() async {
    final res = await _runAndStream([
      'flutter',
      'config',
      '--enable-swift-package-manager',
    ]);
    if (res.success == false) {
      return Result.failure(
        message: '❌ Failed to enable SPM',
        stackTrace: StackTrace.current,
      );
    }
    return Result.success(
      message: '✅ Swift Package Manager enabled successfully.',
    );
  }

  /// Disable Swift Package Manager in the global `flutter` config.
  ///
  /// Invokes `flutter config --no-enable-swift-package-manager` and reports
  /// status via [onUpdate]. Returns a [Result] representing success/failure.
  Future<Result> _disableSPM() async {
    final res = await _runAndStream([
      'flutter',
      'config',
      '--no-enable-swift-package-manager',
    ]);
    if (res.success == false) {
      return Result.failure(
        message: '❌ Failed to disable SPM',
        stackTrace: StackTrace.current,
      );
    }
    return Result.success(
      message: '✅ Swift Package Manager disabled successfully.',
    );
  }

  /// Detect the type of project in the current working directory.
  ///
  /// Returns [ProjectType.monoRepo] if a `melos.yaml` file is found,
  /// [ProjectType.flutterApp] if any `pubspec.yaml` is found beneath the
  /// current directory, or [ProjectType.none] otherwise.
  ProjectType _findFlutterProjectDir() {
    try {
      final currentDir = io.Directory.current;
      final isTheraAMelosYaml = io.File(
        '${currentDir.path}/melos.yaml',
      ).existsSync();
      if (isTheraAMelosYaml) return ProjectType.monoRepo;

      final entries = currentDir.listSync(recursive: true);
      final hasPubspec = entries.any(
        (e) =>
            e is io.File && e.path.endsWith('/pubspec.yaml') ||
            e.path.endsWith('\\pubspec.yaml') ||
            e.path.endsWith('pubspec.yaml'),
      );
      if (hasPubspec) return ProjectType.flutterApp;
      return ProjectType.none;
    } catch (e) {
      return ProjectType.none;
    }
  }

  /// Read the machine-readable Flutter configuration and report whether
  /// Swift Package Manager is enabled. On success [Result.data] contains a
  /// boolean value reflecting the current state.
  Result _isSPMEnabled() {
    final result = io.Process.runSync('flutter', [
      'config',
      '--machine',
    ], runInShell: true);
    if (result.exitCode != 0) {
      return Result.failure(
        message: 'Failed to read flutter config: ${result.stderr}',
      );
    }
    final isEnabled =
        jsonDecode(result.stdout as String)['enable-swift-package-manager'] ==
        true;

    return Result.success(
      message: '🟠 SPM is ${isEnabled ? "enabled" : "disabled"}',
      data: isEnabled,
    );
  }

  /// Clean and prepare projects in a melos mono-repo.
  ///
  /// Runs `melos bootstrap` followed by `melos clean`. Streaming output is
  /// reported through [onUpdate].
  Future<Result> _cleanAndGetMonoRepoProjects() async {
    final clean = await _runAndStream(['melos', 'clean']);
    if (clean.success == false) return clean;
    _onUpdate(Result.success(message: '✅ Mono-repo projects cleaned.'));
    final bs = await _runAndStream(['melos', 'bootstrap']);
    if (bs.success == false) return bs;

    return Result.success(message: 'Mono-repo projects bootstrap succeeded.');
  }

  /// Run a command and stream its stdout/stderr lines to [onUpdate].
  ///
  /// The [args] list should contain the program as the first element and any
  /// additional arguments following. Each output line will be sent as an
  /// informational [Result] via [onUpdate]. Returns a [Result] representing
  /// the overall success/failure of the command.
  Future<Result> _runAndStream(List<String> args) async {
    try {
      if (args.isEmpty) return Result.failure(message: 'No command provided');
      final process = await io.Process.start(
        args[0],
        args.sublist(1),
        runInShell: true,
      );

      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            _onUpdate(Result.success(message: line), info: true);
          });
      process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) {
            _onUpdate(Result.success(message: line), info: true);
          });

      final exitCode = await process.exitCode;
      if (exitCode != 0) {
        return Result.failure(
          message:
              'Command "${args.join(' ')}" failed with exit code $exitCode',
        );
      }
      return Result.success(
        message: 'Command "${args.join(' ')}" finished successfully.',
      );
    } catch (e, s) {
      return Result.failure(
        message: 'Failed to run command: ${args.join(' ')}. Error: $e',
        stackTrace: s,
      );
    }
  }
}
