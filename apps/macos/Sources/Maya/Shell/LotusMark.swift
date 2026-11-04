import MayaUI
import SwiftUI

struct LotusMark: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let width = rect.width
        let height = rect.height
        let center = rect.midX
        let base = rect.maxY - height * 0.12
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: center, y: rect.minY), control: CGPoint(x: center - width * 0.18, y: base - height * 0.55))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center + width * 0.18, y: base - height * 0.55))
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: center - width * 0.28, y: rect.minY + height * 0.22), control: CGPoint(x: center - width * 0.35, y: base - height * 0.42))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center - width * 0.10, y: base - height * 0.35))
        path.move(to: CGPoint(x: center, y: base))
        path.addQuadCurve(to: CGPoint(x: center + width * 0.28, y: rect.minY + height * 0.22), control: CGPoint(x: center + width * 0.10, y: base - height * 0.35))
        path.addQuadCurve(to: CGPoint(x: center, y: base), control: CGPoint(x: center + width * 0.35, y: base - height * 0.42))
        return path
    }
}
