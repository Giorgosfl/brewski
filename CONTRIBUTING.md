# Working on Brewski

Build, test and run commands are in the [README](README.md#build-and-run).

## Layout

| Target | What goes in it |
| --- | --- |
| `BrewskiCore` | Models and logic. No SwiftUI, so all of it can be tested. |
| `Brewski` | The app. Everything is on the main actor by default. |
| `BrewskiCoreTests` | Swift Testing (`import Testing`). XCTest isn't available without Xcode. |

## Who owns which files

Issues 2, 3 and 4 are built at the same time. Each one edits only its own folders. The stubs in them are already connected to Browse, so replacing what is inside a stub is enough.

| Issue | App | Core | Tests |
| --- | --- | --- | --- |
| 2, listing | `Sources/Brewski/Browse/List/` | `Sources/BrewskiCore/Catalog/` | `Tests/BrewskiCoreTests/Catalog/` |
| 3, search | `Sources/Brewski/Browse/Search/` | `Sources/BrewskiCore/Search/` | `Tests/BrewskiCoreTests/Search/` |
| 4, details | `Sources/Brewski/Details/` | none | none |

Everything else is shared: `Package.swift`, `README.md`, this file, `Models/`, `App/`, `Homebrew/` and `Browse/BrowseView.swift`. Don't change shared files from one of these issues. If one has to change, say so in your hand-over instead.

These are the names other folders rely on. Keep them, and add to them freely:

| Owner | Used by others |
| --- | --- |
| 2 | `HomebrewCatalog()`; `CatalogStore`: `init(provider:)`, `items`, `revision`, `lookAlikes`, `load()`, `item(_:)`; `CatalogListView(catalog:items:installed:selection:)` |
| 3 | `SearchModel`: `init()`, `Input`, `text`, `filter`, `results`, `run(over:)`; `.browseSearch(_:)`; `NoResultsView(search:)` |
| 4 | `ItemDetailView(item:showsToken:installed:)` |

How they fit together in `BrowseView`:

1. `CatalogStore` loads the items. It must raise `revision` every time `items` changes.
2. `SearchModel.run(over:)` runs again when the text, filter or `revision` changes, and the previous run is cancelled. It sets `results`, which is `nil` until the first run finishes.
3. `CatalogListView` shows `results`. It also shows the loading, error and out-of-date states, which it reads from `CatalogStore`.
4. `NoResultsView` replaces the list when the catalog has items but `results` is empty.
5. `ItemDetailView` shows the selected item, or a hint when `item` is `nil`.

The switch between All, Apps and Command-line tools is one control. It belongs to issue 3 and already works, so issue 2 doesn't need its own.

## Shared types

All in `Sources/BrewskiCore/Models/`.

- **`CatalogItem`**: one app or command-line tool. Its `id` holds the `kind` and the `token`, because the same name can exist as both. The comments on each property give the matching field in Homebrew's API.
- **`CatalogItem.Notice`**: why something is deprecated or disabled. `reason` is either a Homebrew code such as `fails_gatekeeper_check` or free text, so turn it into plain words before showing it.
- **`CatalogFilter`**: all, apps or command-line tools.
- **`CatalogProviding`**: where the catalog comes from. `savedCatalog(of:)` is the copy on disk, `latestCatalog(of:)` is the newest one. Both return a `CatalogSnapshot`.
- **`SampleCatalog`**: example items that cover every field, including the empty cases.

## Running Homebrew commands

`BrewRunner` and `BrewQueue` are in `Sources/BrewskiCore/Homebrew/`. The one queue is made in `AppDelegate` and handed to `RootView`; pass it on to the views that need it. `homebrew.runner` is `nil` when there is no working Homebrew.

**Anything that changes something goes in the queue.** It runs one command at a time, and the activity area shows it without any extra work.

```swift
guard let runner = homebrew.runner else { return }
let job = queue.add(
    "Install \(item.displayName)",  // plain words, shown as is
    BrewCommand(["install", "--cask", item.token]),
    for: item.id,
    using: runner
)
switch await job.result().outcome {
case .succeeded: break
case .failed(let exitCode): break  // job.output has the full text
case .cancelled: break  // it may be partly done
case .couldNotStart(let message): break
}
```

- `queue.job(for: item.id)` is the running or waiting job for an item. Use it to show progress in a row and to avoid adding the same thing twice.
- `queue.cancel(job)` works for running and waiting jobs. A command that finished anyway reports `.succeeded`.

**Commands that only read use the runner directly**, at any time. Cancelling the task stops them. `read` keeps JSON apart from warnings; `run` gives the text.

```swift
let quiet = ["HOMEBREW_NO_AUTO_UPDATE": "1"]  // otherwise some commands update Homebrew first
let reading = await runner.read(BrewCommand(["info", "--json=v2", "--installed"], environment: quiet))
let plan = await runner.run(BrewCommand(["install", "--dry-run", "--cask", "firefox"], environment: quiet))
```

Good to know:

- Always one argument per array element. `HOMEBREW_NO_ASK` and `HOMEBREW_NO_COLOR` are always set. `environment` is also where `SUDO_ASKPASS` can go.
- There is no terminal and no input: a question gets no answer, and `sudo` fails at once without `SUDO_ASKPASS`.
- Without a terminal Homebrew doesn't report how far a download is, only that it started and finished.
- Cancel sends what Ctrl-C sends. After 10 seconds whatever is left is told to stop, and 2 seconds later ended by force. Programs running as administrator can't be stopped by force.
- Output is limited to about the last 10,000 lines or 2 MB. `omittedLineCount` tells how much is gone.
- Quitting while something runs asks first, then stops it. Closing the window lets it go on.

## What is installed

`InstalledStore` is in `Sources/BrewskiCore/Installed/`. There is one, made in `AppDelegate` and handed to `RootView` as `installed`. Ask it, and don't read the installed list yourself.

```swift
switch installed.state(of: item.id) {
case .unknown: break  // not read yet, or that failed: never treat this as "not installed"
case .notInstalled: break
case .installed(let it):
    it.version  // as Homebrew writes it, "26.15.1_2". `versions` has all of them
    it.isHeld  // pinned
    it.isExtra  // came along, not chosen. Always false for apps: Homebrew doesn't say
    it.item  // name, description, deprecation and so on, also when it isn't in the catalog
}
```

**It reads again by itself** after every job in the queue whatever the outcome, when Brewski becomes active, and when Homebrew is found. For anything else there is `refresh()`.

- Reading takes about half a second, so a job is over slightly before its effect is known. `isCatchingUp` is true in between, without a gap: show a button as busy while `queue.job(for: id) != nil || installed.isCatchingUp`. In code, `await job.result()` and then `await installed.catchUp()`.
- `contents` has everything: `items`, `chosen` and `extras`. It is `nil` until the first good read. A failed read sets `problem` and leaves `contents` alone.
- For names in the output of a command use `contents.item(named:kind:)`. `brew outdated` leaves the source out of app names, and old names can turn up. For catalog items use the `id`.
- The token of something from an unofficial source has the source in it: `someone/tools/thing`. Commands accept that.
- Homebrew leaves items it can't load out of `info --installed`. The store adds them from `brew list`, with little more than a name.
- `looksLike(version:)` is only for display. Go by `brew outdated` to know whether there is an update.
- Lists of items use `CatalogTable`, which only makes the rows on screen. It takes sections with or without a title.

To pretend that things are installed, see the top of `scripts/fake-brew`. In a folder with a link to it as `brew` and an `installed.json`, this shows them. The Try menu can then switch to the `installed.json` in the folder `next`:

```bash
BREWSKI_BREW_PATHS=/some/folder/brew BREWSKI_FAKE_BREW=/some/folder/brew scripts/run.sh --debug
```

## Trying commands

To try commands without touching Homebrew, `scripts/fake-brew` stands in for `brew`. This adds a Try menu, in debug builds only:

```bash
BREWSKI_FAKE_BREW="$PWD/scripts/fake-brew" scripts/run.sh --debug
```

## Things that will catch you out

- **Write `@ViewState`, not `@State`.** In the macOS 27 SDK `@State` is a macro that only full Xcode can expand. `@ViewState` is the same thing under another name (`Sources/Brewski/App/ViewState.swift`).
- `#Preview`, `@Previewable`, `@Entry` and `@Animatable` don't compile for the same reason. Use `scripts/run.sh` to look at a view. `@Observable`, `@Bindable`, `@Binding`, `@Environment`, `@FocusState` and `@AppStorage` are fine.
- The linker warns that some search paths under `CommandLineTools/Developer` were not found. That is harmless.
- `scripts/run.sh` makes an optimised build. Judge speed with that, not with `--debug`.

## Rules

- **Plain words in the interface.** "Apps" for casks, "Command-line tools" for formulae. No Homebrew jargon.
- **Leave Homebrew alone.** Tests and Browse only read. Tests of commands use `scripts/fake-brew`. Nothing may install, remove or update packages before the [checkpoint](https://github.com/Giorgosfl/brewski/issues/5) is confirmed.
