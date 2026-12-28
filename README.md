# 🍺 Brewski

A friendly Mac app for [Homebrew](https://brew.sh). Browse, install, update and remove apps without opening a terminal.

> **Status:** early. The window opens and finds Homebrew; Browse shows a few examples. Progress is tracked in the [issues](https://github.com/Giorgosfl/brewski/issues).

## The plan

1. **Browse:** list and search everything available on Homebrew
2. **Manage:** install, see what's installed, uninstall and update
3. **Health:** show vulnerable and deprecated packages, and clean up leftovers
4. **No terminal needed:** admin password, prompts and clear errors
5. **Ship it:** settings, icon and a packaged app

Each step is confirmed working before the next one starts.

## What you need

A Mac with Apple silicon (M1 or newer) and macOS 15 or later. Brewski doesn't run on Macs with an Intel processor.

[Homebrew](https://brew.sh) 7.0.13 or newer. Without it you can only browse, and Brewski says how to get it.

## Build and run

You also need Apple's Command Line Tools with Swift 6.2 or later. Full Xcode isn't needed.

Build and open the app:

```bash
scripts/run.sh
```

It puts `Brewski.app` in `dist/`. Add `--debug` for quicker rebuilds while working on it.

Make a finished app and a zip of it, without opening it:

```bash
scripts/package.sh
```

They go in `dist/release/`. The version number is in [VERSION](VERSION).

Only build:

```bash
swift build
```

Run the tests:

```bash
swift test
```

The tests use Swift Testing, which comes with the Command Line Tools. XCTest doesn't.

To see what happens when Homebrew is missing:

```bash
BREWSKI_BREW_PATHS=/nowhere scripts/run.sh --debug
```

[CONTRIBUTING.md](CONTRIBUTING.md#finding-homebrew) says how to let it appear, disappear or break, without touching the real one.

See [CONTRIBUTING.md](CONTRIBUTING.md) for how the code is laid out.

## Built with

- Swift and SwiftUI, built with Swift Package Manager (full Xcode not required)
- The `brew` command already on your Mac, plus Homebrew's public catalog at `formulae.brew.sh`

## Words Homebrew uses

- **Cask:** usually a Mac app with a window, such as Firefox
- **Formula:** usually a command-line tool or library, such as `git`

Brewski is an independent project and is not affiliated with Homebrew.
