#if canImport(UIKit)
import CoreGraphics
import Foundation

struct AnnotationShape: Identifiable, Equatable {
    enum Kind: Equatable {
        case pen([CGPoint])
        case arrow(CGPoint, CGPoint)
        case text(String, CGPoint)
        case blur(CGRect)
    }

    let id: UUID
    var kind: Kind

    init(id: UUID = UUID(), kind: Kind) {
        self.id = id
        self.kind = kind
    }
}

enum AnnotationTool: CaseIterable, Identifiable {
    case pen
    case arrow
    case text
    case blur

    var id: Self { self }

    var labelKey: String {
        switch self {
        case .pen: return "annotate.draw"
        case .arrow: return "annotate.arrow"
        case .text: return "annotate.text"
        case .blur: return "annotate.blur"
        }
    }

    var symbolName: String {
        switch self {
        case .pen: return "scribble"
        case .arrow: return "arrow.up.right"
        case .text: return "textformat"
        case .blur: return "eye.slash"
        }
    }
}

enum AnnotationGeometry {
    static let strokeRatio: CGFloat = 0.008
    static let fontRatio: CGFloat = 0.045
    static let arrowHeadRatio: CGFloat = 0.045
    static let minimumShapeSize: CGFloat = 0.01

    static func fitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(
            x: (container.width - size.width) / 2,
            y: (container.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    static func normalize(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        guard rect.width > 0, rect.height > 0 else { return .zero }
        return CGPoint(
            x: min(max((point.x - rect.minX) / rect.width, 0), 1),
            y: min(max((point.y - rect.minY) / rect.height, 0), 1)
        )
    }

    static func denormalize(_ point: CGPoint, in rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
    }

    static func denormalize(_ normalized: CGRect, in rect: CGRect) -> CGRect {
        CGRect(
            x: rect.minX + normalized.minX * rect.width,
            y: rect.minY + normalized.minY * rect.height,
            width: normalized.width * rect.width,
            height: normalized.height * rect.height
        )
    }

    static func rect(from start: CGPoint, to end: CGPoint) -> CGRect {
        CGRect(x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
    }

    static func arrowHead(from start: CGPoint, to end: CGPoint, length: CGFloat) -> (CGPoint, CGPoint) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let spread = CGFloat.pi / 7
        return (
            CGPoint(x: end.x - length * cos(angle - spread), y: end.y - length * sin(angle - spread)),
            CGPoint(x: end.x - length * cos(angle + spread), y: end.y - length * sin(angle + spread))
        )
    }

    static func isMeaningful(_ shape: AnnotationShape) -> Bool {
        switch shape.kind {
        case .pen(let points):
            return !points.isEmpty
        case .arrow(let start, let end):
            return hypot(end.x - start.x, end.y - start.y) > minimumShapeSize
        case .blur(let rect):
            return rect.width > minimumShapeSize && rect.height > minimumShapeSize
        case .text(let text, _):
            return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }
}
#endif
