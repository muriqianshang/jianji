import SwiftUI

/// 快捷键记账页：类型切换 + 金额显示 + 分类快选 + 备注/日期 + 自定义数字键盘（支持加减运算）。
struct RecordView: View {
    var editing: LedgerEntry? = nil

    @EnvironmentObject private var store: LedgerStore
    @Environment(\.dismiss) private var dismiss

    @State private var type: EntryType = .expense
    @State private var display: String = "0"
    @State private var parts: [String] = []
    @State private var evaluatedPreview: String? = nil
    @State private var justEvaluated: Bool = false
    @State private var selectedCategoryID: UUID? = nil
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var showDatePicker: Bool = false
    @State private var showValidation: Bool = false
    @State private var validationMessage: String = ""

    @FocusState private var noteFocused: Bool

    private var isEditing: Bool { editing != nil }

    private var categories: [Category] {
        store.categories(for: type)
    }

    private var selectedCategory: Category? {
        if let id = selectedCategoryID, let found = categories.first(where: { $0.id == id }) {
            return found
        }
        return categories.first
    }

    private var expressionText: String {
        if let evaluatedPreview {
            return "\(evaluatedPreview) = \(display)"
        }
        if !parts.isEmpty {
            return (parts + [display]).joined(separator: " ")
        }
        return ""
    }

    private var dateLabel: String {
        if DateHelper.isSameDay(date, Date()) {
            return "今天 · \(DateHelper.shortDay(date))"
        }
        if DateHelper.isSameDay(date, DateHelper.startOfDay(Date().addingTimeInterval(-86400))) {
            return "昨天 · \(DateHelper.shortDay(date))"
        }
        return DateHelper.shortDay(date)
    }

