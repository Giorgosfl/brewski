import Foundation

/// Finds out what an update would change. Only asks Homebrew, and changes nothing.
///
/// One dry run isn't enough, because it leaves things out:
/// - What the things need that are updated along with it. So those are asked about by name as well.
/// - What an app needs in its newer version.
/// - Everything else, once one of several things can't be updated. So then each is asked about by itself.
@MainActor
struct UpdateInquiry {
    let runner: BrewRunner
    let includesSelfUpdating: Bool
    let installed: InstalledContents?
    /// Finds items in the catalog.
    let lookUp: (CatalogItem.ID) -> CatalogItem?
    /// Called when it has to look at one thing after another, with how many are done.
    let progress: (Int) -> Void

    /// What was found out about some of the things, all of one kind.
    private enum Finding {
        case found(UpdatePlan, Notes)
        case unclear(BrewOutput)
        case failed(JobReport, BrewOutput)

        var isGood: Bool { if case .found = self { true } else { false } }
    }

    /// What Homebrew said along the way.
    private struct Notes {
        var words: [String] = []
        var warnings: [String] = []

        mutating func add(_ reading: BrewReading) {
            words += (reading.messages.lines + reading.lines).trimmed
            warnings += reading.messages.lines.trimmed.filter { !warnings.contains($0) }
        }

        static func + (one: Notes, other: Notes) -> Notes {
            Notes(words: one.words + other.words, warnings: one.warnings + other.warnings.filter { !one.warnings.contains($0) })
        }
    }

    func answer(about items: [OutdatedItem]) async -> UpdateAnswer {
        var plan = UpdatePlan()
        var notes = Notes()
        var done = 0
        for kind in [CatalogItem.Kind.commandLineTool, .app] {
            let some = items.filter { $0.id.kind == kind }
            guard !some.isEmpty else { continue }
            let together = await finding(about: some, kind)
            if Task.isCancelled { break }
            switch together {
            case .found(let part, let said):
                plan.add(part)
                notes = notes + said
            case .unclear(let words) where items.count == 1:
                return .unclear(words)
            case .failed(let report, let words) where items.count == 1:
                return .failed(report, words)
            case .unclear, .failed:
                // One of them is in the way. Find out which, so the others can go on.
                for item in some {
                    progress(done)
                    let alone = some.count == 1 ? together : await finding(about: [item], kind)
                    if Task.isCancelled { break }
                    done += 1
                    switch alone {
                    case .found(let part, let said):
                        plan.add(part)
                        notes = notes + said
                    case .unclear(let words):
                        notes.words += words.lines
                        plan.unavailable.append(.init(
                            item: item.item, report: JobReport("Brewski couldn't make out what would change.")))
                    case .failed(let report, let words):
                        notes.words += words.lines
                        plan.unavailable.append(.init(item: item.item, report: report))
                    }
                }
                continue
            }
            done += some.count
        }
        let words = BrewOutput(lines: notes.words.trimmed)
        if plan.updates.isEmpty {
            guard let first = plan.unavailable.first else { return .nothingToUpdate(words) }
            return .failed(
                plan.unavailable.count == 1
                    ? first.report
                    : JobReport("None of them can be updated now. \(first.item.displayName): \(first.report.message)"),
                words)
        }
        if items.count > 1 { plan.downloadSize = nil }
        return .plan(plan, words: words, warnings: BrewOutput(lines: notes.warnings.trimmed))
    }

    private func finding(about items: [OutdatedItem], _ kind: CatalogItem.Kind) async -> Finding {
        switch kind {
        case .commandLineTool: await tools(items)
        case .app: await apps(items)
        }
    }

    // MARK: Tools

    private func tools(_ items: [OutdatedItem]) async -> Finding {
        let asked = items.map(\.id.token)
        var followers: [String] = []
        var notes = Notes()
        // Every round adds what would come along and asks again, until nothing new turns up.
        for _ in 1...5 {
            let reading = await runner.read(
                .upgrade(asked + followers, .commandLineTool, includingSelfUpdating: includesSelfUpdating, dryRun: true))
            notes.add(reading)
            if let failure = failure(in: reading, notes) {
                guard case .failed(let report, let words) = failure, !followers.isEmpty else { return failure }
                return .failed(
                    JobReport("Something that uses it has to be updated along with it, and that can't be done now. \(report.message)",
                              advice: report.advice),
                    words)
            }
            guard !reading.isCutShort, let dryRun = DryRun(reading.lines, about: .commandLineTool) else {
                return .unclear(BrewOutput(lines: notes.words))
            }
            let more = dryRun.parts(.upgrade, .dependents).map(\.name).filter { !(asked + followers).contains($0) }
            guard more.isEmpty else {
                followers += more
                continue
            }
            return finding(from: dryRun, asked: asked, followers: followers, notes)
        }
        return .unclear(BrewOutput(lines: notes.words))
    }

