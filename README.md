# 🍺 Brewski

A friendly Mac app for [Homebrew](https://brew.sh), which installs software on a Mac from the command line. Browse, install, update and remove apps and command-line tools without opening Terminal.

> **Status:** version 0.9, an early one. Everything below is built and tested, mostly with a pretend Homebrew and on one Mac with macOS 27. Apple hasn't checked the app yet, so macOS stops it the first time you open it.

Brewski is an independent project. It isn't made by Homebrew, and Homebrew has nothing to do with it.

## What it does

- **Browse:** search everything Homebrew offers, or look through it by what it does, with what is popular
- **Install, update and uninstall:** you always see first what would change, and nothing happens until you say yes
- **Installed:** what is on this Mac, and which extras came along with it
- **Updates:** one at a time or all at once, or hold something at its version. After a security check, a colour and a word say how bad the problem is that an update fixes
- **Health:** known security problems, what Homebrew is phasing out, what can be cleaned up, and Homebrew's check of itself
- **No Terminal needed:** it asks for the admin password when a step needs one, and says in plain words what went wrong

Everything is also in the menu bar, with a shortcut.

The Dock icon shows how many updates there are. In Settings you can have Brewski open at login, and keep it as an icon in the menu bar when its window is closed. Both are off at first.

## What you need

- A Mac with Apple silicon (M1 or newer). Brewski doesn't run on Macs with an Intel processor.
- macOS 15 or later
- [Homebrew](https://brew.sh) 7.0.13 or newer. Without it you can only browse, and Brewski says how to get it.

## Install it

1. Download the zip from the [newest release](https://github.com/Giorgosfl/brewski/releases/latest) and open it.
2. Move `Brewski.app` to Applications and open it.

After that Brewski looks for newer versions of itself, as often as you choose in Settings, or when you choose **Check for a Newer Brewski** in the Brewski menu. It only installs one when you click **Update and Restart**.

## What goes over the internet

Brewski has no account, no ads and no statistics of its own.

| When | What | Where |
| --- | --- | --- |
| It is open | Gets the list of apps and tools, and what is installed most. Says nothing about what is on your Mac | `formulae.brew.sh`, Homebrew's website |
| It checks for updates. How often is up to you | Runs `brew update` | Homebrew's servers and GitHub |
| At the same moments | Asks which Brewski is the newest, and downloads it if you say so. Says nothing about you or your Mac | GitHub |
| You install or update something | Homebrew downloads it | Where Homebrew or the makers keep it |
| You press the button for the security check, never by itself | Homebrew sends the web address of the source project and the version of your command-line tools, and nothing about your apps | [OSV.dev](https://osv.dev), run by Google. Sometimes also GitHub, to see whether there is a fix |

Homebrew collects [statistics of its own](https://docs.brew.sh/Analytics) unless you turned that off. Brewski doesn't change that choice.

Your admin password only goes to macOS. Brewski doesn't keep it.

## Build it yourself

You need Apple's Command Line Tools with Swift 6.2 or later. Full Xcode isn't needed.

Build and open the app:

```bash
scripts/run.sh
```

It puts `Brewski.app` in `dist/`. Add `--debug` for quicker rebuilds while working on it.

Make a finished app and a zip of it, without opening it:

```bash
scripts/package.sh
```

They go in `dist/release/`. The version number is in [VERSION](VERSION). [CONTRIBUTING.md](CONTRIBUTING.md#making-a-release) has the rest.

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

## License

[MIT](LICENSE)
