import SwiftUI

/// 明细首页：顶部标题栏、收支汇总卡、示例数据提示、按日分组的账目列表。
struct HomeView: View {
    let onAdd: () -> Void

    @EnvironmentObject private var store: LedgerStore
    @State private var scope: HomeScope = .month
    @State private var monthAnchor: Date = Date()
    @State private var editingEntry: LedgerEntry?
    @State private var pendingDelete: LedgerEntry?
    @State private var showClearSampleAlert = false

    private enum HomeScope: String, CaseIterable, Identifiable {
        case day = "当日"
        case month = "本月"
        var id: String { rawValue }
    }

    // MARK: - 数据

    /// 用于统计的日期：当日模式取今天，本月模式取所选月份。
    private var statsDate: Date {
        scope == .day ? Date() : monthAnchor
    }

    private var summary: (expense: Double, income: Double, balance: Double) {
        if scope == .day {
            return store.dayTotals(for: Date())
        }
        return store.monthTotals(for: monthAnchor)
    }

    private var listEntries: [LedgerEntry] {
        if scope == .day {
            return store.entries(onDayOf: Date())
        }
        return store.entries(inMonthOf: monthAnchor)
    }

    private var sections: [DayGroup] {
        store.groupedByDay(listEntries)
    }

    private var canGoNextMonth: Bool {
        scope == .month && monthAnchor < DateHelper.startOfMonth(Date())
    }

    private var headerTitle: String {
        switch scope {
        case .day:
            return "今日"
        case .month:
            return DateHelper.monthTitle(monthAnchor)
        }
    }

    // MARK: - 视图

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    summaryCard
                    if store.showSampleBanner, scope == .month {
                        sampleBanner
                    }
                    listContent
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .background(Theme.pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editingEntry) { entry in
                RecordView(editing: entry)
                    .environmentObject(store)
            }
            .confirmationDialog(
                "删除这条记录？",
                isPresented: Binding(
                    get: { pendingDelete != nil },
                    set: { if !$0 { pendingDelete = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("删除", role: .destructive) {
                    if let entry = pendingDelete {
                        withAnimation { store.deleteEntry(entry) }
                    }
                    pendingDelete = nil
                }
                Button("取消", role: .cancel) { pendingDelete = nil }
            } message: {
                if let entry = pendingDelete {
                    Text("\(entry.categoryName) \(Money.signed(entry.amount, type: entry.type))，删除后不可恢复。")
                }
            }
            .alert("移除示例数据？", isPresented: $showClearSampleAlert) {
                Button("移除", role: .destructive) {
                    withAnimation { store.removeSampleEntries() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只会删除备注为“示例”的记录，你自己记的账会保留。")
            }
        }
    }

    // MARK: - 顶部栏

    private var header: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    Image(systemName: "yensign.circle.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text("简记")
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                }
                Spacer()
                scopePicker
            }
            HStack {
                if scope == .month {
                    Button {
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            monthAnchor = DateHelper.addMonths(-1, to: monthAnchor)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 32, height: 32)
                            .background(Theme.accent.opacity(0.10), in: Circle())
                    }
                    .accessibilityLabel("上个月")

                    Text(headerTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .contentTransition(.numericText())
                        .frame(minWidth: 96)

                    Button {
                        guard canGoNextMonth else { return }
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            monthAnchor = DateHelper.addMonths(1, to: monthAnchor)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(canGoNextMonth ? Theme.accent : Theme.tertiaryText.opacity(0.5))
                            .frame(width: 32, height: 32)
                            .background((canGoNextMonth ? Theme.accent : Theme.tertiaryText).opacity(0.10), in: Circle())
                    }
                    .disabled(!canGoNextMonth)
                    .accessibilityLabel("下个月")

                    if !DateHelper.isSameMonth(monthAnchor, Date()) {
                        Button("回到本月") {
                            Haptic.tap()
                            withAnimation(.easeInOut(duration: 0.18)) { monthAnchor = Date() }
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Theme.accent.opacity(0.10), in: Capsule())
                    }
                } else {
                    Text(DateHelper.dayTitle(Date()))
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                }
                Spacer()
            }
        }
    }

