import AppKit

final class TerminalSplitLayout: NSSplitView, NSSplitViewDelegate {
    private var ratio: CGFloat = 0.5
    private var isSizing = false
    private var lastSize = NSSize.zero

    init() {
        super.init(frame: .zero)
        isVertical = false
        dividerStyle = .thin
        delegate = self
    }

    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        if bounds.size != lastSize { sizePanes() }
    }

    func splitView(_ splitView: NSSplitView, resizeSubviewsWithOldSize oldSize: NSSize) {
        sizePanes()
    }

    func splitViewDidResizeSubviews(_ notification: Notification) {
        guard !isSizing, subviews.count == 2, bounds.size == lastSize else { return }
        let available = bounds.height - dividerThickness
        guard available > 0 else { return }
        ratio = min(1, max(0, subviews[0].frame.height / available))
    }

    func splitView(_ splitView: NSSplitView, constrainSplitPosition position: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        let available = max(0, bounds.height - dividerThickness)
        let minimum = min(88, available / 2)
        return min(max(position, minimum), available - minimum)
    }

    private func sizePanes() {
        guard !isSizing, subviews.count == 2, bounds.width > 0, bounds.height > dividerThickness else { return }
        isSizing = true
        defer { isSizing = false }
        let total = bounds.height - dividerThickness
        let top = constrainSplitPosition(floor(total * ratio))
        let bottom = total - top
        let topY = isFlipped ? bounds.minY : bounds.minY + bottom + dividerThickness
        let bottomY = isFlipped ? bounds.minY + top + dividerThickness : bounds.minY
        subviews[0].frame = NSRect(x: bounds.minX, y: topY, width: bounds.width, height: top)
        subviews[1].frame = NSRect(x: bounds.minX, y: bottomY, width: bounds.width, height: bottom)
        lastSize = bounds.size
    }

    private func constrainSplitPosition(_ position: CGFloat) -> CGFloat {
        splitView(self, constrainSplitPosition: position, ofSubviewAt: 0)
    }
}
