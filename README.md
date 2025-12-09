# switch_spm

A small Dart command-line tool to toggle Flutter's Swift Package Manager
support across a project or a mono-repo.

`switch_spm` detects whether the current working directory is a single
Flutter app (by finding a `pubspec.yaml`) or a mono-repo (by finding a
`melos.yaml`) and will enable or disable Swift Package Manager (SPM)
using `flutter config` and then run the appropriate dependency/cleanup
commands (`flutter clean && flutter pub get` for single apps, or
`melos clean && melos bootstrap` for mono-repos).

## Features

- Detects project type: single Flutter app or Mono-repo (melos)
- Checks current `flutter` config for `enable-swift-package-manager`
- Enables or disables SPM via `flutter config`
- Runs project cleanup and dependency fetching after switching
- Simple `--verbose` / `-v` flag for extra output

## Requirements

- Dart SDK
- Flutter (on PATH)
- `melos` (if you use mono-repo workflows)

## Install / Run

From the repository root you can run directly using Dart:

```bash
dart run bin/switch_spm.dart [--verbose]
```

If you publish the package or want to activate it globally from a
local path, you can use:

```bash
dart pub global activate --source path .
# then run
switch_spm [--verbose]
```

## Usage

Basic usage toggles SPM based on current Flutter config (it will read
the current state and then flip it):

```bash
# run with verbose output
dart run bin/switch_spm.dart --verbose

# or if globally activated
switch_spm -v
```

The command will print success/failure messages and run the cleanup
and dependency commands appropriate for your project type.

## Behavior

- If no Flutter project is found in the current directory, the tool
  exits with a clear error.
- For single Flutter apps it runs `flutter clean` then `flutter pub get`.
- For melos mono-repos it runs `melos clean` then `melos bootstrap`.
- If `flutter` or `melos` commands fail, the tool returns a failure
  result and prints stderr to help diagnose the issue.

## Example

1. Move to a Flutter project or repository root:

```bash
cd ~/projects/my_flutter_app
```

2. Run the tool (it will toggle SPM and run cleanup/get):

```bash
dart run bin/switch_spm.dart
```

## Testing

Run the package tests with:

```bash
dart test
```

## Contributing

Issues and PRs are welcome. If you add functionality, please include
tests and update this README with usage examples for new flags.

## License

This project is provided under the MIT license — see the `LICENSE` file
if present.
A sample command-line application with an entrypoint in `bin/`, library code
in `lib/`, and example unit test in `test/`.
