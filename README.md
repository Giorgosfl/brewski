# 🍺 Brewski

A friendly Mac app for [Homebrew](https://brew.sh). Browse, install, update and remove apps without opening a terminal.

> **Status:** planning. Nothing to run yet. Progress is tracked in the [issues](https://github.com/Giorgosfl/brewski/issues).

## The plan

1. **Browse:** list and search everything available on Homebrew
2. **Manage:** install, see what's installed, uninstall and update
3. **Health:** show vulnerable and deprecated packages, and clean up leftovers
4. **No terminal needed:** admin password, prompts and clear errors
5. **Ship it:** settings, icon and a packaged app

Each step is confirmed working before the next one starts.

## Built with

- Swift and SwiftUI, built with Swift Package Manager (full Xcode not required)
- The `brew` command already on your Mac, plus Homebrew's public catalog at `formulae.brew.sh`

## Words Homebrew uses

- **Cask:** usually a Mac app with a window, such as Firefox
- **Formula:** usually a command-line tool or library, such as `git`

Brewski is an independent project and is not affiliated with Homebrew.
