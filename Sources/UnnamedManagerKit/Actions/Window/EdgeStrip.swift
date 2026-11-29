import CoreGraphics

/// The edge strip (spec v25): how Tidy Windows and Arrange Windows make
/// room for windows pinned in place. A pinned window that covers a whole
/// side of the area left, to within one step, takes a strip from its far
/// edge to that side, rounded out to a step; the layout uses the rest,
/// which is still a rectangle. Windows are taken one at a time, in the
/// order they were pinned. Any other pinned window floats.
public enum EdgeStrip {
    public struct Result: Sendable, Equatable {
        /// What's left of the usable area for the layout.
        public var area: CGRect
        /// The pinned windows that took a strip, by index.
        public var strips: [Int]
        /// The pinned windows that float, by index.
        public var floating: [Int]
    }

    /// - Parameters:
    ///   - usable: the display's usable area.
    ///   - steps: the display's steps, which the strips round out to.
    ///   - pinned: the frames of the windows pinned in place on the display,
    ///     in the order they were pinned.
    public static func area(usable: CGRect, steps: WindowSteps, pinned: [CGRect]) -> Result {
        let steps = steps.clamped
        let stepWidth = usable.width / CGFloat(steps.across), stepHeight = usable.height / CGFloat(steps.down)
        // Step lines, as Steps places them, measured from the usable area.
        func lineX(_ i: Int) -> CGFloat { usable.minX + (CGFloat(i) * stepWidth).rounded() }
        func lineY(_ i: Int) -> CGFloat { usable.minY + (CGFloat(i) * stepHeight).rounded() }
        func up(_ v: CGFloat, _ step: CGFloat, _ origin: CGFloat) -> Int { Int(((v - origin) / step - 0.001).rounded(.up)) }
        func down(_ v: CGFloat, _ step: CGFloat, _ origin: CGFloat) -> Int { Int(((v - origin) / step + 0.001).rounded(.down)) }

        var area = usable
        var result = Result(area: usable, strips: [], floating: [])
        for (index, frame) in pinned.enumerated() {
            let tall = frame.minY <= area.minY + stepHeight && frame.maxY >= area.maxY - stepHeight
            let wide = frame.minX <= area.minX + stepWidth && frame.maxX >= area.maxX - stepWidth
            // Each side the window covers, with the area it would leave.
            var options: [CGRect] = []
            if tall, abs(frame.minX - area.minX) <= stepWidth {
                let edge = lineX(up(frame.maxX, stepWidth, usable.minX))
                options.append(CGRect(x: edge, y: area.minY, width: area.maxX - edge, height: area.height))
            }
            if tall, abs(frame.maxX - area.maxX) <= stepWidth {
                let edge = lineX(down(frame.minX, stepWidth, usable.minX))
                options.append(CGRect(x: area.minX, y: area.minY, width: edge - area.minX, height: area.height))
            }
            if wide, abs(frame.minY - area.minY) <= stepHeight {
                let edge = lineY(up(frame.maxY, stepHeight, usable.minY))
                options.append(CGRect(x: area.minX, y: edge, width: area.width, height: area.maxY - edge))
            }
            if wide, abs(frame.maxY - area.maxY) <= stepHeight {
                let edge = lineY(down(frame.minY, stepHeight, usable.minY))
                options.append(CGRect(x: area.minX, y: area.minY, width: area.width, height: edge - area.minY))
            }
            // The strip must leave at least one step each way; of the sides that
            // do, the narrowest strip wins, so the most room is left.
            let left = options.filter { $0.width >= stepWidth - 0.5 && $0.height >= stepHeight - 0.5 }
            if let best = left.max(by: { $0.width * $0.height < $1.width * $1.height }) {
                area = best
                result.strips.append(index)
            } else {
                result.floating.append(index)
            }
        }
        result.area = area
        return result
    }
}
