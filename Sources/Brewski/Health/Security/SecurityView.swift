import BrewskiCore
import SwiftUI

/// Known security problems in what is installed, and just as clearly what nobody looked at.
struct SecurityView: View {
    let changes: Changes
    let catalog: CatalogStore
    let list: SectionList

    private var security: SecurityStore { changes.security }

    var body: some View {
        let installed = changes.installed.contents
        if let report = security.report, let installed {
            SectionPage(title: title(report), subtitle: subtitle(report)) {
                if security.activity == nil, security.problem == nil { checkButton("Check Again") }
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    note(report).padding(.trailing, Look.Space.trailing).padding(.bottom, 14)
                    table(report, installed)
                }
            }
        } else if security.activity == nil, security.lastScanned != nil {
            // There is a result, but nothing to match it with.
            SectionPage(title: "Security", subtitle: "The last result needs the list of what is installed") {
                InstalledUnknownView(
                    changes: changes,
                    consequence: "Without that, Brewski can't tell whether the last security check still applies.")
            }
        } else {
            SectionPage(title: security.activity == nil ? "Not checked yet" : "Checking…", subtitle: subtitleBefore) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let count = installed?.items.count, count > 0 {
                            ShareBar(parts: [.init(
                                fill: .unknown, share: 1, count: count,
                                title: security.activity == nil ? "not checked" : "not checked yet")])
                        }
                        if security.activity != nil {
                            SecurityProgress(security: security, toolCount: installed.map(toolCount))
                            SkeletonRows()
                        } else {
                            beforeFirstCheck
                            if let installed { whatThereIs(installed) }
                            meanings
                        }
                    }
                    .padding(.trailing, Look.Space.trailing)
                    .padding(.bottom, 28)
                }
            }
        }
    }

    private func toolCount(_ installed: InstalledContents) -> Int {
        installed.items.count { $0.id.kind == .commandLineTool }
    }

    private func checkButton(_ title: String, symbol: String = "arrow.clockwise") -> some View {
        Button(title, systemImage: symbol, action: security.scan)
            .disabled(!security.canScan)
            .help("Look up whether there are known security problems")
    }

    // MARK: Without a result

    private var subtitleBefore: String {
        security.activity == nil
            ? "Security · This Mac has never been checked for known security problems."
            : "Security · This can take a few minutes. You can keep using Brewski."
    }

    /// Also after a first check that failed. Then the failure comes first.
    @ViewBuilder private var beforeFirstCheck: some View {
        if let problem = security.problem {
            TroubleNote(
                consequence: "The check didn't work, so nothing is known yet.", title: "Check for security problems",
                trouble: problem, isBusy: !security.canScan, tryAgain: security.scan)
        }
        StateCard(
            tone: .unknown, symbol: "shield", title: "Nobody has looked yet",
            message: "Brewski doesn't know whether anything on this Mac has a known security problem. That is not the same "
                + "as safe.\n\n\(SecurityPrivacy.full)"
        ) {
            if security.problem == nil {
                checkButton("Check Now", symbol: "shield").buttonStyle(.look(.main, .sheet))
            }
        }
    }

    private func whatThereIs(_ installed: InstalledContents) -> some View {
        let tools = installed.items.filter { $0.id.kind == .commandLineTool }.map(\.item)
        let apps = installed.items.filter { $0.id.kind == .app }.map(\.item)
        return VStack(alignment: .leading, spacing: 0) {
            SectionTitle("What's on this Mac", note: installed.items.count.formatted())
            if !tools.isEmpty {
                NotCheckedRow(
                    items: tools, title: tools.count == 1 ? "1 command-line tool" : "\(tools.count.formatted()) command-line tools",
                    reason: "The check can look up most of these", isLast: apps.isEmpty)
            }
            if !apps.isEmpty { NotCheckedRow(apps: apps, reason: "This check only covers command-line tools, so apps stay not checked") }
        }
    }

    private var meanings: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle("What a check can say")
            Tiles {
                meaning("checkmark.circle", Look.good, "No known problems",
                    "Nothing is on record for the version you have. New problems can still turn up later.")
                meaning("exclamationmark.octagon", Look.bad, "A known problem",
                    "How serious it is, what it means, and whether an update fixes it.")
                meaning("minus.circle", Look.secondText, "Not checked",
                    "It couldn't be looked up, with the reason. Never counted as safe.")
            }
        }
    }

    private func meaning(_ symbol: String, _ color: Color, _ title: String, _ text: String) -> some View {
        Tile {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).foregroundStyle(color)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).look(.sectionTitle)
                    Text(text).look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: With a result

    private var isOld: Bool { security.problem != nil }

    private func title(_ report: SecurityReport) -> String { isOld ? "Couldn't check just now" : report.headline }

    private func subtitle(_ report: SecurityReport) -> String {
        if isOld { return "Security · Showing the older result until a check works again." }
        let total = report.checkedCount + report.uncheckedTools.count + report.uncheckedApps.count + report.unaccountedCount
        return "Checked \(report.date.inWords) against the online database OSV.dev · "
            + "\(report.checkedCount.formatted()) of \(total.formatted()) could be checked"
    }

    @ViewBuilder private func note(_ report: SecurityReport) -> some View {
        if let problem = security.problem {
            TroubleNote(
                consequence: "The new check didn't work, so this is still the result from \(report.date.inWords).",
                title: "Check for security problems", trouble: problem, isBusy: !security.canScan, tryAgain: security.scan)
        } else if let problem = changes.installed.problem {
            TroubleNote(
                consequence: "Couldn't check what is installed just now. This may be out of date.",
                title: "Check what is installed", trouble: problem, isBusy: changes.installed.isRefreshing,
                tryAgain: { changes.installed.startRefresh() })
        }
    }

    private func table(_ report: SecurityReport, _ installed: InstalledContents) -> some View {
        let sections = sections(report, installed)
        return CatalogTable(
            sections: sections,
            lookAlikes: catalog.lookAlikes.union(installed.lookAlikes),
            installed: installed,
            purpose: .notChecked,
            changes: changes,
            selection: list.selection,
            takesFocus: list.takesFocus,
            label: "Security",
            open: list.open
        )
        .listInPage()
        .chosenItem(list.chosen(in: sections))
    }

    private func sections(_ report: SecurityReport, _ installed: InstalledContents) -> [CatalogTable.Section] {
        // The worst gets a card of its own, if it is bad enough.
        let worst = report.problems.first { $0.worst >= .high }
        let others = report.problems.filter { $0.id != worst?.id }
        // Some are in both: only their newest version was looked up, and that has a problem.
        let tools = report.uncheckedTools
        let count = tools.count + report.uncheckedApps.count + report.unaccountedCount

        var top = [TableBlock("coverage") { coverage(report) }]
        if security.activity != nil {
            top.insert(TableBlock("progress") {
                SecurityProgress(security: security, toolCount: toolCount(installed)).padding(.bottom, 14)
            }, at: 0)
        }
        if let worst {
            top.append(TableBlock("worst \(worst.id.token)") {
                SecurityCard(problem: worst, asOf: isOld ? report.date : nil, changes: changes, open: list.open)
                    .padding(.top, 16)
            })
        }
        var sections: [CatalogTable.Section] = [.init(blocks: top)]
        if !others.isEmpty {
            sections.append(.init(
                title: worst == nil ? "Known problems" : "Other known problems", note: others.count.formatted(),
                items: others.map(\.installed.item), purpose: .securityProblems))
        }
        if count > 0 {
            sections.append(.init(
                title: "Not checked", note: "\(count.formatted()) · not checked is not the same as safe", items: tools))
            var rest: [TableBlock] = []
            if !report.uncheckedApps.isEmpty {
                rest.append(TableBlock("apps", height: 54) {
                    NotCheckedRow(apps: report.uncheckedApps, reason: "This check only covers command-line tools")
                })
            }
            if report.unaccountedCount > 0 {
                rest.append(TableBlock("left out") {
                    Text("Homebrew left out \(report.unaccountedCount.formatted()) more command-line "
                        + "\(report.unaccountedCount == 1 ? "tool" : "tools"), and doesn't say which.")
                        .look(.description).foregroundStyle(Look.secondText).padding(.vertical, 8)
                })
            }
            if !rest.isEmpty { sections.append(.init(blocks: rest)) }
        }
        // Only if it is certain which ones.
        if report.unaccountedCount == 0, !report.withoutProblems.isEmpty {
            let fine = report.withoutProblems
            sections.append(.init(
                title: "No known problems", note: "\(fine.count.formatted()) command-line \(fine.count == 1 ? "tool" : "tools")",
                blocks: [TableBlock("fine", height: 38) { CapLine(items: fine) }]))
        }
        sections.append(.init(blocks: [TableBlock("privacy") {
            Text("New problems are found all the time, so check again now and then. \(SecurityPrivacy.short)")
                .look(.description).foregroundStyle(Look.secondText).lineSpacing(2)
                .padding(.top, 18).padding(.bottom, 24)
        }]))
        return sections
    }

    private func coverage(_ report: SecurityReport) -> some View {
        let bad = report.problems.count
        let fine = max(0, report.withoutProblems.count - report.unaccountedCount)
        let unchecked = report.uncheckedTools.count { report.problem(of: $0.id) == nil }
            + report.uncheckedApps.count + report.unaccountedCount
        return VStack(alignment: .leading, spacing: 10) {
            if isOld {
                HStack(spacing: 10) {
                    Text("Older result").look(.sectionTitle).accessibilityAddTraits(.isHeader)
                    Label(report.date.inWords, systemImage: "clock")
                        .labelStyle(CloseLabel())
                        .look(.status)
                        .foregroundStyle(Look.warning)
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .overlay { RoundedRectangle(cornerRadius: Look.Corner.badge).strokeBorder(Look.warning, lineWidth: 1.5) }
                }
            }
            ShareBar(parts: [
                .init(fill: isOld ? .old : .good, share: Double(fine), count: fine, title: "no known problems"),
                .init(fill: .bad, share: Double(bad), count: bad, title: bad == 1 ? "with a known problem" : "with known problems"),
                .init(fill: .unknown, share: Double(unchecked), count: unchecked, title: "not checked"),
            ])
        }
    }
}

