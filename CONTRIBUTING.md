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
| 2 | `HomebrewCatalog()`; `CatalogStore`: `init(provider:)`, `items`, `revision`, `lookAlikes`, `load()`, `item(_:)`; `CatalogListView(catalog:items:selection:)` |
| 3 | `SearchModel`: `init()`, `Input`, `text`, `filter`, `results`, `run(over:)`; `.browseSearch(_:)`; `NoResultsView(search:)` |
| 4 | `ItemDetailView(item:showsToken:)` |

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

## Things that will catch you out

- **Write `@ViewState`, not `@State`.** In the macOS 27 SDK `@State` is a macro that only full Xcode can expand. `@ViewState` is the same thing under another name (`Sources/Brewski/App/ViewState.swift`).
- `#Preview`, `@Previewable`, `@Entry` and `@Animatable` don't compile for the same reason. Use `scripts/run.sh` to look at a view. `@Observable`, `@Bindable`, `@Binding`, `@Environment`, `@FocusState` and `@AppStorage` are fine.
- The linker warns that some search paths under `CommandLineTools/Developer` were not found. That is harmless.
- `scripts/run.sh` makes an optimised build. Judge speed with that, not with `--debug`.

## Rules

- **Plain words in the interface.** "Apps" for casks, "Command-line tools" for formulae. No Homebrew jargon.
- **Leave Homebrew alone.** Tests and Browse only read. Nothing may install, remove or update packages before the [checkpoint](https://github.com/Giorgosfl/brewski/issues/5) is confirmed.
