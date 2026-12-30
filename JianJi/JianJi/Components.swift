import SwiftUI
import UIKit

// MARK: - 分类图标徽章

/// 圆形分类图标，用于分类列表、账目行与分类选择。
struct CategoryBadge: View {
    let icon: String
    let color: Color
    var size: CGFloat = 40
    var selected: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(selected ? color : color.opacity(0.14))
            Image(systemName: icon)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(selected ? Color.white : color)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 导出分享

/// 待分享的导出文件。
struct ExportFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// 系统分享面板（用于把 CSV 发给微信、邮件、文件等）。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - 空状态

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.accent.opacity(0.10))
                    .frame(width: 76, height: 76)
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.primaryText)
            Text(message)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 28)
            if let actionTitle {
                Button(actionTitle) { action?() }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(Theme.accent, in: Capsule())
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
    }
}

// MARK: - 环形图

struct DonutSlice: Identifiable {
    let id = UUID()
    let color: Color
    let value: Double
}

/// 分类占比环形图，中心显示合计。
struct DonutChart: View {
    let slices: [DonutSlice]
    let centerTitle: String
    let centerSubtitle: String
    var lineWidth: CGFloat = 20
    var size: CGFloat = 176

    private struct Segment: Identifiable {
        let id = UUID()
        let color: Color
        let start: CGFloat
        let end: CGFloat
    }

    private var segments: [Segment] {
        let total = slices.reduce(0) { $0 + max($1.value, 0) }
        guard total > 0 else { return [] }
        let gap: CGFloat = slices.count > 1 ? 0.006 : 0
        var cursor: CGFloat = 0
        var result: [Segment] = []
        for slice in slices {
            let fraction = CGFloat(max(slice.value, 0) / total)
            guard fraction > 0 else { continue }
            let start = cursor
            let end = min(cursor + fraction, 1)
            let gapStart = fraction > 0.02 ? gap / 2 : 0
            let gapEnd = fraction > 0.02 ? gap / 2 : 0
            let adjustedStart = start + gapStart
            let adjustedEnd = end - gapEnd
            if adjustedEnd > adjustedStart {
                result.append(Segment(color: slice.color, start: adjustedStart, end: adjustedEnd))
            }
            cursor = end
        }
        return result
    }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Theme.fill, lineWidth: lineWidth)
            ForEach(segments) { segment in
                Circle()
                    .trim(from: segment.start, to: segment.end)
                    .stroke(segment.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 3) {
                Text(centerTitle)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(centerSubtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.secondaryText)
            }
            .padding(.horizontal, lineWidth + 10)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 趋势柱状图

struct TrendBucket: Identifiable {
    let id = UUID()
    let label: String
    let expense: Double
    let income: Double
}

/// 每日 / 每月收支趋势柱状图。
/// 只绘制当前选中的一种类型（支出或收入），避免“工资 9500 元”把日常支出压成一条线。
struct TrendBarChart: View {
    let buckets: [TrendBucket]
    let type: EntryType
    var plotHeight: CGFloat = 118

    private var maxValue: Double {
        let peak = buckets.map { value(of: $0) }.max() ?? 0
        return max(peak, 1)
    }

    private func value(of bucket: TrendBucket) -> Double {
        type == .expense ? bucket.expense : bucket.income
    }

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: buckets.count > 14 ? 2 : 8) {
                    ForEach(buckets) { bucket in
                        bar(bucket: bucket, maxHeight: geo.size.height)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: plotHeight)

            HStack(spacing: 0) {
                ForEach(buckets.indices, id: \.self) { index in
                    Text(showLabel(index) ? buckets[index].label : " ")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Theme.tertiaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func showLabel(_ index: Int) -> Bool {
        if buckets.count <= 12 { return true }
        return index % 7 == 0
    }

    private func bar(bucket: TrendBucket, maxHeight: CGFloat) -> some View {
        let v = value(of: bucket)
        let ratio = min(max(v / maxValue, 0), 1)
        let barHeight: CGFloat = v > 0 ? max(3, maxHeight * CGFloat(ratio)) : 2
        return RoundedRectangle(cornerRadius: 3, style: .continuous)
            .fill(v > 0 ? type.color.opacity(0.9) : Theme.fill)
            .frame(maxWidth: .infinity)
            .frame(height: barHeight)
            .frame(maxHeight: maxHeight, alignment: .bottom)
    }
}

// MARK: - List 透明行

extension View {
    /// 把 List 中的一行设为通栏透明（用于卡片式内容）。
    func plainListRow(top: CGFloat = 0, bottom: CGFloat = 8) -> some View {
        self
            .listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
