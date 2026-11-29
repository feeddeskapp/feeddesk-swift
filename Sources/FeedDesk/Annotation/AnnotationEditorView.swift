#if canImport(UIKit)
import FeedDeskCore
import SwiftUI

struct AnnotationEditorView: View {
    let image: UIImage
    let pixelated: UIImage?
    let onCancel: () -> Void
    let onDone: ([AnnotationShape]) -> Void

    @State private var shapes: [AnnotationShape]
    @State private var tool: AnnotationTool = .pen
    @State private var draft: AnnotationShape?
    @State private var dragStart: CGPoint?
    @State private var pendingTextPoint: CGPoint?
    @State private var pendingText = ""
    @FocusState private var isTextFocused: Bool

    @Environment(\.feedDeskLocalizer) private var t
    @Environment(\.feedDeskAppearance) private var appearance

    init(
        image: UIImage,
        pixelated: UIImage?,
        shapes: [AnnotationShape],
        onCancel: @escaping () -> Void,
        onDone: @escaping ([AnnotationShape]) -> Void
    ) {
        self.image = image
        self.pixelated = pixelated
        self.onCancel = onCancel
        self.onDone = onDone
        _shapes = State(initialValue: shapes)
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                canvas
                    .padding(12)
                if pendingTextPoint != nil {
                    textEntry
                }
                toolbar
            }
            .background(appearance.background(or: .secondarySystemBackground).ignoresSafeArea())
            .navigationTitle(t("annotate.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("action.cancel"), action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("annotate.done")) {
                        commitPendingText()
                        onDone(shapes)
                    }
                    .font(appearance.font(.body).weight(.semibold))
                }
            }
        }
        .navigationViewStyle(.stack)
        .tint(appearance.primary)
    }

    private var canvas: some View {
        GeometryReader { proxy in
            let rect = AnnotationGeometry.fitRect(imageSize: image.size, in: proxy.size)
            let visibleShapes = shapes + (draft.map { [$0] } ?? [])
            Canvas { context, _ in
                AnnotationCanvasPainter.paint(
                    in: &context,
                    image: image,
                    pixelated: pixelated,
                    shapes: visibleShapes,
                    rect: rect,
                    color: Color(appearance.annotation)
                )
            }
            .contentShape(Rectangle())
            .gesture(drawingGesture(in: rect))
            .accessibilityElement()
            .accessibilityLabel(t("annotate.title"))
            .accessibilityAddTraits(.isImage)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private var textEntry: some View {
        HStack(spacing: 10) {
            TextField(t("annotate.textPlaceholder"), text: $pendingText)
                .focused($isTextFocused)
                .submitLabel(.done)
                .onSubmit(commitPendingText)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel(t("annotate.textPlaceholder"))
            Button(t("annotate.done"), action: commitPendingText)
                .font(appearance.font(.body).weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(appearance.background(or: .systemBackground))
    }

    private var toolbar: some View {
        HStack(spacing: 4) {
            ForEach(AnnotationTool.allCases) { item in
                Button {
                    commitPendingText()
                    tool = item
                } label: {
                    ToolLabel(title: t(item.labelKey), symbol: item.symbolName, isSelected: tool == item)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t(item.labelKey))
                .accessibilityAddTraits(tool == item ? .isSelected : [])
            }
            Divider().frame(height: 32)
            Button {
                pendingTextPoint = nil
                if !shapes.isEmpty { shapes.removeLast() }
            } label: {
                ToolLabel(title: t("annotate.undo"), symbol: "arrow.uturn.backward", isSelected: false)
            }
            .buttonStyle(.plain)
            .disabled(shapes.isEmpty)
            .opacity(shapes.isEmpty ? 0.4 : 1)
            .accessibilityLabel(t("annotate.undo"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(appearance.background(or: .systemBackground).ignoresSafeArea(edges: .bottom))
    }

    private func drawingGesture(in rect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let point = AnnotationGeometry.normalize(value.location, in: rect)
                switch tool {
                case .pen:
                    if case .pen(var points)? = draft?.kind {
                        points.append(point)
                        draft?.kind = .pen(points)
                    } else {
                        draft = AnnotationShape(kind: .pen([point]))
                    }
                case .arrow:
                    let start = dragStart ?? point
                    dragStart = start
                    draft = AnnotationShape(id: draft?.id ?? UUID(), kind: .arrow(start, point))
                case .blur:
                    let start = dragStart ?? point
                    dragStart = start
                    draft = AnnotationShape(id: draft?.id ?? UUID(), kind: .blur(AnnotationGeometry.rect(from: start, to: point)))
                case .text:
                    break
                }
            }
            .onEnded { value in
                if tool == .text {
                    commitPendingText()
                    pendingTextPoint = AnnotationGeometry.normalize(value.location, in: rect)
                    pendingText = ""
                    isTextFocused = true
                } else if let draft, AnnotationGeometry.isMeaningful(draft) {
                    shapes.append(draft)
                }
                draft = nil
                dragStart = nil
            }
    }

    private func commitPendingText() {
        guard let point = pendingTextPoint else { return }
        let shape = AnnotationShape(kind: .text(pendingText.trimmingCharacters(in: .whitespacesAndNewlines), point))
        if AnnotationGeometry.isMeaningful(shape) {
            shapes.append(shape)
        }
        pendingTextPoint = nil
        pendingText = ""
        isTextFocused = false
    }
}

private struct ToolLabel: View {
    let title: String
    let symbol: String
    let isSelected: Bool

    @Environment(\.feedDeskAppearance) private var appearance

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(appearance.font(.title3))
            Text(title)
                .font(appearance.font(.caption2))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .foregroundColor(isSelected ? appearance.onPrimary : appearance.text)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(
            RoundedRectangle(cornerRadius: appearance.radius(10), style: .continuous)
                .fill(isSelected ? appearance.primary : Color.clear)
        )
        .contentShape(Rectangle())
    }
}

enum AnnotationCanvasPainter {
    static func paint(
        in context: inout GraphicsContext,
        image: UIImage,
        pixelated: UIImage?,
        shapes: [AnnotationShape],
        rect: CGRect,
        color: Color
    ) {
        context.draw(Image(uiImage: image), in: rect)
        let lineWidth = max(rect.width * AnnotationGeometry.strokeRatio, 2)
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        for shape in shapes {
            switch shape.kind {
            case .blur(let normalized):
                let area = AnnotationGeometry.denormalize(normalized, in: rect)
                if let pixelated {
                    context.drawLayer { layer in
                        layer.clip(to: Path(area))
                        layer.draw(Image(uiImage: pixelated), in: rect)
                    }
                } else {
                    context.fill(Path(area), with: .color(.black))
                }
                context.stroke(Path(area), with: .color(.white.opacity(0.7)), lineWidth: 1)
            case .pen(let points):
                let mapped = points.map { AnnotationGeometry.denormalize($0, in: rect) }
                guard let first = mapped.first else { continue }
                var path = Path()
                path.move(to: first)
                mapped.dropFirst().forEach { path.addLine(to: $0) }
                if mapped.count == 1 { path.addLine(to: first) }
                context.stroke(path, with: .color(color), style: style)
            case .arrow(let start, let end):
                let from = AnnotationGeometry.denormalize(start, in: rect)
                let to = AnnotationGeometry.denormalize(end, in: rect)
                let head = AnnotationGeometry.arrowHead(from: from, to: to, length: rect.width * AnnotationGeometry.arrowHeadRatio)
                var path = Path()
                path.move(to: from)
                path.addLine(to: to)
                path.move(to: head.0)
                path.addLine(to: to)
                path.addLine(to: head.1)
                context.stroke(path, with: .color(color), style: style)
            case .text(let text, let origin):
                let fontSize = rect.width * AnnotationGeometry.fontRatio
                let resolved = context.resolve(
                    Text(text).font(.system(size: fontSize, weight: .bold)).foregroundColor(color)
                )
                let position = AnnotationGeometry.denormalize(origin, in: rect)
                let size = resolved.measure(in: CGSize(width: max(rect.maxX - position.x, 1), height: .infinity))
                let textRect = CGRect(origin: position, size: size)
                context.fill(
                    Path(roundedRect: textRect.insetBy(dx: -fontSize * 0.25, dy: -fontSize * 0.15), cornerRadius: fontSize * 0.2),
                    with: .color(.white.opacity(0.85))
                )
                context.draw(resolved, in: textRect)
            }
        }
    }
}
#endif
