import SwiftUI

/// 我的：数据概览、分类管理、CSV 导出、外观、隐私说明与清空数据。
struct ProfileView: View {
    @EnvironmentObject private var store: LedgerStore

    @State private var showCategoryManager = false
    @State private var exportFile: ExportFile?
    @State private var showClearAlert = false
    @State private var showExportEmptyAlert = false
    @State private var showRemoveSampleAlert = false

    private var totalExpense: Double {
        store.entries.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    private var totalIncome: Double {
        store.entries.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
    }

    private var monthBalance: Double {
        store.monthTotals(for: Date()).balance
    }

    private var hasSampleEntries: Bool {
        store.entries.contains { $0.note == LedgerStore.sampleNote }
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    brandCard
                    overviewCard
                    manageCard
                    appearanceCard
                    aboutCard
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .background(Theme.pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showCategoryManager) {
                NavigationStack {
                    CategoryManagerView(onClose: { showCategoryManager = false })
                }
                .environmentObject(store)
            }
            .sheet(item: $exportFile) { file in
                ShareSheet(items: [file.url])
            }
            .alert("没有可导出的账目", isPresented: $showExportEmptyAlert) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("先记几笔账，再回来导出 CSV 账单。")
            }
            .alert("移除示例数据？", isPresented: $showRemoveSampleAlert) {
                Button("移除", role: .destructive) {
                    withAnimation { store.removeSampleEntries() }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只会删除备注为“示例”的记录，你自己记的账会保留。")
            }
            .alert("清空所有数据？", isPresented: $showClearAlert) {
                Button("清空", role: .destructive) {
                    withAnimation { store.clearAllData() }
                    Haptic.success()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("所有账目和自定义分类都会被删除，且无法恢复。建议先导出 CSV 备份。")
            }
        }
    }

    // MARK: - 顶部栏

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 6) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("我的")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
            }
            Spacer()
        }
    }

    // MARK: - 品牌卡

    private var brandCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.gradient)
                Image(systemName: "yensign.circle.fill")
                    .font(.system(size: 26, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text("简记")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                Text("轻量记账 · 数据只存在这台手机上")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer()
        }
        .card()
    }

    // MARK: - 数据概览

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("数据概览", icon: "chart.bar.fill")

            HStack(spacing: 0) {
                overviewMetric(title: "累计记录", value: "\(store.entries.count)", unit: "笔")
                divider
                overviewMetric(title: "本月结余", value: Money.balance(monthBalance), unit: "")
                divider
                overviewMetric(title: "分类数", value: "\(store.categories.count)", unit: "个")
            }

            HStack(spacing: 0) {
                miniTotal(title: "累计支出", value: totalExpense, color: Theme.expense)
                miniTotal(title: "累计收入", value: totalIncome, color: Theme.income)
            }
            .padding(10)
            .background(Theme.fill.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .card()
    }

    private var divider: some View {
        Rectangle()
            .fill(Theme.separator.opacity(0.35))
            .frame(width: 1, height: 32)
    }

    private func overviewMetric(title: String, value: String, unit: String) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func miniTotal(title: String, value: Double, color: Color) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.secondaryText)
            Spacer(minLength: 4)
            Text("¥\(Money.plain(value))")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - 管理卡

    private var manageCard: some View {
        VStack(spacing: 0) {
            actionRow(icon: "square.grid.2x2.fill", iconColor: Theme.accent, title: "分类管理", subtitle: "增删改支出 / 收入分类", showChevron: true) {
                Haptic.tap()
                showCategoryManager = true
            }
            rowDivider
            actionRow(icon: "square.and.arrow.up.fill", iconColor: Color(red: 0.30, green: 0.56, blue: 0.86), title: "导出账单（CSV）", subtitle: "共 \(store.entries.count) 条记录，可发给微信 / 文件", showChevron: true) {
                Haptic.tap()
                exportCSV()
            }
            if hasSampleEntries {
                rowDivider
                actionRow(icon: "sparkles", iconColor: Color(red: 0.72, green: 0.54, blue: 0.20), title: "移除示例数据", subtitle: "只删除备注为“示例”的记录", showChevron: false) {
                    Haptic.tap()
                    showRemoveSampleAlert = true
                }
            }
            rowDivider
            actionRow(icon: "trash.fill", iconColor: Theme.expense, title: "清空所有数据", subtitle: "删除全部账目并恢复默认分类", showChevron: false) {
                Haptic.tap()
                showClearAlert = true
            }
        }
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private var rowDivider: some View {
        Divider()
            .overlay(Theme.separator.opacity(0.35))
            .padding(.leading, 46)
    }

    private func actionRow(icon: String, iconColor: Color, title: String, subtitle: String, showChevron: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(iconColor.opacity(0.13))
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(iconColor)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(title == "清空所有数据" ? Theme.expense : Theme.primaryText)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 外观

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("外观", icon: "circle.lefthalf.filled")

            HStack(spacing: 0) {
                ForEach(AppearanceMode.allCases) { mode in
                    Button {
                        guard store.appearance != mode else { return }
                        Haptic.tap()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.appearance = mode
                        }
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: appearanceIcon(mode))
                                .font(.system(size: 15, weight: .medium))
                            Text(mode.title)
                                .font(.system(size: 11, weight: store.appearance == mode ? .semibold : .medium))
                        }
                        .foregroundStyle(store.appearance == mode ? Color.white : Theme.secondaryText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background {
                            if store.appearance == mode {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Theme.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Theme.fill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            Text("选择“跟随系统”时，App 会随 iOS 的深色 / 浅色设置自动切换。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiaryText)
                .lineSpacing(2)
        }
        .card()
    }

    private func appearanceIcon(_ mode: AppearanceMode) -> String {
        switch mode {
        case .system:
            return "circle.lefthalf.filled"
        case .light:
            return "sun.max.fill"
        case .dark:
            return "moon.fill"
        }
    }

    // MARK: - 关于

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("隐私与关于", icon: "lock.shield.fill")

            VStack(alignment: .leading, spacing: 8) {
                privacyLine(icon: "iphone", text: "所有账目仅保存在本机 App 沙盒中，不上传云端。")
                privacyLine(icon: "wifi.slash", text: "App 不联网、无账号、无广告、无统计 SDK。")
                privacyLine(icon: "trash", text: "卸载 App 会同时删除本机数据，重要账单请先导出 CSV。")
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.fill.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack {
                Text("版本")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                Spacer()
                Text(versionText)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, 2)
        }
        .card()
    }

    private func privacyLine(icon: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 16)
                .padding(.top, 1)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("简记 JianJi · 轻量本地记账")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Theme.tertiaryText)
            Text("数据在你手里，账目清清楚楚。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiaryText.opacity(0.85))
        }
        .padding(.top, 6)
    }

    // MARK: - 操作

    private func exportCSV() {
        guard !store.entries.isEmpty else {
            showExportEmptyAlert = true
            return
        }
        if let url = store.writeCSVFile() {
            exportFile = ExportFile(url: url)
        }
    }

    private func sectionTitle(_ title: String, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.accent)
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Spacer()
        }
    }
}

