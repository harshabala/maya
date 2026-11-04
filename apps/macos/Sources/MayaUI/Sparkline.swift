import Charts
import SwiftUI

public struct Sparkline: View {
    private let values: [Double]
    @Environment(\.colorScheme) private var colorScheme

    public init(values: [Double]) {
        self.values = values
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        if values.count < 2 {
            Capsule()
                .fill(palette.hairline)
                .frame(height: 2)
                .frame(maxHeight: .infinity, alignment: .center)
        } else {
            chart(palette)
        }
    }

    private func chart(_ palette: MayaPalette) -> some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                LineMark(
                    x: .value("Index", index),
                    y: .value("Value", value)
                )
                .foregroundStyle(palette.lotus)
                .interpolationMethod(.catmullRom)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartPlotStyle { plot in
            plot.background(Color.clear)
        }
    }
}