    // MARK: - 视图

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topBar
                ScrollView {
                    VStack(spacing: 14) {
                        typeToggle
                        amountArea
                        categoryPicker
                        metaCard
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
                .scrollDismissesKeyboard(.interactively)
                .background(Theme.pageBackground)
                if !noteFocused {
                    keypad
                    saveArea
                }
            }
            .background(Theme.pageBackground.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { noteFocused = false }
                        .font(.system(size: 15, weight: .semibold))
                }
            }
            .sheet(isPresented: $showDatePicker) {
                datePickerSheet
            }
            .alert("提示", isPresented: $showValidation) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text(validationMessage)
            }
            .onAppear(perform: prepare)
        }
    }

    // MARK: - 顶部栏

    private var topBar: some View {
        HStack {
            Button {
                Haptic.tap()
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                    .frame(width: 34, height: 34)
                    .background(Theme.fill, in: Circle())
            }
            .accessibilityLabel("关闭")

            Spacer()
            Text(isEditing ? "编辑记录" : "记一笔")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Spacer()

            // 占位，保持标题居中
            Color.clear.frame(width: 34, height: 34)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    // MARK: - 类型切换

    private var typeToggle: some View {
        HStack(spacing: 0) {
            ForEach(EntryType.allCases) { item in
                Button {
                    guard type != item else { return }
                    Haptic.tap()
                    type = item
                    // 切换收支类型时，自动选中该类型下的第一个分类。
                    selectedCategoryID = store.categories(for: item).first?.id
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item == .expense ? "arrow.up.right" : "arrow.down.left")
                            .font(.system(size: 11, weight: .bold))
                        Text(item.title)
                            .font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(type == item ? Color.white : Theme.secondaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background {
                        if type == item {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(item.color)
                                .shadow(color: item.color.opacity(0.28), radius: 6, x: 0, y: 3)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - 金额显示区

    private var amountArea: some View {
        VStack(spacing: 6) {
            Text(expressionText.isEmpty ? " " : expressionText)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 20)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("¥")
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundStyle(type.color.opacity(0.9))
                Text(display)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.14), value: display)
                Text(type.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(type.color)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(type.color.opacity(0.12), in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 12)
            .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    // MARK: - 分类快选

    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("选择分类")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.secondaryText)
                Spacer()
                if categories.isEmpty {
                    Text("暂无分类，请到「分类」页添加")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.tertiaryText)
                }
            }
            .padding(.horizontal, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(categories) { category in
                        let isSelected = selectedCategory?.id == category.id
                        Button {
                            Haptic.tap()
                            selectedCategoryID = category.id
                        } label: {
                            VStack(spacing: 6) {
                                CategoryBadge(icon: category.icon, color: category.color, size: 46, selected: isSelected)
                                    .overlay {
                                        if isSelected {
                                            Circle()
                                                .stroke(category.color.opacity(0.35), lineWidth: 2)
                                                .frame(width: 52, height: 52)
                                        }
                                    }
                                Text(category.name)
                                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? Theme.primaryText : Theme.secondaryText)
                                    .lineLimit(1)
                            }
                            .frame(width: 58)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - 日期与备注

    private var metaCard: some View {
        VStack(spacing: 0) {
            Button {
                Haptic.tap()
                noteFocused = false
                showDatePicker = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 24)
                    Text("日期")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Theme.primaryText)
                    Spacer()
                    Text(dateLabel)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Theme.secondaryText)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.tertiaryText)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider()
                .overlay(Theme.separator.opacity(0.4))
                .padding(.leading, 48)

            HStack(spacing: 10) {
                Image(systemName: "pencil.line")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                TextField("备注（选填）", text: $note)
                    .font(.system(size: 14))
                    .focused($noteFocused)
                    .submitLabel(.done)
                    .onSubmit { noteFocused = false }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .background(Theme.cardBackground, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    // MARK: - 数字键盘

    private var keypad: some View {
        VStack(spacing: 8) {
            keypadRow(["7", "8", "9", "delete"])
            keypadRow(["4", "5", "6", "+"])
            keypadRow(["1", "2", "3", "-"])
            keypadRow(["clear", "0", ".", "="])
        }
        .padding(.horizontal, 14)
        .padding(.top, 8)
    }

    private func keypadRow(_ keys: [String]) -> some View {
        HStack(spacing: 8) {
            ForEach(keys, id: \.self) { key in
                keypadButton(key)
            }
        }
    }

    @ViewBuilder
    private func keypadButton(_ key: String) -> some View {
        switch key {
        case "delete":
            Button {
                Haptic.tap()
                backspace()
            } label: {
                keypadLabel(icon: "delete.left", tint: Theme.secondaryText, background: Theme.fill)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("退格")

        case "+", "-":
            Button {
                Haptic.tap()
                inputOperator(key)
            } label: {
                keypadLabel(text: key, tint: Theme.accent, background: Theme.accent.opacity(0.13), bold: true)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel(key == "+" ? "加" : "减")

        case "clear":
            Button {
                Haptic.tap()
                clearAll()
            } label: {
                keypadLabel(text: "C", tint: Theme.expense, background: Theme.expense.opacity(0.11), bold: true)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("清零")

        case "=":
            Button {
                Haptic.tap()
                inputEquals()
            } label: {
                keypadLabel(text: "=", tint: .white, background: Theme.accent, bold: true)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("等于")

        case ".":
            Button {
                Haptic.tap()
                inputDot()
            } label: {
                keypadLabel(text: ".", tint: Theme.primaryText, background: Theme.cardBackground, bold: true)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("小数点")

        default:
            Button {
                Haptic.tap()
                inputDigit(key)
            } label: {
                keypadLabel(text: key, tint: Theme.primaryText, background: Theme.cardBackground)
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel(key)
        }
    }

    private func keypadLabel(text: String? = nil, icon: String? = nil, tint: Color, background: Color, bold: Bool = false) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(background)
                .shadow(color: Color.black.opacity(0.04), radius: 2, x: 0, y: 1)
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(tint)
            } else if let text {
                Text(text)
                    .font(.system(size: 22, weight: bold ? .semibold : .medium, design: .rounded))
                    .foregroundStyle(tint)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 50)
        .contentShape(Rectangle())
    }

    // MARK: - 保存区

    private var saveArea: some View {
        Button {
            save()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isEditing ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                Text(isEditing ? "保存修改" : "保存这笔记录")
                    .font(.system(size: 16, weight: .semibold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(
                LinearGradient(
                    colors: [Theme.accentLight, Theme.accent],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .shadow(color: Theme.accent.opacity(0.28), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    // MARK: - 日期选择

    private var datePickerSheet: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DatePicker("选择日期", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .tint(Theme.accent)
                    .padding(.horizontal, 8)
                Spacer(minLength: 0)
            }
            .background(Theme.pageBackground.ignoresSafeArea())
            .navigationTitle("选择日期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("今天") {
                        date = Date()
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        showDatePicker = false
                    }
                    .font(.system(size: 14, weight: .semibold))
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    // MARK: - 初始化

    private func prepare() {
        if let editing {
            type = editing.type
            display = Self.flexibleString(editing.amount)
            selectedCategoryID = editing.categoryID
            date = editing.date
            note = editing.note
        } else {
            let first = store.categories(for: .expense).first
            selectedCategoryID = first?.id
            date = Date()
        }
    }

    // MARK: - 键盘逻辑

    private func inputDigit(_ digit: String) {
        if justEvaluated {
            display = "0"
            justEvaluated = false
            evaluatedPreview = nil
        }
        if display == "0" {
            display = digit
            return
        }
        if let dotIndex = display.firstIndex(of: ".") {
            let decimals = display[display.index(after: dotIndex)...]
            if decimals.count >= 2 { return }
        } else {
            if display.count >= 9 { return }
        }
        display += digit
    }

    private func inputDot() {
        if justEvaluated {
            display = "0"
            justEvaluated = false
            evaluatedPreview = nil
        }
        if display.contains(".") { return }
        display = display.isEmpty ? "0." : display + "."
    }

    private func backspace() {
        if justEvaluated {
            display = "0"
            justEvaluated = false
            evaluatedPreview = nil
            return
        }
        if display.count <= 1 {
            display = "0"
        } else {
            display.removeLast()
            if display.isEmpty { display = "0" }
        }
    }

    private func clearAll() {
        display = "0"
        parts = []
        justEvaluated = false
        evaluatedPreview = nil
    }

    private func inputOperator(_ op: String) {
        justEvaluated = false
        if let last = parts.last, last == "+" || last == "-" {
            parts[parts.count - 1] = op
            return
        }
        if parts.isEmpty && display == "0" { return }
        parts.append(display)
        parts.append(op)
        display = "0"
        evaluatedPreview = nil
    }

    private func inputEquals() {
        if parts.isEmpty {
            justEvaluated = true
            evaluatedPreview = nil
            return
        }
        let preview = (parts + [display]).joined(separator: " ")
        var result = evaluate()
        if result < 0 {
            result = 0
            validationMessage = "计算结果不能为负数，已按 0 处理。"
            showValidation = true
        }
        evaluatedPreview = preview
        parts = []
        display = Self.flexibleString((result * 100).rounded() / 100)
        justEvaluated = true
    }

    /// 计算当前表达式（parts + 当前显示数字）的结果，只支持加、减。
    private func evaluate() -> Double {
        guard !parts.isEmpty else {
            return Money.inputAmount(from: display)
        }
        var tokens = parts
        tokens.append(display)
        var result = Money.inputAmount(from: tokens.first ?? "0")
        var index = 1
        while index + 1 < tokens.count {
            let op = tokens[index]
            let value = Money.inputAmount(from: tokens[index + 1])
            if op == "+" {
                result += value
            } else if op == "-" {
                result -= value
            }
            index += 2
        }
        return result
    }

    private static func flexibleString(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() {
            return String(format: "%.0f", rounded)
        }
        var text = String(format: "%.2f", rounded)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }

    // MARK: - 保存

    private func save() {
        noteFocused = false

        guard let category = selectedCategory else {
            validationMessage = "当前没有可用分类，请先到「分类」页添加一个分类。"
            showValidation = true
            return
        }

        var amount = evaluate()
        amount = (amount * 100).rounded() / 100
        guard amount > 0 else {
            Haptic.warning()
            validationMessage = "请先输入大于 0 的金额。"
            showValidation = true
            return
        }
        guard amount <= 99_999_999.99 else {
            Haptic.warning()
            validationMessage = "金额过大，请控制在 1 亿以内。"
            showValidation = true
            return
        }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = String(trimmedNote.prefix(60))

        if var existing = editing {
            existing.type = type
            existing.amount = amount
            existing.categoryID = category.id
            existing.categoryName = category.name
            existing.categoryIcon = category.icon
            existing.categoryHex = category.colorHex
            existing.note = finalNote
            existing.date = date
            store.updateEntry(existing)
        } else {
            store.addEntry(type: type, amount: amount, category: category, note: finalNote, date: date)
        }

        Haptic.success()
        dismiss()
    }
}

/// 键盘按键的按压缩放反馈。
struct KeypadButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