// MARK: - 分类管理

/// 分类管理页：按收支类型展示、编辑与删除分类。
struct CategoryManagerView: View {
    var onClose: (() -> Void)? = nil

    @EnvironmentObject private var store: LedgerStore
    @State private var type: EntryType = .expense
    @State private var editingCategory: Category?
    @State private var showEditorForNew = false
    @State private var blockedCategory: Category?
    @State private var showBlockedAlert = false

    private var list: [Category] {
        store.categories(for: type)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                typeToggle
                if list.isEmpty {
                    EmptyStateView(
                        icon: "square.grid.2x2",
                        title: "还没有\(type.title)分类",
                        message: "点击下方按钮新建一个分类，记账时就能直接选用。",
                        actionTitle: "新建分类",
                        action: { showEditorForNew = true }
                    )
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                } else {
                    VStack(spacing: 0) {
                        ForEach(list.indices, id: \.self) { index in
                            let category = list[index]
                            categoryRow(category)
                            if index < list.count - 1 {
                                Divider()
                                    .overlay(Theme.separator.opacity(0.35))
                                    .padding(.leading, 58)
                            }
                        }
                    }
                    .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
                }

                Button {
                    Haptic.tap()
                    showEditorForNew = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                        Text("新建\(type.title)分类")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)

                Text("删除分类前，请先删除或修改该分类下的账目；也可以保留分类不用。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .background(Theme.pageBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $editingCategory) { category in
            NavigationStack {
                CategoryEditorView(editing: category, defaultType: category.type, onClose: { editingCategory = nil })
            }
            .environmentObject(store)
        }
        .sheet(isPresented: $showEditorForNew) {
            NavigationStack {
                CategoryEditorView(editing: nil, defaultType: type, onClose: { showEditorForNew = false })
            }
            .environmentObject(store)
        }
        .alert("无法删除", isPresented: $showBlockedAlert) {
            Button("知道了", role: .cancel) {}
        } message: {
            if let category = blockedCategory {
                Text("“\(category.name)”下还有 \(store.usageCount(of: category)) 笔账目。请先处理这些账目，或保留该分类。")
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            HStack(spacing: 6) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Text("分类管理")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
            }
            Spacer()
            if let onClose {
                Button {
                    Haptic.tap()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.secondaryText)
                        .frame(width: 32, height: 32)
                        .background(Theme.fill, in: Circle())
                }
                .accessibilityLabel("关闭")
            }
        }
    }

    private var typeToggle: some View {
        HStack(spacing: 0) {
            ForEach(EntryType.allCases) { item in
                Button {
                    guard type != item else { return }
                    Haptic.tap()
                    withAnimation(.easeInOut(duration: 0.18)) { type = item }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(item.color)
                            .frame(width: 7, height: 7)
                        Text(item.title)
                            .font(.system(size: 14, weight: type == item ? .semibold : .medium))
                    }
                    .foregroundStyle(type == item ? Color.white : Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background {
                        if type == item {
                            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(item.color)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }

    private func categoryRow(_ category: Category) -> some View {
        let used = store.usageCount(of: category)
        return HStack(spacing: 11) {
            CategoryBadge(icon: category.icon, color: category.color, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(category.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(used > 0 ? "已记录 \(used) 笔" : "暂未使用")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.tertiaryText)
            }
            Spacer(minLength: 4)
            Button {
                Haptic.tap()
                editingCategory = category
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 32, height: 32)
                    .background(Theme.accent.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("编辑\(category.name)")

            Button {
                Haptic.tap()
                if used > 0 {
                    blockedCategory = category
                    showBlockedAlert = true
                } else {
                    withAnimation {
                        _ = store.deleteCategory(category)
                    }
                }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(used > 0 ? Theme.tertiaryText : Theme.expense)
                    .frame(width: 32, height: 32)
                    .background((used > 0 ? Theme.tertiaryText : Theme.expense).opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除\(category.name)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - 分类编辑

/// 新建 / 编辑分类：名称、图标、颜色。
struct CategoryEditorView: View {
    var editing: Category?
    let defaultType: EntryType
    var onClose: () -> Void

    @EnvironmentObject private var store: LedgerStore

    @State private var name: String = ""
    @State private var icon: String = "ellipsis.circle.fill"
    @State private var colorHex: String = "#3FA796"
    @State private var errorMessage: String = ""
    @State private var showError: Bool = false

    @FocusState private var nameFocused: Bool

    private var isEditing: Bool { editing != nil }

    private var type: EntryType {
        editing?.type ?? defaultType
    }

    private static let icons: [String] = [
        "fork.knife", "cup.and.saucer.fill", "car.fill", "bus.fill", "bag.fill", "cart.fill",
        "basket.fill", "house.fill", "bolt.fill", "drop.fill", "gamecontroller.fill", "film.fill",
        "music.note", "book.fill", "graduationcap.fill", "cross.case.fill", "pills.fill", "gift.fill",
        "giftcard.fill", "banknote.fill", "creditcard.fill", "chart.line.uptrend.xyaxis", "briefcase.fill",
        "envelope.fill", "heart.fill", "airplane", "tram.fill", "ticket.fill", "tshirt.fill", "pawprint.fill",
        "leaf.fill", "sparkles", "wrench.and.screwdriver.fill", "phone.fill", "wifi", "ellipsis.circle.fill",
        "dollarsign.circle.fill", "yensign.circle.fill", "person.2.fill", "figure.run", "bed.double.fill",
        "washer.fill", "scissors", "paintbrush.fill", "camera.fill", "laptopcomputer", "headphones",
        "fuelpump.fill", "stroller.fill", "stethoscope"
    ]

    private static let colors: [String] = [
        "#3FA796", "#2F9E6E", "#4A90E2", "#4C8DD9", "#9B6BD6", "#8A7CC4",
        "#E86A92", "#E06464", "#E05C5C", "#F2994A", "#D08C3C", "#B08968",
        "#82B366", "#5AA9A3", "#8E9AA3", "#C9A227"
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    previewCard
                    nameField
                    iconPicker
                    colorPicker
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.pageBackground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .alert("提示", isPresented: $showError) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
        .onAppear(perform: prepare)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { nameFocused = false }
                    .font(.system(size: 15, weight: .semibold))
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button {
                Haptic.tap()
                onClose()
            } label: {
                Text("取消")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
                    .padding(.horizontal, 4)
                    .frame(height: 36)
            }
            Spacer()
            Text(isEditing ? "编辑分类" : "新建分类")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Spacer()
            Button {
                save()
            } label: {
                Text("保存")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 32)
                    .background(Theme.accent, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private var previewCard: some View {
        HStack(spacing: 12) {
            CategoryBadge(icon: icon, color: Color(hex: colorHex), size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "分类名称" : name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.primaryText)
                HStack(spacing: 5) {
                    Circle()
                        .fill(type.color)
                        .frame(width: 6, height: 6)
                    Text(type.title + "分类 · 预览")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("分类名称")
            TextField("例如：咖啡、房租、理财收益", text: $name)
                .font(.system(size: 15))
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { nameFocused = false }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
    }

    private var iconPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("图标")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                ForEach(Self.icons, id: \.self) { symbol in
                    Button {
                        Haptic.tap()
                        icon = symbol
                    } label: {
                        ZStack {
                            Circle()
                                .fill(icon == symbol ? Color(hex: colorHex) : Theme.cardBackground)
                            Image(systemName: symbol)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(icon == symbol ? Color.white : Theme.secondaryText)
                        }
                        .frame(height: 44)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            if icon == symbol {
                                Circle()
                                    .stroke(Color(hex: colorHex).opacity(0.35), lineWidth: 2)
                                    .padding(-3)
                            }
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var colorPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            label("颜色")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 8), spacing: 10) {
                ForEach(Self.colors, id: \.self) { hex in
                    Button {
                        Haptic.tap()
                        colorHex = hex
                    } label: {
                        ZStack {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 32, height: 32)
                            if colorHex == hex {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.secondaryText)
            .padding(.horizontal, 2)
    }

    private func prepare() {
        if let editing {
            name = editing.name
            icon = editing.icon
            colorHex = editing.colorHex
        } else {
            name = ""
            icon = "ellipsis.circle.fill"
            colorHex = type == .expense ? "#F2994A" : "#2F9E6E"
        }
    }

    private func save() {
        nameFocused = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorMessage = "请填写分类名称。"
            showError = true
            return
        }
        guard trimmed.count <= 8 else {
            errorMessage = "分类名称最多 8 个字，请再精简一些。"
            showError = true
            return
        }

        if var existing = editing {
            // 名称重复校验（排除自身）
            let duplicate = store.categories.contains { $0.type == existing.type && $0.id != existing.id && $0.name == trimmed }
            guard !duplicate else {
                errorMessage = "已有同名分类“\(trimmed)”，换一个名字吧。"
                showError = true
                return
            }
            existing.name = trimmed
            existing.icon = icon
            existing.colorHex = colorHex
            store.updateCategory(existing)
        } else {
            let created = store.addCategory(name: trimmed, icon: icon, colorHex: colorHex, type: type)
            guard created != nil else {
                errorMessage = "已有同名分类“\(trimmed)”，换一个名字吧。"
                showError = true
                return
            }
        }
        Haptic.success()
        onClose()
    }
}