    private func finding(from dryRun: DryRun, asked: [String], followers: [String], _ notes: Notes) -> Finding {
        let requested = dryRun.parts(.upgrade, .requested)
        guard requested.allSatisfy({ (asked + followers).contains($0.name) }),
              Set(requested.map(\.name)).count == requested.count,
              dryRun.parts(.install, .requested).isEmpty, dryRun.parts(.install, .dependents).isEmpty
        else { return .unclear(BrewOutput(lines: notes.words)) }

        // The dry run mentions this one, but only the real thing refuses it.
        let gone = dryRun.discontinued.filter(\.isDisabled).map(\.name)
        if asked.count == 1, gone.contains(asked[0]) {
            return .failed(
                JobReport("Homebrew no longer offers it, so there are no newer versions to get."), BrewOutput(lines: notes.words))
        }
        // Several: have each asked about by itself.
        if asked.contains(where: gone.contains) { return .unclear(BrewOutput(lines: notes.words)) }

        var plan = UpdatePlan()
        plan.updates = requested.filter { asked.contains($0.name) }.map { part($0, .commandLineTool) }
        plan.followers = requested.filter { followers.contains($0.name) }.map { part($0, .commandLineTool) }
        plan.extras = dryRun.parts(.install, .dependencies).map { part($0, .commandLineTool) }
        plan.needed = dryRun.parts(.upgrade, .dependencies).map { part($0, .commandLineTool) }
        plan.held = dryRun.held.map { part($0, .commandLineTool) }
        plan.phasingOut = dryRun.discontinued.filter { !$0.isDisabled }.map(\.name)
        plan.discontinued = gone
        plan.builtFromSource = dryRun.builtFromSource
        plan.downloadSize = requested.first { $0.name == asked[0] }?.size
            .map { $0.replacing(/([0-9])([A-Za-z])/) { "\($0.1) \($0.2)" } }
        return .found(plan, notes)
    }

    // MARK: Apps

    private func apps(_ items: [OutdatedItem]) async -> Finding {
        let asked = items.map(\.id.token)
        var notes = Notes()
        let reading = await runner.read(
            .upgrade(asked, .app, includingSelfUpdating: includesSelfUpdating, dryRun: true))
        notes.add(reading)
        if let failure = failure(in: reading, notes) { return failure }
        guard !reading.isCutShort, let dryRun = DryRun(reading.lines, about: .app),
              dryRun.sections.allSatisfy({ $0.verb == .upgrade && $0.subject == .requested })
        else { return .unclear(BrewOutput(lines: notes.words)) }
        let requested = dryRun.parts(.upgrade, .requested)
        guard requested.allSatisfy({ asked.contains($0.name) }), Set(requested.map(\.name)).count == requested.count
        else { return .unclear(BrewOutput(lines: notes.words)) }

        var plan = UpdatePlan()
        plan.updates = requested.map { part($0, .app) }
        plan.phasingOut = dryRun.discontinued.filter { !$0.isDisabled }.map { displayName(of: $0.name, .app) }
        guard !requested.isEmpty else { return .found(plan, notes) }

        // Homebrew's description of the newer versions: what they need, and how they are installed.
        let info = await runner.read(.info(ofApps: requested.map(\.name)))
        guard info.outcome == .succeeded, !info.isCutShort, let installed,
              let described = try? AppDescription.all(in: info.data), described.count == requested.count
        else { return .unclear(BrewOutput(lines: notes.words + info.messages.lines)) }

        for kind in CatalogItem.Kind.allCases {
            let missing = described.flatMap { $0.needs }.filter { need in
                need.kind == kind && installed.item(named: need.token, kind: kind) == nil
            }.map(\.token).unique
            guard !missing.isEmpty else { continue }
            let reading = await runner.read(.installDryRun(missing, kind))
            notes.add(reading)
            if let failure = failure(in: reading, notes) { return failure }
            guard !reading.isCutShort, let dryRun = DryRun(reading.lines, about: kind) else {
                return .unclear(BrewOutput(lines: notes.words))
            }
            let extras = dryRun.parts(.install, .requested) + dryRun.parts(.install, .dependencies)
            guard missing.allSatisfy({ name in extras.contains { $0.name == name } }) else {
                return .unclear(BrewOutput(lines: notes.words))
            }
            // For what an app needs, Homebrew gives names and not what they are.
            plan.extras += extras.map { extra in
                part(extra, kind == .commandLineTool || missing.contains(extra.name) ? kind : self.kind(of: extra.name))
            }
            plan.needed += (dryRun.parts(.upgrade, .dependencies) + dryRun.parts(.upgrade, .dependents)
                + dryRun.parts(.install, .dependents)).map { part($0, kind == .commandLineTool ? kind : self.kind(of: $0.name)) }
            plan.builtFromSource += dryRun.builtFromSource
        }
        plan.extras = plan.extras.uniqueByName
        plan.needed = plan.needed.uniqueByName

        for item in items where requested.contains(where: { $0.name == item.id.token }) {
            var record: AppRecord?
            if let here = installed.item(item.id) { record = await AppRecord.read(for: here, using: runner) }
            let description = described.first { $0.names.contains(item.id.token) }
            plan.apps.append(.init(
                id: item.id,
                displayName: item.item.displayName,
                appNames: record?.appNames ?? [],
                isReopened: record?.isQuitFirst ?? false,
                needsPassword: description?.needsPassword == true || record?.steps.contains(where: \.needsPassword) == true
            ))
        }
        return .found(plan, notes)
    }