/// While the check is going on.
private struct SecurityProgress: View {
    let security: SecurityStore
    let toolCount: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).look(.heading).accessibilityAddTraits(.isHeader)
                    Text("Homebrew doesn't say how far along it is. Results show up here when it's done.")
                        .look(.body).foregroundStyle(Look.secondText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Stop", systemImage: "square", action: security.stop)
                    .buttonStyle(.look(.quiet, .sheet))
                    .disabled(security.activity == .stopping)
                    .help("Stop checking. The last result stays.")
            }
            PouringTube(label: title)
            SlowNote(advice: "You can wait, or stop it.")
        }
        .padding(8)
        .card(padding: 14)
    }

    private var title: String {
        if security.activity == .stopping { return "Stopping…" }
        guard let toolCount, toolCount > 0 else { return "Asking OSV.dev about your command-line tools" }
        return "Asking OSV.dev about \(toolCount.formatted()) command-line \(toolCount == 1 ? "tool" : "tools")"
    }
}

/// Where the results are going to be.
private struct SkeletonRows: View {
    private static let widths: [(CGFloat, CGFloat)] = [(110, 300), (70, 220), (130, 260), (90, 340)]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle("Results", note: "not here yet")
            ForEach(Self.widths, id: \.0) { name, line in
                HStack(spacing: 13) {
                    Circle().fill(Look.strongFill).frame(width: 32, height: 32)
                    Capsule().fill(Look.strongFill).frame(width: name, height: 11)
                    Capsule().fill(Look.fill).frame(maxWidth: line, maxHeight: 9)
                    Spacer(minLength: 0)
                    RoundedRectangle(cornerRadius: 8).fill(Look.strongFill).frame(width: 96, height: 22)
                }
                .frame(height: 52)
                .overlay(alignment: .bottom) { Hairline() }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Several things that weren't checked for the same reason, in one row.
private struct NotCheckedRow: View {
    let items: [CatalogItem]
    let title: String
    let reason: String
    let isLast: Bool

    init(items: [CatalogItem], title: String, reason: String, isLast: Bool = true) {
        self.items = items
        self.title = title
        self.reason = reason
        self.isLast = isLast
    }

    init(apps: [CatalogItem], reason: String) {
        self.init(items: apps, title: apps.count == 1 ? "1 app" : "\(apps.count.formatted()) apps", reason: reason)
    }

    var body: some View {
        HStack(spacing: 13) {
            HStack(spacing: -9) {
                ForEach(items.prefix(3)) { ItemIcon($0, size: 32) }
            }
            HStack(alignment: .firstTextBaseline, spacing: 11) {
                Text(title).look(.rowName(isTool: false)).layoutPriority(1)
                Text(reason).look(.description).foregroundStyle(Look.secondText)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(items.map(\.displayName).joined(separator: ", "))
            LevelBadge(title: "Not checked", level: .notChecked).fixedSize()
        }
        .frame(height: 53)
        .overlay(alignment: .bottom) { if !isLast { Hairline() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), not checked. \(reason). \(items.map(\.displayName).joined(separator: ", "))")
        .accessibilityAddTraits(.isStaticText)
    }
}

/// As many pictures as fit, and how many more there are.
private struct CapLine: View {
    let items: [CatalogItem]

    var body: some View {
        GeometryReader { place in
            let room = max(1, Int((place.size.width - 110) / 37))
            let shown = items.prefix(items.count <= room + 2 ? items.count : room)
            HStack(spacing: 7) {
                ForEach(shown) { item in
                    ItemIcon(item, size: 30).help(item.displayName)
                }
                if shown.count < items.count {
                    Text("and \((items.count - shown.count).formatted()) more")
                        .look(.status).foregroundStyle(Look.secondText).padding(.leading, 6)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityElement()
        .accessibilityLabel(items.map(\.displayName).joined(separator: ", "))
    }
}

/// The worst that was found, in a colour that can't be missed.
private struct SecurityCard: View {
    let problem: SecurityReport.Problem
    /// Set when the result is an old one.
    let asOf: Date?
    let changes: Changes
    let open: (CatalogItem.ID) -> Void

    private var item: CatalogItem { problem.installed.item }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                ItemIcon(item, size: 52)
                words.frame(minWidth: 380, idealWidth: 380, maxWidth: .infinity, alignment: .leading)
                buttons
            }
            HStack(alignment: .top, spacing: 16) {
                ItemIcon(item, size: 44)
                VStack(alignment: .leading, spacing: 12) {
                    words
                    buttons
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background {
            HeaderBackground(color: .crimson).clipShape(.rect(cornerRadius: 22))
        }
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Flow(spacing: 9) {
                Text(item.displayName).font(.system(size: 20, weight: .bold, design: .monospaced)).tracking(-0.6)
                if let version = problem.installed.friendlyVersion {
                    Text(version).font(.system(size: 12.5, weight: .semibold, design: .monospaced)).frame(height: 24)
                }
                Label(problem.worst.title, systemImage: "exclamationmark.octagon")
                    .labelStyle(CloseLabel())
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color(NameColor.crimson.shades.deep))
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background(.white, in: .rect(cornerRadius: Look.Corner.badge))
                if let asOf { HeaderChip(symbol: "clock") { Text("As of \(asOf.inWords)") } }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(problem.rowSummary).font(.system(size: 14, weight: .semibold)).lineLimit(3).textSelection(.enabled)
            Text(problem.advice(changes.security.fixes(for: problem))).look(.description).lineSpacing(2)
            if problem.vulnerabilities.count == 1, let page = problem.vulnerabilities[0].page {
                Link(destination: page) {
                    Text("Read about \(problem.vulnerabilities[0].id) on osv.dev").underline()
                }
                .look(.description)
                .fontWeight(.semibold)
                .buttonStyle(.plain)
                .pointerStyle(.link)
                .accessibilityHint("Opens osv.dev in your browser")
            }
        }
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            Button("Details") { open(item.id) }
                .buttonStyle(.look(.ghost, .sheet))
                .accessibilityLabel("Details of \(item.displayName)")
            if let activity = changes.activity(of: item.id) {
                Text(activity.title).look(.status)
            } else if changes.updater.state(of: item.id) == .available {
                Button("Update \(item.displayName)") { changes.updater.ask(about: item.id) }
                    .buttonStyle(.look(.onHeader, .sheet))
                    .disabled(Connection.shared.isOffline)
            }
        }
        .fixedSize()
    }
}
