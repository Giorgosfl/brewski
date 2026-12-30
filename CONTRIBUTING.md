# Working on Brewski

Build, test and run commands are in the [README](README.md#build-and-run).

## Layout

| Target | What goes in it |
| --- | --- |
| `BrewskiCore` | Models and logic. No SwiftUI, so all of it can be tested. |
| `Brewski` | The app. Everything is on the main actor by default. |
| `BrewskiAsk` | A small helper in the app bundle that passes the admin password to `sudo`. Uses only the system's C functions. See [Asking for the admin password](#asking-for-the-admin-password). |
| `BrewskiCoreTests` | Swift Testing (`import Testing`). XCTest isn't available without Xcode. |
| `PretendSudo` | Stands in for `sudo` in tests and trials. In `Tests/PretendSudo/`, and never part of the app. |

## The look

Everything the window is made of is in `Sources/Brewski/Look/`. Use those parts, and no colours, fonts or corners of your own. What can be tested without a window is in `Sources/BrewskiCore/Look/`.

| | |
| --- | --- |
| `Look` | Colours, corners and distances. The colours follow light, dark and Increase Contrast by themselves, in AppKit too with `Look.nsColor(\.text)`. `Palette` says what each is for. |
| `.look(.sectionTitle)` | How text looks. `TextLook` has the list. Give it a colour too if it isn't the usual one. |
| `.buttonStyle(.look(.main))` | Every button. At most one `main` on a screen. `.text` is for words that do something. |
| `ItemIcon` | The picture of an item: its own icon if the app is on this Mac, otherwise its bottle cap. The colour comes from the name and never changes. |
| `StatusLabel`, `HeaderChip`, `CountBadge`, `LevelBadge` | States and facts, always a sign and a word, never only a colour. |
| `SectionTitle`, `.card()`, `NoteBox`, `DetailGroup` with `DetailLine`, `EmptyState` | The parts of a page. |
| `SectionPage` | A section with a plain title: Installed, Updates and Health. What is below the title scrolls. |
| `ItemCard`, `StateCard`, `Tiles` with `Tile` | An item with something to say about it, one thing that matters more than the rest, and facts beside each other. |
| `ShareBar`, `LookSwitch` | What part of the whole is what, and a switch. Not checked is always hatched, never a colour. |
| `HeaderBackground` | The coloured header. White reads on all of it. |
| `.glass(corner:)`, `GlassGroup`, `Segments` | What floats over the content, and only that. Plain on macOS 15 and with Reduce Transparency. |
| `Pour`, `PouringTube` | How far something is, or that something is going on. They stand still with Reduce Motion. |

- **`RootView` puts the window together itself**: a section fills the whole window, and the sidebar and the capsules float over it. A section starts at `Look.Space.content` from the left and leaves `Look.Space.top` free at the top.
- **The smallest window is 860 x 480.** Below `Look.narrow` a page has one column and a lower header.
- **Light and dark** is `AppearanceChoice`, set in Settings. See [Settings](#settings) for a new one.
- **Something drawn in every row of a long list** is made of shapes, not of a `Canvas`. Those took over 200 MB while scrolling.
- `PaletteTests` checks that every text reads on what is behind it. A new colour belongs in there.

To see the other versions in a debug build: `BREWSKI_NO_GLASS=1` is the plain one of macOS 15, and `BREWSKI_OFFLINE=1` acts as if there is no connection.

## Settings

All in `SettingsView`: a `SettingsGroup` with a `SettingLine` for each. The value lives where it is used, and Settings only shows it, so a setting that is also somewhere else is always the same one.

| Setting | Where it lives | Remembered as |
| --- | --- | --- |
| Appearance | `AppearanceChoice` | `appearance` |
| Open at login | `SMAppService.mainApp` | macOS remembers it |
| Keep in the menu bar | `@AppStorage`, in `BrewskiApp` and read by `AppDelegate` | `livesInMenuBar` |
| Check for updates | `UpdateStore.schedule` | `updateSchedule` |
| Tell me when updates are ready | `UpdateNotices.isOn` | `notifiesAboutUpdates` |
| Include all apps that update themselves | `UpdateStore.includesSelfUpdating` | `includesSelfUpdatingApps` |
| Show extras | `@AppStorage`, here and in Installed | `showsExtras` |
| Which Homebrew | `HomebrewModel` | `chosenHomebrew` |

**The notification** is `UpdateNotices`, in `Sources/BrewskiCore/Updates/`. It is off until someone turns it on, and only then does macOS ask for permission. There is one after a check that found something new while Brewski wasn't in front, or had no window open. What was in the window before, or in an earlier notification, isn't new; the versions it knows are remembered. Brewski installs nothing in the background, and only looks while it is open.

To try it without changing what macOS allows, start a debug build with `BREWSKI_NOTIFICATIONS=allow` or `refuse`. It then only writes down what it would show.

## Without a window

With **Keep in the menu bar** on, closing the window doesn't quit. `MenuBarIcon` stays, and `AppDelegate.matchDock()` takes Brewski out of the Dock until there is a window again, but not while something runs: the Dock icon is what asks for attention when the password is needed. `AppDelegate.show(_:)` brings the window back, from the icon as well as from the notification.

- **At login** macOS opens no window, unless there was one the last time. So `startAtLogin()` finds Homebrew and counts the updates, which otherwise the window does.
- **What is installed** is read again every ten minutes then, because nobody comes to the window.
- **The number on the Dock icon** is `UpdateStore.count`. It has to be set again when Brewski comes back in the Dock.
- **The colour** of the number in the sidebar and of the mug is `SecurityStore.worstFixedByUpdates`: the worst problem that an update takes away for certain. Without a security check there is none, and Updates says so.

## A newer Brewski

`OwnUpdater`, in `Sources/BrewskiCore/OwnUpdate/`, asks GitHub for the newest release. By itself it follows `updateSchedule` and only says something when there is a newer version. **Check for a Newer Brewski** in the Brewski menu always gives an answer. Both show in `OwnUpdateBar`, at the bottom of the window.

- Nothing is downloaded before someone clicks. Then the zip has to have the SHA-256 that GitHub gives, and the app in it a whole signature, our identifier, the version it was offered as, and a macOS it needs that this Mac has.
- It is unpacked on the same disk and swapped in one go. A small shell command opens the new one once the old one is gone.
- It never restarts while Homebrew changes something or a question is open. It waits with **Restart** then.
- **Only what the same team at Apple signed gets in.** `OwnRelease.unpack` holds the new app to the designated requirement of the one it replaces, so someone who gets into our GitHub page can't pass on another app. A copy without a certificate, such as 0.9.1 or one from `scripts/run.sh`, has no team to compare with and trusts GitHub. Releasing with another team's certificate would cut off everyone who has Brewski.
- Debug builds only look when asked.

## The menu bar

Everything Brewski can do is in the menu bar. `NavigationCommands` has getting around, `ActionCommands` the rest. Each one opens the same question as its button.

| | |
| --- | --- |
| ⌘1 to ⌘4 | Browse, Installed, Updates, Health |
| ⌘F, ⌘[ | Find, Back |
| ⌘R | Refresh what is on screen. In Updates that is checking for updates |
| ⇧⌘R | Check for Updates |
| ⇧⌘I, ⇧⌘U, ⌘⌫ | Install, update or uninstall what is open or selected |
| ⌥⇧⌘U | Update All |
| ⌘. | Cancel what is running |
| ⌥⌘. | Stop All Updates |

- **A view with a selected item says so with `.chosenItem(item)`.** Otherwise the menu bar doesn't know about it. `BrowseView`, Installed, Updates and Security do it already, the last three with `list.chosen(in: sections)`. Only one view on screen should, and only for a row that is in its list now.
- While a question is open everything in Actions is off, so nothing gets in between.
- In a text box ⌘⌫ deletes text, as everywhere.

## Browse

`BrowseHistory` knows which page is open: the opening page, the whole list, a group or an item, and what is behind it. Results of the search lie over the page that was open. `Navigation` adds the sections and what the menu bar needs.

- `CatalogStore` loads the items and raises `revision` every time they change. Its `guide` knows the groups, other editions, families and names that are used twice. Its `popular` has what is installed most, from Homebrew's public counts. Asking for those sends nothing about this Mac.
- `PickOfTheWeek` has the list of picks. They are written by hand and take turns, one a week.
- `SearchModel.run(over:)` runs again when the text, the filter or `revision` changes, and the run before is cancelled.
- `ListPage` is the whole list, a group or the results. `CatalogTable` makes only the rows on screen. It stays alive under the page of an item, so going back finds it as it was.
- `ItemPage` is the page of an item in Browse. Every list in the app leads there. `Navigation.open` remembers the section it came from, and Back returns to it.

## Shared types

All in `Sources/BrewskiCore/Models/`.

- **`CatalogItem`**: one app or command-line tool. Its `id` holds the `kind` and the `token`, because the same name can exist as both. The comments on each property give the matching field in Homebrew's API.
- **`CatalogItem.Notice`**: why something is deprecated or disabled. `reason` is either a Homebrew code such as `fails_gatekeeper_check` or free text, so turn it into plain words before showing it.
- **`CatalogFilter`**: all, apps or command-line tools.
- **`CatalogProviding`**: where the catalog comes from. `savedCatalog(of:)` is the copy on disk, `latestCatalog(of:)` is the newest one. Both return a `CatalogSnapshot`.
- **`SampleCatalog`** (in the tests): example items that cover every field, including the empty cases.

## Running Homebrew commands

`BrewRunner` and `BrewQueue` are in `Sources/BrewskiCore/Homebrew/`. The one queue is made in `AppDelegate`. Views get it as `changes.queue`, see [Changing something](#changing-something). `homebrew.runner` is `nil` when there is no working Homebrew.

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
- `retry:` opens the question about the same thing again, for Try Again after a failure. It never starts anything itself.
- `decide:` is for a job that has to look once more at the last moment. It runs when it is the job's turn and gives the command, or `nil` to leave it. The job then ends as cancelled, without output. Only read in there.

**Commands that only read use the runner directly**, at any time. Cancelling the task stops them. `read` keeps JSON apart from warnings; `run` gives the text.

```swift
let quiet = ["HOMEBREW_NO_AUTO_UPDATE": "1"]  // otherwise some commands update Homebrew first
let reading = await runner.read(BrewCommand(["info", "--json=v2", "--installed"], environment: quiet))
let plan = await runner.run(BrewCommand(["install", "--dry-run", "--cask", "firefox"], environment: quiet))
```

Good to know:

- Always one argument per array element. `HOMEBREW_NO_ASK` and `HOMEBREW_NO_COLOR` are always set.- There is no terminal and no input: a question gets no answer, and `sudo` fails at once. Only jobs in the queue that someone started can ask for the [admin password](#asking-for-the-admin-password). `SUDO_ASKPASS` in `environment` is ignored.
- Without a terminal Homebrew doesn't report how far a download is, only that it started and finished.
- Cancel sends what Ctrl-C sends. After 10 seconds whatever is left is told to stop, and 2 seconds later ended by force. A step that runs as administrator can't be stopped: the job stays on "Stopping…" until it is done, so nothing else starts meanwhile. Only quitting doesn't wait for it.
- Output is limited to about the last 10,000 lines or 2 MB. `omittedLineCount` tells how much is gone.
- Quitting while something runs asks first, then stops it. Closing the window lets it go on.
- `isRoutine: true` is for a job that changes nothing that is installed and may start by itself. Looking for updates and Homebrew's check of itself are such jobs. They aren't in the activity area unless something waits for them or nothing is heard from them, leave no trace, and quitting doesn't ask about them. Before a dry run, `await queue.routineJobsDone()`: the check could change what the dry run is about.

## Finding Homebrew

`HomebrewModel` is in `Sources/BrewskiCore/Homebrew/`. There is one, made in `AppDelegate`. Its `runner` is `nil` while no Homebrew can be used, so everything that needs one asks for it again each time and never keeps it.

| `status` | |
| --- | --- |
| `nil` | The first look isn't over |
| `.found` | It works. `installation` has the place and the version |
| `.missing(checked:)` | Not in any of the places |
| `.notWorking(executable:, trouble)` | It is there, but `.noAnswer`, `.couldNotStart`, `.error`, `.notHomebrew` or `.tooOld` |

- **It looks again by itself** after every job and when Brewski becomes active. That shows nothing unless something changed. A Homebrew that worked gets a second look after 2 seconds before Brewski believes it is broken, because `brew update` in a terminal replaces its files. `refresh()` is for when someone asks.
- **The oldest that can be used is 7.0.13** (`BrewInstallation.oldestUsable`), the first with `brew uninstall --dry-run`. Raise it when something Brewski can't do without needs a newer one. A Homebrew that doesn't know its own version is used.
- `HomebrewGate` is around every section. It shows what to do instead of the section, or a bar above it when there is still something to see. A new section needs nothing for that. Browse goes on without Homebrew.
- **All words are in `HomebrewHelp`**, with the steps as data: a website, a command to copy, looking again, or Homebrew's check of itself. **Brewski never gets or runs Homebrew's installer, and has no button that runs a suggested command.**
- **Choosing another place runs what was chosen.** `choose(_:)` only takes a program called `brew` that answers `--version` as Homebrew does, and otherwise leaves everything as it was and sets `refusal`. `HomebrewPlaceView` says beforehand that it is run. It has everything it needs, so a Settings window can show it as it is.
- Another Homebrew has other things installed. `InstalledStore` and `UpdateStore` forget what they knew then. A new store has to do the same.

To try it, make a folder with a link to `scripts/fake-brew` as `brew`, and start with [both variables](#what-is-installed) set to that link. **Remove the link and Homebrew is gone; put it back and it is there again.** Go to another app and back, or press Check Again. Write `breaks`, `tools-missing`, `no-access`, `silent` or `garbled` in a file `version-case` next to the link and it is broken, or an old version in `version` and it is too old. A choice made this way is remembered apart from the real one.

## Homebrew's check of itself

`Doctor` is in `Sources/BrewskiCore/Doctor/`. Views get it as `changes.doctor`. `check()` runs `brew doctor`, which only looks, as a routine job. `DoctorReport` is what came of it.

- **"Everything is fine" is only for when Homebrew says so.** It ends with an error whenever it finds anything, also something harmless, so the exit code says nothing. An answer Brewski doesn't know is `.unclear`, and one that stops halfway is never called harmless.
- `KnownFinding` puts the findings people really meet into plain words. **Everything else is shown in Homebrew's own words**, never left out, and everything it said can be opened below. A finding that is worded differently one day becomes such an unknown one, and nothing worse happens.
- To add one, take the words from `diagnostic.rb` in Homebrew's source, and add an example to `DoctorSamples`. Never use the answer of your own Mac: it has your folders and your apps in it.
- Commands are shown with a Copy button, and only those that a known finding expects.

Words in a file `doctor-case` next to `scripts/fake-brew` make it find things or go wrong: see its top.

## What is installed

`InstalledStore` is in `Sources/BrewskiCore/Installed/`. There is one, made in `AppDelegate`. Views get it as `changes.installed`. Ask it, and don't read the installed list yourself.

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
- Homebrew leaves items it can't load out of `info --installed`, such as those from a [source that isn't approved](#unofficial-sources). The store adds them from `brew list`, with little more than a name. `it.source` says where something comes from and whether that is approved.
- Lists of items use `CatalogTable`, which only makes the rows on screen. It takes sections with or without a title, and a `TableBlock` for anything in between that isn't a row. Give a block a height if there can be many. `CatalogRow.Purpose` says what a row is for.

To pretend that things are installed, see the top of `scripts/fake-brew`. In a folder with a link to it as `brew` and an `installed.json`, this shows them. The Try menu can then switch to the `installed.json` in the folder `next`:

```bash
BREWSKI_BREW_PATHS=/some/folder/brew BREWSKI_FAKE_BREW=/some/folder/brew scripts/run.sh --debug
```

## What is outdated

`UpdateStore` is in `Sources/BrewskiCore/Updates/`. Views get it as `changes.updates`.

| | |
| --- | --- |
| Get the newest list | `brew update` |
| What is outdated | `brew outdated --json=v2 [--greedy-auto-updates]`, with `HOMEBREW_NO_AUTO_UPDATE=1` |

- What is outdated is read along with every read of `InstalledStore`. That needs no internet and is about the list Homebrew already has.
- **Only `check()` gets a newer list.** Brewski does that by itself when it finds Homebrew, becomes active or shows Updates, and otherwise looks every 10 minutes whether it is time, but only if the last good check is longer ago than `schedule` says (6 hours at first) and the last attempt more than 30 minutes, and never while a question is open or something is in the queue.
- If a check fails, the old answer stays and `checkProblem` says why. If a read fails, that is `readProblem`.
- `count` leaves out what is held, `items` doesn't. Versions are compared as Homebrew writes them: `26.15.1_2` to `26.15.1_3` is a real update.
- **Apps that update themselves:** since version 7 Homebrew lists those by itself if it can see on disk that they are old. `includesSelfUpdating` adds the rest, which Homebrew can't tell about. It is off by default, remembered, and used for the list, the count, the dry run and the update alike.
- `brew update` also renames what Homebrew renamed, and after a big macOS update it can reinstall `pkgconf`. That can't be turned off.

**Starting Brewski can run `brew update`.** A debug build only does that by itself when `BREWSKI_BREW_PATHS` is set. An optimised build ignores that variable and always uses the real Homebrew, so don't start one to try something out.

## Known security problems

`SecurityStore` is in `Sources/BrewskiCore/Security/`, the views are in `Sources/Brewski/Health/Security/`. Views get it as `changes.security`.

| | |
| --- | --- |
| Look | `brew vulns --json`, with `HOMEBREW_NO_AUTO_UPDATE=1` |
| Who gets asked | OSV.dev, run by Google: source addresses and versions of the tools. GitHub, in some cases, about fixes |

- **Only `scan()` does it, and only the button calls that.** It sends something out, so Brewski never does it by itself. What is sent is in `SecurityPrivacy`. Change that when Homebrew changes.
- **The exit code says little.** It is 1 when something was found, when something couldn't be looked at and when it failed. `SecurityAnswer` decides: it can only be made from an answer that has every field and doesn't contradict itself. Anything else is a failed scan. The old result then stays, with its own date.
- **What wasn't checked is never called safe.** That is what Homebrew skipped, couldn't read or only looked up in its newest version, all apps, and what was installed or changed since. `SecurityReport` matches the last scan with what is installed now, by name and version. If Homebrew's count is lower than it should be, the coverage line says how many are missing.
- A scan runs beside the queue, so changes can go on. What is installed is read before and after. What isn't the same both times, or had a job in between, counts as not checked. It does wait for a `brew update` that is going on.
- The last good result is in `Caches/<bundle identifier>/Security/security.json`. A file that can't be read counts as never checked. Raise `SavedSecurityScan.format` when what is in it changes.

**Whether an update helps** is `SecurityFix`. It says yes only if that is certain from the version numbers in `fixed_versions`. A fix in 3.1.8 doesn't have to be in 3.2.0, which may have come out earlier, so then the answer is "not known". `ReleaseNumber.comesAfter` has the rule. Commits in that list are never shown as versions.

To try it, put a `vulns.txt` in a folder as in [What is installed](#what-is-installed). A word in `vulns-case` makes the whole scan slow or go wrong. The top of `scripts/fake-brew` explains both.

## What is being phased out

`PhasingOutStore` is in `Sources/BrewskiCore/PhasingOut/`, the views are in `Sources/Brewski/Health/PhasingOut/`. Views get it as `changes.phasingOut`. It asks Homebrew nothing: everything is in what is installed and in the catalog.

- **`report` is `nil` while what is installed isn't known.** Never show "nothing found" then, or after a read that failed.
- **`NoticeWording` has all the words** about something deprecated or disabled: a title, the reason, the dates and the replacement. Every place that shows them uses it.
- **Dates:** something deprecated can have a `disable_date` that is still to come. That is what Homebrew plans, and it is in `Notice.plannedEnd`. Without one, Homebrew usually waits 12 months, and the text says that this is an estimate. Once that day has passed it isn't mentioned any more.
- **Gone from Homebrew's list** counts as unavailable, but only if it is certain: Homebrew itself reads it from the copy kept with the install (`InstalledItem.knowledge`), that copy says it came from the official list, and it isn't in our catalog either. Anything Homebrew has no current information about is named as unclear.
- What needs something is `entry(_:)?.neededBy`. With anything in there, Health offers no Uninstall button.

**To open the details page of something** from anywhere in the window, use `@Environment(\.openPage)` and call `openPage?(id)`. It goes to Browse, and Back returns to where it was called. It is `nil` in sheets and in rows. `SuggestedReplacement` says whether there is a page to open, and `ItemNotice` is the finished warning with that button.

To try it, put things with `deprecated`, `disabled` and the fields next to those in the `installed.json` of a folder as in [What is installed](#what-is-installed).

## Adding something to Health

Add a case to `HealthArea` and a view to `HealthView`. The switch between the areas appears by itself. The lists are a `CatalogTable` whose sections have their own `purpose` or are made of blocks, so only the rows on screen are made. These parts are for every area:

| | |
| --- | --- |
| `InstalledUnknownView` | For when nobody knows what is installed. Say what can't be told without it. |
| `ItemCard`, `StateCard`, `Tiles` | See [The look](#the-look). |

**Health only has a number in the sidebar after a security check found something.** What is being phased out can stay for months with nothing to do, so that never counts. Without a check, or when it found nothing, there is no number and no word: that would seem to say that all is well. `SecuritySummary` decides.

## Changing something

`RootView` hands one value, `changes`, to Browse, Installed, the lists and the details page. It holds the queue, what is installed, what is outdated, the known security problems, what is being phased out, the `Installer`, the `Uninstaller`, the `Updater` and the `Cleaner`. A new kind of change gets a line in `Changes.swift` and is then available everywhere. `changes.activity(of: id)` is what is happening to an item now, whatever kind of job it is.

These parts are meant for every kind of change. The logic is in `Sources/BrewskiCore/Changes/`, the views are in `Sources/Brewski/Changes/`:

| | |
| --- | --- |
| `item.id.kind.brewOption` | `--cask` or `--formula`. Always pass it. |
| `DryRun` | Reads what `install` and `upgrade` print with `--dry-run`. `nil` if there is anything in it that it doesn't know. `uninstall` prints something else, which `UninstallDryRun` reads. |
| `ChangePart` | One thing a change affects besides the item itself, looked up in the catalog and in what is installed. |
| `[String].asList` | "a, b, and c". With more than four, three names and "5 more". |
| `BrewProblem` | The failures Brewski has words for, each with a next step. See [When something goes wrong](#when-something-goes-wrong). |
| `JobReport` | What became of a job, in plain words. Give `queue.add` a `report` closure and the activity area shows it. |
| `ConfirmationSheet` | The question before anything changes, with a `SheetMark` for what it is about. Return only confirms `.confirm`. `.confirmRemoval` is for what can't be undone, `.confirmDeliberately` for what someone has to read first, `.close` for a sheet that asks nothing. |
| `SheetParts.swift` | What goes in such a question: labels, lines, boxes, a checkbox, waiting, and what to do about a problem. |
| `BrewSteps` | Which step an install or update is at, only from the headings Homebrew really prints. `nil` when they don't say, and then the tube just moves. Never guess. |
| `WordsOnDemand`, `HomebrewWords` | What Homebrew said, with a Copy button. The first one shows it after a click. |
| `Trouble` | A problem with something that isn't a job: what to say, and everything Homebrew said. `TroubleNote` shows it above a list, `TroubleView` in the place of one. `WordsButton` shows only what Homebrew said. |
| `PartList` | The list in such a question, in one or more groups. Takes `ChangePart`s, or any `Row`. Only the rows on screen are made. |
| `BusyMark` | Waiting, Working and so on, instead of a button. |
| `Remedy` | What Brewski can do about a problem: open a page in System Settings, look at a source, go to Cleanup, check for updates, or ask whether to uninstall what is in the way. `RemedyButton` shows it, next to Try Again. It never does something that can't be undone without the usual question. |
| `SlowNote` | Goes next to every spinner that waits for Homebrew. After 30 seconds it says that this takes long. |

### Installing

1. `installer.state(of: item)` decides between a button, a mark and nothing. "Not known yet" never looks like "not installed".
2. `installer.ask(about: item)` runs `brew install --dry-run`, and `InstallSheet` shows the `InstallAnswer`. If Brewski can't make sense of it, it shows Homebrew's words and claims nothing.
3. `installer.confirm()` adds the job. Afterwards `JobReport` compares with what is really installed, because Homebrew's word isn't enough.

Things Homebrew does that you wouldn't expect:

- **`brew install someone/tools/thing` without a terminal approves that source, without asking.** The dry run doesn't: it fails if the source isn't approved. So an install may only follow a dry run that worked.
- The dry run says nothing about disabled items, so Brewski refuses those itself.
- Installing can also upgrade the item, and clean up old files and extras nobody needs. `BrewCommand.install` turns both off.
- Never use `--force`: it replaces what someone put there on their own. `--adopt` is only for [an app that is already there](#an-app-that-is-already-there).

### Uninstalling

1. `uninstaller.state(of: item)` decides about the button, as for installing. If the last read of what is installed failed, that is "not known", so there is no button.
2. `uninstaller.ask(about: item.id)` runs `brew uninstall --dry-run`, reads what Homebrew wrote down about an app (`AppRecord`), and `UninstallSheet` shows the `UninstallAnswer`. **If Brewski can't make sense of the dry run, it doesn't uninstall.** Installing is less strict.
3. `uninstaller.confirm()` adds the job. If that worked and the item is really gone, the extras from the question go in a second job, by name.

| | |
| --- | --- |
| Look | `brew uninstall --dry-run --cask\|--formula <name>` |
| Uninstall | `brew uninstall [--zap] --cask\|--formula <name>`, with `HOMEBREW_NO_AUTOREMOVE=1` |
| Its extras | `brew uninstall --formula <extra> <extra>`, with `HOMEBREW_NO_AUTOREMOVE=1` |

Never `--force` or `--ignore-dependencies`, and never `unpin` without asking.

Things Homebrew does that you wouldn't expect:

- By itself, a real uninstall works out again which extras nobody needs, and that can be more than the dry run said. That is why this is off and the extras go by name.
- For an app, the dry run says only its name, also with `--zap`. What goes is in the `Caskroom` folder: in `.metadata/<version>/<time>/Casks/<name>.json`, or in `.metadata/INSTALL_RECEIPT.json`. The uninstall uses those too. `brew info` describes the newest version, which can differ, so it is only used when neither is there.
- That record says what Homebrew will look for, not what is on this Mac. Names can have `*` in them, and what a script or an installer package does can't be listed. `UninstallPlan+Wording.swift` says so in the question.
- With several versions only the one in use goes.
- `--zap` deletes the settings after the app. If macOS refuses that, the app is gone but Homebrew still calls it installed.

### Updating

1. `updater.state(of: id)` decides about the button. `updater.ask(about:)` and `updater.askAboutAll()` find out what would change (`UpdateInquiry`), and `UpdateSheet` shows the `UpdateAnswer`. As for uninstalling, **if Brewski can't make sense of the dry run, it doesn't update.**
2. `updater.confirm()` adds **one job per item**, also for Update All. So each has its own result, one that fails doesn't stop the others, and `stop()` leaves the ones that wait as they were.
3. `updater.results` has what became of each, by what is really installed afterwards. Updating one item again leaves the results of the others there.

| | |
| --- | --- |
| Look | `brew upgrade --dry-run --formula\|--cask <name>...` |
| What an app needs | `brew info --json=v2 --cask <name>...`, then `brew install --dry-run --formula\|--cask <missing>...` |
| Update | `brew upgrade --formula\|--cask <name>` |
| Hold, and stop that | `brew pin\|unpin --formula\|--cask <name>`. No question, because it can be undone |

With the option for apps that update themselves, `--greedy-auto-updates` goes with every `--cask` one of `upgrade`. All of `upgrade` and `install --dry-run` run with:

- `HOMEBREW_NO_AUTO_UPDATE=1`, or the newest version could be another one than was confirmed.
- `HOMEBREW_CLEANUP_PERIODIC_FULL_DAYS=36500`. Once a month Homebrew otherwise cleans up everything along with an update.
- `HOMEBREW_NO_AUTOREMOVE=1`, in case it cleans up anyway: not the extras nobody needs.

What stays on, because turning it off could leave things broken or piling up, is in the question:

- **The old versions of what is updated go.** `HOMEBREW_NO_INSTALL_CLEANUP` would keep them all.
- **What uses an updated tool and is outdated too is updated along with it.** Never set `HOMEBREW_NO_INSTALLED_DEPENDENTS_CHECK`: those could stop working. At the last moment Homebrew leaves out what works with the new version as it is, so the question says "may".
- **What stops working with a new version is installed again.** Only after updates from unofficial sources, and Homebrew finds out afterwards, so the question can only say that it may happen.

Things Homebrew does that you wouldn't expect:

- One dry run isn't enough. It names what is updated along with a tool, but not what that needs in turn. `UpdateInquiry` asks again with those names until nothing new turns up. For apps it leaves out everything that comes along.
- One thing that can't be updated makes the whole dry run fail. Then each is asked about by itself, and the question lists what is left out.
- The dry run mentions a tool that is no longer offered, but the real update refuses it.
- As for installing, `brew upgrade someone/tools/thing` approves that source without asking. The dry run doesn't, so an update may only follow a dry run that worked.
- An app that is open is closed and opened again, if its record in Homebrew says how. Else it stays open on the old version. See [Apps that are open](#apps-that-are-open).
- If updating an app fails, Homebrew puts the old version back. Not when it is stopped halfway, so the report then says that parts may be missing.
- A held app that updates itself can still do that. Homebrew only leaves it alone itself.

### Cleaning up

`Cleaner` is in `Sources/BrewskiCore/Cleanup/`, the views are in `Sources/Brewski/Health/Cleanup/`. Views get it as `changes.cleaner`. There are two kinds, each with its own preview, question and job: tools nothing needs any more, and old versions and downloads.

1. `cleaner.look()` makes both previews (`CleanupAnswer`). It runs when the area is opened, and after a job while it is open. Nothing is looked up otherwise. **If there is one line Brewski doesn't know, there is no button**, only Homebrew's words.
2. `cleaner.ask(_:)` opens the question, `cleaner.confirm()` adds the job.
3. When it is the job's turn there is a new preview. If that `goesFurther(than:)` what was confirmed, nothing is removed and the question shows the new one. Something that disappeared in the meantime is fine.
4. `cleaner.results` has what is really gone: for files by looking on the disk, for tools by what is installed.

| | |
| --- | --- |
| Look | `brew cleanup --dry-run`, `brew autoremove --dry-run` |
| Clean up files | `brew cleanup`, with `HOMEBREW_NO_AUTOREMOVE=1` |
| Uninstall tools | `brew uninstall --formula <name>...`, with `HOMEBREW_NO_AUTOREMOVE=1` |

Never `--prune` or `--scrub`, and never a real `autoremove`. Brewski deletes no files itself.

Things Homebrew does that you wouldn't expect:

- **`brew cleanup` can't be told what to remove.** It works that out again, so between the last preview and its own look there is a moment in which something else can become removable. The result names whatever went without having been confirmed. For tools there is no such gap, because they go by name.
- `brew cleanup` also uninstalls the tools nobody needs, unless `HOMEBREW_NO_AUTOREMOVE` is set.
- **The preview leaves things out.** Downloads that no link leads to go too: `ForgottenDownloads` finds those, and they are in the list. Lock files, `.DS_Store` files and a few databases of its own aren't, so the question says that in words.
- It removes a link first and the download it leads to only at the end. Stopped in between, the download stays, and the next preview doesn't mention it.
- It says "Removing" before it does so. The last one may be only partly gone.
- Of old files in a folder it only says how many. The folder stays, so there is only Homebrew's word for it.

### Unofficial sources

Homebrew loads nothing from a source that isn't its own until someone approves it with `brew trust`, because from then on it runs code from it. `SourceApprover` does that, in `Sources/BrewskiCore/Approval/`. Views get it as `changes.approver`.

1. `approver.ask(about: item, thenGoOn:)` opens a question of its own: the exact name, the address as Homebrew has it, and what approving means.
2. `approver.approve()` looks once more at its turn. If the source has another address by then, nothing is approved. Afterwards it reads back whether it really is approved.
3. `thenGoOn` opens the question about what someone wanted to do again. It never does it.

| | |
| --- | --- |
| Look | `brew tap-info --json <user>/<source>`, `brew trust --json=v1` |
| Approve | `brew trust --formula\|--cask <user>/<source>/<name>` |
| Take that back | `brew untrust --formula\|--cask <full name>`, or `brew untrust --tap <source>` if all of it was approved |

- **Never approve as a part of something else, and never with Return.** That is what `.confirmDeliberately` is for.
- **Only one thing, never a whole source.**
- **Names come from what Homebrew prints, so don't trust them.** `UnofficialItem` and `SourceName` can only be made from names that fit a strict pattern. They can't start with `-`.
- Uninstalling works without approval.
- Without approval there are no updates and no security check, and Homebrew leaves the tool out without a word. Brewski names it in Installed, Updates and Health. It also keeps clean-up from removing what only such a tool needs.

### Apps that are open

`OpenApps` knows what is open, by where the app is or its bundle identifier, never by its name. `UninstallPlan` and `UpdatePlan` say what Homebrew will do with an app (`AppUse.Handling`), from what it wrote down about it:

| | |
| --- | --- |
| `.asked` | Homebrew asks it to quit, waits 10 seconds and **goes on anyway**. |
| `.forced` | It is ended without being asked. So Brewski doesn't start while it is open. |
| `.left` | Nothing. It stays open on the old version, or without its files. |
| `.brewski` | It is Brewski itself. Homebrew doesn't quit an app it runs in, so the question says to open Brewski again afterwards. |

The question offers to quit it first, in the normal way, so the app can ask about unsaved work. **Never force an app to quit.** If it is still open after 10 seconds the question says so, and nothing starts by itself.

### An app that is already there

If an app from the question is already on this Mac and Homebrew didn't put it there, the question becomes "Let Homebrew look after it?", and uses `--adopt`. The app stays as it is. `ExistingApp` compares first: unless the app updates itself, Homebrew refuses when the version differs, so then there is no button but advice. `--adopt` also counts for everything that comes along, so it is only used if every app in the way was in the question. That is checked again at the job's turn.

### Permission to change other apps

macOS asks for App Management, and sometimes Full Disk Access. What `brew` does counts as done by Brewski, so Brewski is what has to be turned on. Whether that works without reopening Brewski isn't known, so the text mentions both.

### When nothing is heard

Some things can wait without a word: a download that stalls, another Homebrew that is approving something, or a question that macOS shows behind the window. A job without output for 3 minutes has `quietTime`, and the activity area says so. Time spent on the password doesn't count, nor time asleep. It isn't called a problem, because a big build is silent too, and **nothing is ever cancelled by itself**. Reading what is installed has the same after 1 minute (`InstalledStore.isTakingLong`), and questions have `SlowNote`.

## When something goes wrong

Everything that can fail says the same about the same problem: what is wrong, what someone can do, and where possible a button for that. What Homebrew said is one click away and can be copied. This holds for jobs, for the questions before them, and for reading what is installed, looking for updates, the security check, the clean-up preview and the catalog.

What to say is in `BrewskiCore`, how it looks is in the app. A view gets a `JobReport` (`message`, `advice`, `remedy`) and a `BrewOutput`, and knows nothing about problems.

| | |
| --- | --- |
| `BrewResult.cause`, `BrewResult.problem` | For a job that didn't work. Both are `nil` if it did, whatever it printed. |
| `Trouble(reading)` | For a command that only reads. |
| `Trouble(loadingCatalog:)` | For the catalog, which doesn't come from Homebrew. |
| `BrewProblem(ahead:)` | For a dry run that went well, but mentions what will be in the way. |
| `CopyableWords` | The text behind Copy: the command, the versions and the whole output. |
| `Privacy` | Takes the home folder, the user name, passwords in addresses and tokens out of it. |

To add a problem: a case with its words in `BrewProblem.swift`, a rule in `BrewProblem+Rules.swift`, and a line in `MoreProblemsTests` with **the words from Homebrew's source**, not made-up ones. A test fails if a case has no such line, or if its words aren't plain. Then:

- **The order of the rules counts.** The cause comes before what it led to: a full disk before a failed download.
- `Statements` knows who said a line: Homebrew's error, a warning, `curl`, or the log of a build. A warning only counts if there is no error, and something that was tried again doesn't count at all. A build log can say anything, so only a full disk is believed there.
- If it isn't recognised, Homebrew's own error is shown. Never guess, and never leave the output out.
- `advice` isn't optional. If there is nothing someone can do, say who can.

What is copied may end up on a website. If Homebrew turns out to print another kind of secret, add it to `Privacy.secrets` with a test, and check in `whatStays` that names like `python@3.13` survive.

`scripts/fake-brew` can fail in all these ways, for example with `disk-full` in `case-<name>`. Its top has the list. Debug builds copy to a clipboard of their own with `BREWSKI_PASTEBOARD=some-name`.

## Asking for the admin password

Some apps can only be installed, updated or uninstalled with `sudo`. Homebrew calls that itself, for single steps, and passes `-A` when `SUDO_ASKPASS` is set. `sudo` then runs that program and reads the password from its output. Ours is `BrewskiAsk`. It asks the app over a private connection, and the app shows the box.

A new kind of change gets all of this by using the queue. What it has to do itself:

- Say so in the question if it is known beforehand: `PasswordNeed.text(for:account:)`. `.certain` if Homebrew always asks, `.probable` if it depends on what it finds, and nothing if nobody knows. `AppDescription` finds it for installing and updating, `UninstallPlan` for uninstalling.
- With `.certain` and a standard account, don't start: `PasswordNeed.refusal(for:)`.
- Use `BrewResult.stoppedText` in the report of a job that was cancelled, and `BrewResult.cause` when it failed.

| | |
| --- | --- |
| `BrewskiAsk` | What `sudo` runs. Passes on the question and the password. |
| `PasswordHelper` | Where that is, and the signature by which the app recognises it. |
| `PasswordDesk` | The connection of one job, with all the checks. |
| `PasswordRequest` | One question. `BrewJob.passwordRequest` is the one that is open. |
| `Secret` | The password, until it is passed on. |
| `PasswordBox` | The box. An AppKit sheet, because it also has to come up on top of another question, and without a window. |
| `Account` | Whether whoever is logged in is an administrator. |

Things `sudo` and Homebrew do that you wouldn't expect:

- **`sudo` asks for the password of whoever is logged in**, not for that of an administrator. So on a standard account no password works, and there is no box.
- `sudo` gives three tries. After a failed install Homebrew puts things back, and that can call `sudo` again. By then three were wrong, so that isn't asked any more: more wrong ones could lock the account.
- `sudo` remembers the password for 5 minutes, but without a terminal only for calls from the same parent process. So Homebrew's own steps ask once, a script of an installer can ask again, and the next job always does. Homebrew also makes `sudo` forget it before the first step.
- Touch ID for `sudo`, if someone set that up, comes before the password. Then there is no box.
- Someone's own `SUDO_ASKPASS` in Homebrew's `brew.env` wins from ours. Then that program asks.
- Homebrew only passes on a few environment variables, so nothing else can be handed to the helper that way.

### What this protects against, and what it doesn't

**Worth protecting:** the password itself, and the box. Someone who sees the box must be able to trust that it belongs to the job they started.

| Rule | How |
| --- | --- |
| The password isn't kept or shown anywhere | It goes from the box to `BrewskiAsk` to `sudo`, and nowhere else. `Secret` holds it, can't be printed, and is wiped after use. |
| `brew` never runs as administrator | Only Homebrew decides which steps need `sudo`. Brewski never calls it. |
| Only for a job someone started, while it runs | `BrewQueue` opens a `PasswordDesk` for such a job and closes it when the job ends or is cancelled. Routine jobs, previews and everything else that reads have none, and `SUDO_ASKPASS` is taken out of their environment. |
| Nothing else gets the box or the password | See below. Everything that doesn't pass is turned away without a word, and nobody sees a box. |

`PasswordDesk` is a socket in a folder that only this user can open, new for every job. For each connection the app itself checks, before it shows the box and again before it hands over the password:

1. It knows the job's key, 32 random bytes from a file in that folder. This keeps out sandboxed apps and other accounts.
2. It is the `BrewskiAsk` that came with this copy of Brewski: macOS compares the signature of the running program. The connection says which process it is in a way that can't be forged or reused.
3. The program that started it is `/usr/bin/sudo`, running as administrator. So the password can only go into `sudo`.
4. That `sudo` was started by the job, directly or through others.
5. No other question is open.

**Not protected against:**

- **A program that runs as you and is out for your password.** It can draw a box that looks like ours, or change Brewski itself. No app can prevent that. What it can't do is use Brewski for it.
- **What the job itself runs.** An installer that calls `sudo` on its own makes the box appear too, just as it would ask in Terminal. The same goes for a program that changed Homebrew's own files, which belong to you. So the box only says which job it is for, not that every step is harmless.
- **Traces in memory.** `Secret` wipes its own copy. macOS makes others while someone types, and Swift can't wipe those. They are gone when Brewski quits at the latest.
- **A debugger on a debug build.** `scripts/run.sh` signs `BrewskiAsk` so that no other program can get into it. The one in `.build` isn't signed like that. The app itself isn't either, because that could change what macOS lets it do with other apps.
- **An administrator of this Mac**, who can look into every process.

## Trying commands

To try commands without touching Homebrew, `scripts/fake-brew` stands in for `brew`. This adds a Try menu, in debug builds only:

```bash
BREWSKI_FAKE_BREW="$PWD/scripts/fake-brew" scripts/run.sh --debug
```

**To try installing, uninstalling, updating or cleaning up, always set both variables to the pretend one**, as in [What is installed](#what-is-installed). With only `BREWSKI_FAKE_BREW`, the buttons use the real Homebrew. In such a folder all of it works and changes only files in there. `newest.txt` says which versions are the newest. Files `version-case` and `doctor-case` make Homebrew itself broken. Files called `case-<name>` (installing), `uninstall-<name>`, `upgrade-<name>` and `update-case` make it bring extras, take long or go wrong. `leftovers.txt` and `unneeded.txt` say what can be cleaned up, and `cleanup-case` makes that go wrong. `sources.txt` and `approved.txt` are for unofficial sources. A folder `Caskroom` next to the folder with `brew` holds what Homebrew wrote down about apps. Give a copy for trying things out a bundle identifier of its own, or it shares its settings with the real one. The top of `scripts/fake-brew` has the list. An optimised build ignores both variables.

**The admin password** works there too, with `Tests/PretendSudo` and a password you made up. **Never use a real password, and never run the real `sudo` for a test, not even `sudo -n`:** wrong tries are logged and can lock the account. With `BREWSKI_BREW_PATHS` set, a debug build only knows the link `sudo` next to that `brew`, and asks nothing without one.

```bash
ln -s "$PWD/.build/debug/PretendSudo" /some/folder/sudo
printf %s 'made up' | shasum -a 256 | cut -c1-64 >/some/folder/sudo-password
echo password >/some/folder/case-zoom
```

`BREWSKI_STANDARD_ACCOUNT=1` shows what a standard account gets to see. `BREWSKI_QUIET_AFTER=5` makes Brewski say after 5 seconds that nothing is heard; "Say Nothing for a Long Time" in the Try menu is for that. `scripts/find-password` looks for a made-up password in files and in the system log.

## The app bundle, the version and the icon

`scripts/bundle.sh` makes the bundle for both `scripts/run.sh` and `scripts/package.sh`. Change it there, not in one of the two.

- **The version** is in the file `VERSION` and nowhere else. The oldest macOS comes from `Package.swift`.
- **The SDK stamp.** Swift Package Manager stamps programs as built with the oldest macOS they run on, and then newer ones draw the old controls. `bundle.sh` tells the linker the real SDK. A plain `swift build` still has the old stamp, so judge how things look only in a bundle. `vtool -show-build <program>` shows it.
- **Signing.** Helper first, then the app, and nothing in it may change after that. `BREWSKI_SIGN_IDENTITY` says who signs it. Without it the signature is only good for this Mac. With it, the app gets the one permission in `scripts/Brewski.entitlements`: without that, macOS doesn't let Homebrew quit an open app before it updates or uninstalls it.
- **`package.sh` leaves other copies alone.** It works in `dist/release/` and stops if the app in there is open.
- **The icon** is drawn by `icon/draw-icon.swift`, every size on its own. After a change run `scripts/make-icon.sh` and commit `icon/Brewski.icns`. The comments in it say why two sizes are left out.

## Things that will catch you out

- **Write `@ViewState`, not `@State`.** In the macOS 27 SDK `@State` is a macro that only full Xcode can expand. `@ViewState` is the same thing under another name (`Sources/Brewski/App/ViewState.swift`).
- `#Preview`, `@Previewable`, `@Entry` and `@Animatable` don't compile for the same reason. Use `scripts/run.sh` to look at a view. `@Observable`, `@Bindable`, `@Binding`, `@Environment`, `@FocusState` and `@AppStorage` are fine.
- The linker warns that some search paths under `CommandLineTools/Developer` were not found. That is harmless.
- **Don't use `.fixedSize(vertical: true)` on text that can get long outside a scroll view or a sheet.** The window works out its smallest size with hardly any width. The text is then so high that everything else is pushed out, and the window looks empty.
- `scripts/run.sh` makes an optimised build. Judge speed with that, not with `--debug`.

## Rules

- **Plain words in the interface.** "Apps" for casks, "Command-line tools" for formulae. No Homebrew jargon.
- **Leave Homebrew alone.** The [checkpoint](https://github.com/Giorgosfl/brewski/issues/5) is confirmed, so the app may install, remove and update, but only after someone confirmed it there. Tests and trials still never change the real Homebrew: they use `scripts/fake-brew`. With the real one, only commands that read and `--dry-run` are fine, with `HOMEBREW_NO_AUTO_UPDATE=1`.

## Making a release

Two scripts, and neither publishes anything by itself.

| | |
| --- | --- |
| `scripts/package.sh` | The app and its zip in `dist/release/`. With a certificate it signs, has Apple check the app, and puts the proof in it before making the zip. Without one macOS stops a downloaded copy until someone allows it |
| `scripts/release.sh` | Checks that this is a clean `main`, that the version is new and that the tests pass, runs `package.sh`, and prints the SHA-256 and what publishing would do. Only `--publish` really does it |

For every release, raise the number in `VERSION`, commit, push, and run `scripts/release.sh --publish` as below. Every Brewski out there then offers it, unless it was published with `--prerelease`.

Publishing needs a certificate from Apple and Apple's check. Once, by hand, on the Mac that makes releases:

1. Get a **Developer ID Application** certificate in a paid Apple Developer account and put it in the keychain. `security find-identity -v -p codesigning` shows its name.
2. Save the login for Apple's check with `xcrun notarytool store-credentials <name>`. It asks for the password itself.

Then, for every release:

```bash
BREWSKI_SIGN_IDENTITY="Developer ID Application: …" BREWSKI_NOTARY_PROFILE="<name>" scripts/release.sh --publish
```

- Those are only names. **Certificates, passwords and keys never go in the repo, in a script or on GitHub.**
- **Never replace the zip of a release that is out.** Homebrew checks its SHA-256. Publish a new version instead.
- The tests also run on GitHub, for every push to `main` and every pull request: see `.github/workflows/tests.yml`.
