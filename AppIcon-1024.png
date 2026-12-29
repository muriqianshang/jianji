import SwiftUI

/// 统计页：时间段切换、支出/收入切换、环形图、分类排行与趋势柱状图。
struct StatsView: View {
    @EnvironmentObject private var store: LedgerStore

    @State private var period: StatsPeriod = .month
    @State private var monthAnchor: Date = Date()
    @State private var entryType: EntryType = .expense

    enum StatsPeriod: String, CaseIterable, Identifiable {
        case month = "本月"
        case lastMonth = "上月"
        case year = "今年"

        var id: String { rawValue }
    }

    // MARK: - 数据

    private var totals: (expense: Double, income: Double, balance: Double) {
        switch period {
        case .month:
            return store.monthTotals(for: monthAnchor)
        case .lastMonth:
            return store.monthTotals(for: DateHelper.addMonths(-1, to: Date()))
        case .year:
            return store.yearTotals(for: Date())
        }
    }

    private var breakdown: [CategoryStat] {
        switch period {
        case .month:
            return store.categoryBreakdown(for: monthAnchor, type: entryType)
        case .lastMonth:
            return store.categoryBreakdown(for: DateHelper.addMonths(-1, to: Date()), type: entryType)
        case .year:
            return store.categoryBreakdown(inYearOf: Date(), type: entryType)
        }
    }

    private var breakdownTotal: Double {
        breakdown.reduce(0) { $0 + $1.total }
    }

    private var slices: [DonutSlice] {
        breakdown.prefix(8).map { DonutSlice(color: $0.category.color, value: $0.total) }
    }

    private var buckets: [TrendBucket] {
        switch period {
        case .month:
            return store.dailyTotals(inMonthOf: monthAnchor).map { item in
                TrendBucket(
                    label: "\(DateHelper.cal.component(.day, from: item.day))",
                    expense: item.expense,
                    income: item.income
                )
            }
        case .lastMonth:
            return store.dailyTotals(inMonthOf: DateHelper.addMonths(-1, to: Date())).map { item in
                TrendBucket(
                    label: "\(DateHelper.cal.component(.day, from: item.day))",
                    expense: item.expense,
                    income: item.income
                )
            }
        case .year:
            return store.monthlyTotals(inYearOf: Date()).map { item in
                TrendBucket(
                    label: "\(DateHelper.cal.component(.month, from: item.month))月",
                    expense: item.expense,
                    income: item.income
                )
            }
        }
    }

    private var hasData: Bool {
        totals.expense > 0 || totals.income > 0
    }

