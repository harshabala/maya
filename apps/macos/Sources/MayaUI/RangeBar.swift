import MayaKit
import SwiftUI

/// A labelled track. With no OEM or personal band the track stays empty.
public struct RangeBar: View {
    private let reading: Reading
    private let label: String
    private let oem: RangeBand?
    private let personal: RangeBand?
    @Environment(\.colorScheme) private var colorScheme

    public init(reading: Reading, label: String, oem: RangeBand? = nil, personal: RangeBand? = nil) {
        self.reading = reading
        self.label = label
        self.oem = oem
        self.personal = personal
    }

    public var body: some View {
        let palette = MayaPalette(colorScheme)
        let domain = RangeGeometry.domain(oem: oem, personal: personal)
        VStack(alignment: .leading, spacing: MayaSpace.s8) {
            Text(label)
                .font(MayaType.caption)
                .foregroundStyle(palette.muted)
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.hairline)
                    if let domain {
                        if let oem {
                            band(oem, in: domain, width: width)
                                .fill(palette.hairlineStrong)
                        }
                        if let personal {
                            band(personal, in: domain, width: width)
                                .stroke(palette.lotus, lineWidth: 1)
                        }
                        if let value = reading.value,
                           let fraction = RangeGeometry.fraction(value: value, low: domain.low, high: domain.high) {
                            Circle()
                                .fill(palette.lotus)
                                .frame(width: 8, height: 8)
                                .offset(x: max(0, width * fraction - 4))
                        }
                    }
                }
            }
            .frame(height: 8)
            if domain == nil {
                Text("No range")
                    .font(MayaType.caption)
                    .foregroundStyle(palette.faint)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(reading.accessibilityText(label: label))
    }

    private func band(_ band: RangeBand, in domain: (low: Double, high: Double), width: CGFloat) -> Path {
        let start = RangeGeometry.fraction(value: band.low, low: domain.low, high: domain.high) ?? 0
        let end = RangeGeometry.fraction(value: band.high, low: domain.low, high: domain.high) ?? 1
        let x = width * start
        let w = max(2, width * (end - start))
        return Path(roundedRect: CGRect(x: x, y: 0, width: w, height: 8), cornerRadius: 4)
    }
}