    private var scopePicker: some View {
        HStack(spacing: 0) {
            ForEach(HomeScope.allCases) { item in
                Button {
                    guard scope != item else { return }
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.18)) { scope = item }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 12, weight: scope == item ? .semibold : .medium))
                        .foregroundStyle(scope == item ? Color.white : Theme.secondaryText)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 6)
                        .background {
                            if scope == item {
                                Capsule().fill(Theme.accent)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.fill, in: Capsule())
    }

    // MARK: - 汇总卡

    private var summaryCard: some View {
        VStack(spacing: 16) {
            VStack(spacing: 4) {
                Text(scope == .day ? "今日结余" : "本月结余")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                Text(Money.balance(summary.balance))
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())
            }
            .padding(.top, 4)

            HStack(spacing: 0) {
                summaryItem(title: "支出", amount: summary.expense, icon: "arrow.up.right", tint: Color(red: 1.0, green: 0.72, blue: 0.66))
                Rectangle()
                    .fill(.white.opacity(0.18))
                    .frame(width: 1, height: 32)
                summaryItem(title: "收入", amount: summary.income, icon: "arrow.down.left", tint: Color(red: 0.66, green: 0.94, blue: 0.80))
            }
            .padding(.vertical, 11)
            .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Theme.accentDark.opacity(0.25), radius: 14, x: 0, y: 8)
    }

    private func summaryItem(title: String, amount: Double, icon: String, tint: Color) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
            Text(Money.plain(amount))
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 示例数据提示

    private var sampleBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("已放入几条示例账目，方便你先体验")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                Text("记下自己的第一笔后，可随时移除示例数据。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: 4)
            Button("移除") {
                Haptic.tap()
                showClearSampleAlert = true
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 列表

    @ViewBuilder
    private var listContent: some View {
        if sections.isEmpty {
            VStack(spacing: 10) {
                EmptyStateView(
                    icon: "square.and.pencil",
                    title: scope == .day ? "今天还没有记账" : "这个月还没有记账",
                    message: "点击下方「记一笔」，几秒钟就能完成一条记录。",
                    actionTitle: "记一笔",
                    action: onAdd
                )
            }
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        } else {
            VStack(spacing: 12) {
                ForEach(sections) { section in
                    daySection(day: section.day, entries: section.entries)
                }
            }
        }
    }

    private func daySection(day: Date, entries: [LedgerEntry]) -> some View {
        let dayExpense = entries.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
        let dayIncome = entries.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }

        return VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(DateHelper.dayTitle(day))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                if DateHelper.isSameDay(day, Date()) {
                    Text("今天")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.accent, in: Capsule())
                }
                Spacer()
                HStack(spacing: 8) {
                    if dayExpense > 0 {
                        Text("支 \(Money.plain(dayExpense))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.expense.opacity(0.9))
                    }
                    if dayIncome > 0 {
                        Text("收 \(Money.plain(dayIncome))")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Theme.income.opacity(0.9))
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 11)
            .padding(.bottom, 6)

            VStack(spacing: 0) {
                ForEach(entries.indices, id: \.self) { index in
                    let entry = entries[index]
                    Button {
                        Haptic.tap()
                        editingEntry = entry
                    } label: {
                        entryRow(entry)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            pendingDelete = entry
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                    if index < entries.count - 1 {
                        Divider()
                            .overlay(Theme.separator.opacity(0.4))
                            .padding(.leading, 56)
                    }
                }
            }
            .padding(.bottom, 4)
        }
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private func entryRow(_ entry: LedgerEntry) -> some View {
        HStack(spacing: 11) {
            CategoryBadge(icon: entry.categoryIcon, color: entry.categoryColor, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.categoryName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Money.signed(entry.amount, type: entry.type))
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(entry.type.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(DateHelper.weekdayShort(entry.date))
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .contentShape(Rectangle())
    }
}
