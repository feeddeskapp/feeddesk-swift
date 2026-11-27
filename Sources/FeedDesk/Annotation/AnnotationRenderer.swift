#if canImport(UIKit)
import CoreImage
import UIKit

enum AnnotationRenderer {
    static func pixelated(_ image: UIImage) -> UIImage? {
        guard let input = CIImage(image: image), let filter = CIFilter(name: "CIPixellate") else { return nil }
        let pixelWidth = image.size.width * image.scale
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(max(pixelWidth / 40, 8), forKey: kCIInputScaleKey)
        filter.setValue(CIVector(x: 0, y: 0), forKey: kCIInputCenterKey)
        guard
            let output = filter.outputImage?.cropped(to: input.extent),
            let cgImage = CIContext(options: nil).createCGImage(output, from: input.extent)
        else { return nil }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
    }

    static func render(_ image: UIImage, pixelated: UIImage?, shapes: [AnnotationShape], color: UIColor = UIColor(feedDeskHex: FeedDeskAppearance.coralHex) ?? .systemOrange) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        format.opaque = true
        let canvas = CGRect(origin: .zero, size: image.size)
        return UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            image.draw(in: canvas)
            let lineWidth = max(canvas.width * AnnotationGeometry.strokeRatio, 2)
            color.setStroke()
            for shape in shapes {
                switch shape.kind {
                case .blur(let normalized):
                    let rect = AnnotationGeometry.denormalize(normalized, in: canvas)
                    context.cgContext.saveGState()
                    context.cgContext.clip(to: rect)
                    if let pixelated {
                        pixelated.draw(in: canvas)
                    } else {
                        UIColor.black.setFill()
                        context.fill(rect)
                    }
                    context.cgContext.restoreGState()
                case .pen(let points):
                    let path = UIBezierPath()
                    path.lineWidth = lineWidth
                    path.lineCapStyle = .round
                    path.lineJoinStyle = .round
                    let mapped = points.map { AnnotationGeometry.denormalize($0, in: canvas) }
                    guard let first = mapped.first else { continue }
                    path.move(to: first)
                    mapped.dropFirst().forEach { path.addLine(to: $0) }
                    if mapped.count == 1 { path.addLine(to: first) }
                    path.stroke()
                case .arrow(let start, let end):
                    let from = AnnotationGeometry.denormalize(start, in: canvas)
                    let to = AnnotationGeometry.denormalize(end, in: canvas)
                    let head = AnnotationGeometry.arrowHead(from: from, to: to, length: canvas.width * AnnotationGeometry.arrowHeadRatio)
                    let path = UIBezierPath()
                    path.lineWidth = lineWidth
                    path.lineCapStyle = .round
                    path.lineJoinStyle = .round
                    path.move(to: from)
                    path.addLine(to: to)
                    path.move(to: head.0)
                    path.addLine(to: to)
                    path.addLine(to: head.1)
                    path.stroke()
                case .text(let text, let origin):
                    drawText(text, at: AnnotationGeometry.denormalize(origin, in: canvas), canvas: canvas, color: color)
                }
            }
        }
    }

    private static func drawText(_ text: String, at origin: CGPoint, canvas: CGRect, color: UIColor) {
        let fontSize = canvas.width * AnnotationGeometry.fontRatio
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: fontSize),
            .foregroundColor: color
        ]
        let string = text as NSString
        let bounds = string.boundingRect(
            with: CGSize(width: canvas.maxX - origin.x, height: .greatestFiniteMagnitude),
            options: .usesLineFragmentOrigin,
            attributes: attributes,
            context: nil
        )
        let textRect = CGRect(origin: origin, size: bounds.size)
        UIColor.white.withAlphaComponent(0.85).setFill()
        UIBezierPath(roundedRect: textRect.insetBy(dx: -fontSize * 0.25, dy: -fontSize * 0.15), cornerRadius: fontSize * 0.2).fill()
        string.draw(with: textRect, options: .usesLineFragmentOrigin, attributes: attributes, context: nil)
    }
}
#endif