    // MARK: Both

    /// `nil` if it went well.
    private func failure(in reading: BrewReading, _ notes: Notes) -> Finding? {
        guard reading.outcome != .succeeded else { return nil }
        let words = BrewOutput(lines: notes.words)
        // Only this answer counts, not what was said before it.
        let own = BrewOutput(lines: (reading.messages.lines + reading.lines).trimmed)
        return .failed(UpdatesProblem(reading.outcome, own).report, words)
    }

    private func part(_ part: DryRun.Part, _ kind: CatalogItem.Kind?) -> ChangePart {
        let known = kind.flatMap { installed?.item(named: part.name, kind: $0) }
        return ChangePart(
            name: part.name,
            kind: kind,
            item: known?.item ?? kind.flatMap { lookUp(.init(kind: $0, token: part.name)) },
            version: part.version,
            oldVersion: part.oldVersion
        )
    }

    private func displayName(of name: String, _ kind: CatalogItem.Kind) -> String {
        installed?.item(named: name, kind: kind)?.item.displayName ?? name
    }

    /// `nil` if the catalog doesn't tell.
    private func kind(of name: String) -> CatalogItem.Kind? {
        let kinds = CatalogItem.Kind.allCases.filter { lookUp(.init(kind: $0, token: name)) != nil }
        return kinds.count == 1 ? kinds[0] : nil
    }
}

extension UpdatePlan {
    /// Puts two answers together. What is updated anyway isn't also something that comes along.
    fileprivate mutating func add(_ other: UpdatePlan) {
        updates = (updates + other.updates).uniqueByName
        if downloadSize == nil { downloadSize = other.downloadSize }
        extras = (extras + other.extras).uniqueByName
        needed = (needed + other.needed).uniqueByName.filter { !updates.has($0) }
        followers = (followers + other.followers).uniqueByName.filter { !updates.has($0) && !needed.has($0) }
        held = (held + other.held).uniqueByName
        phasingOut = (phasingOut + other.phasingOut).unique
        discontinued = (discontinued + other.discontinued).unique
        builtFromSource = (builtFromSource + other.builtFromSource).unique
        apps += other.apps
        unavailable += other.unavailable
    }
}

extension [ChangePart] {
    fileprivate func has(_ part: ChangePart) -> Bool { contains { $0.name == part.name && $0.kind == part.kind } }

    fileprivate var uniqueByName: [ChangePart] {
        reduce(into: []) { found, part in if !found.has(part) { found.append(part) } }
    }
}

extension [String] {
    fileprivate var unique: [String] {
        reduce(into: []) { found, name in if !found.contains(name) { found.append(name) } }
    }
}

/// What `brew info` says about the newest version of an app, as far as an update needs to know.
struct AppDescription {
    /// With and without the source.
    let names: [String]
    let needs: [CatalogItem.ID]
    let needsPassword: Bool

    static func all(in data: Data) throws -> [AppDescription] {
        try JSONDecoder().decode(JSONValue.self, from: data)["casks"]?.list?.map(AppDescription.init) ?? []
    }

    private init(_ cask: JSONValue) {
        names = [cask["token"]?.text, cask["full_token"]?.text].compactMap(\.self)
        let needs = cask["depends_on"]
        self.needs = (needs?["cask"]?.texts ?? []).map { .init(kind: .app, token: $0) }
            + (needs?["formula"]?.texts ?? []).map { .init(kind: .commandLineTool, token: $0) }
        needsPassword = (cask["artifacts"]?.list ?? []).contains { artifact in
            artifact["pkg"] != nil || artifact["installer"]?.isRunAsAdministrator == true
        }
    }
}

extension JSONValue {
    /// Whether `"sudo": true` is anywhere in it.
    fileprivate var isRunAsAdministrator: Bool {
        switch self {
        case .list(let list): list.contains(where: \.isRunAsAdministrator)
        case .object(let object): object["sudo"]?.flag == true || object.values.contains(where: \.isRunAsAdministrator)
        case .text, .flag, .other: false
        }
    }
}