    // MARK: - 视图

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    periodPicker
                    summaryCard
                    if hasData {
                        if !breakdown.isEmpty {
                            donutCard
                            rankingCard
                        }
                        trendCard
                    } else {
                        EmptyStateView(
                            icon: "chart.pie",
                            title: "这段时间还没有数据",
                            message: "先记几笔账，这里会自动生成分类占比和趋势图。"
                        )
                        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .background(Theme.pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: - 顶部栏

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 6) {
                Image(systemName: "chart.pie.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("统计")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
            }
            Spacer()
            if period == .month {
                HStack(spacing: 6) {
                    Button {
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            monthAnchor = DateHelper.addMonths(-1, to: monthAnchor)
                        }
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 28, height: 28)
                            .background(Theme.accent.opacity(0.10), in: Circle())
                    }
                    .accessibilityLabel("上个月")

                    Text(DateHelper.monthTitle(monthAnchor))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.primaryText)
                        .frame(minWidth: 74)

                    Button {
                        guard monthAnchor < DateHelper.startOfMonth(Date()) else { return }
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.18)) {
                            monthAnchor = DateHelper.addMonths(1, to: monthAnchor)
                        }
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(monthAnchor < DateHelper.startOfMonth(Date()) ? Theme.accent : Theme.tertiaryText.opacity(0.5))
                            .frame(width: 28, height: 28)
                            .background((monthAnchor < DateHelper.startOfMonth(Date()) ? Theme.accent : Theme.tertiaryText).opacity(0.10), in: Circle())
                    }
                    .disabled(monthAnchor >= DateHelper.startOfMonth(Date()))
                    .accessibilityLabel("下个月")
                }
            }
        }
    }

    private var periodPicker: some View {
        HStack(spacing: 0) {
            ForEach(StatsPeriod.allCases) { item in
                Button {
                    guard period != item else { return }
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.18)) { period = item }
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 13, weight: period == item ? .semibold : .medium))
                        .foregroundStyle(period == item ? Color.white : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background {
                            if period == item {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.accent)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: - 汇总卡

    private var summaryCard: some View {
        VStack(spacing: 12) {
            HStack {
                Text(period == .year ? "年度收支" : "月度收支")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                HStack(spacing: 0) {
                    ForEach(EntryType.allCases) { item in
                        Button {
                            guard entryType != item else { return }
                            Haptic.tap()
                            withAnimation(.easeInOut(duration: 0.18)) { entryType = item }
                        } label: {
                            Text(item.title)
                                .font(.system(size: 11, weight: entryType == item ? .semibold : .medium))
                                .foregroundStyle(entryType == item ? Color.white : Theme.secondaryText)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background {
                                    if entryType == item {
                                        Capsule().fill(item.color)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Theme.fill, in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("¥")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(entryType.color)
                Text(Money.plain(breakdownTotal))
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .contentTransition(.numericText())
                Spacer()
            }

            HStack(spacing: 0) {
                metric(title: "支出", value: totals.expense, color: Theme.expense, icon: "arrow.up.right")
                Rectangle()
                    .fill(Theme.separator.opacity(0.35))
                    .frame(width: 1, height: 28)
                metric(title: "收入", value: totals.income, color: Theme.income, icon: "arrow.down.left")
                Rectangle()
                    .fill(Theme.separator.opacity(0.35))
                    .frame(width: 1, height: 28)
                metric(title: "结余", value: totals.balance, color: totals.balance >= 0 ? Theme.accent : Theme.expense, icon: "equal")
            }
            .padding(.top, 2)
        }
        .card()
    }

    private func metric(title: String, value: Double, color: Color, icon: String) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(color)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
            Text(abs(value) > 0.004 ? Money.plain(abs(value)) : "0.00")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(title == "结余" ? color : Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 环形图卡片

    private var donutCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            cardTitle("分类占比", subtitle: entryType == .expense ? "钱都花在哪儿了" : "收入来自哪里")

            HStack(alignment: .center, spacing: 16) {
                DonutChart(
                    slices: slices,
                    centerTitle: "¥\(Money.plain(breakdownTotal))",
                    centerSubtitle: entryType.title + "合计",
                    size: 164
                )
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(Array(breakdown.prefix(6))) { item in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(item.category.color)
                                .frame(width: 8, height: 8)
                            Text(item.category.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.primaryText)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(percent(item.total))
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(Theme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if breakdown.count > 6 {
                        Text("其余 \(breakdown.count - 6) 个分类")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .card()
    }

    private func percent(_ value: Double) -> String {
        guard breakdownTotal > 0 else { return "0%" }
        let p = value / breakdownTotal * 100
        if p >= 10 {
            return String(format: "%.0f%%", p)
        }
        return String(format: "%.1f%%", p)
    }

    // MARK: - 分类排行

    private var rankingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            cardTitle("分类排行", subtitle: "共 \(breakdown.count) 个分类 · \(breakdownTotal > 0 ? "按金额从高到低" : "暂无数据")")

            VStack(spacing: 12) {
                ForEach(Array(breakdown.prefix(10).indices), id: \.self) { index in
                    rankingRow(index: index, item: breakdown[index])
                }
            }
        }
        .card()
    }

    private func rankingRow(index: Int, item: CategoryStat) -> some View {
        let ratio = breakdownTotal > 0 ? min(max(item.total / breakdownTotal, 0), 1) : 0
        return HStack(spacing: 10) {
            Text("\(index + 1)")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundStyle(index < 3 ? item.category.color : Theme.tertiaryText)
                .frame(width: 16)
            CategoryBadge(icon: item.category.icon, color: item.category.color, size: 32)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(item.category.name)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                        .lineLimit(1)
                    Text("\(item.count) 笔")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.tertiaryText)
                    Spacer(minLength: 4)
                    Text(Money.plain(item.total))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.primaryText)
                    Text(percent(item.total))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                        .frame(width: 36, alignment: .trailing)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Theme.fill)
                        Capsule()
                            .fill(item.category.color.opacity(0.85))
                            .frame(width: max(4, geo.size.width * CGFloat(ratio)))
                    }
                }
                .frame(height: 5)
            }
        }
        .contentShape(Rectangle())
    }

    // MARK: - 趋势图

    private var trendCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                cardTitle("收支趋势", subtitle: period == .year ? "按月份统计" : "按天统计")
                Spacer()
                HStack(spacing: 10) {
                    legendDot(color: Theme.expense, text: "支出")
                    legendDot(color: Theme.income, text: "收入")
                }
            }
            DualBarChart(buckets: buckets, plotHeight: 124)
        }
        .card()
    }

    private func legendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    // MARK: - 小工具

    private func cardTitle(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
        }
    }
}
