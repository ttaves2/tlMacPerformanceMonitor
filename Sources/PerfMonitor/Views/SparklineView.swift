import Charts
import SwiftUI

/// A small area+line chart of recent values. `maxValue` nil means auto-scale.
struct SparklineView: View {
    var values: [Double]
    var capacity: Int
    var color: Color
    var maxValue: Double? = 1

    var body: some View {
        let top = maxValue ?? max(values.max() ?? 0, 1)
        // Right-align so new samples enter from the right edge.
        let offset = capacity - values.count
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                AreaMark(x: .value("t", index + offset), y: .value("v", min(value, top)))
                    .foregroundStyle(color.opacity(0.18))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("t", index + offset), y: .value("v", min(value, top)))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                    .interpolationMethod(.monotone)
            }
        }
        .chartXScale(domain: 0...(capacity - 1))
        .chartYScale(domain: 0...top)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 36)
    }
}
