import AppKit

final class TerminalSplitLayout: NSSplitView, NSSplitViewDelegate {
    private var ratio: CGFloat = 0.5
    private var isSizing = false
    private var lastSize = NSSize.zero

    init(isVertical: Bool = false) {
        super.init(frame: .zero)
        self.isVertical = isVertical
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
        let total = isVertical ? bounds.width : bounds.height
        let available = total - dividerThickness
        guard available > 0 else { return }
        let first = isVertical ? subviews[0].frame.width : subviews[0].frame.height
        ratio = min(1, max(0, first / available))
    }

    func splitView(_ splitView: NSSplitView, constrainSplitPosition position: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat {
        let total = isVertical ? bounds.width : bounds.height
        let available = max(0, total - dividerThickness)
        let minimum = min(isVertical ? 140 : 88, available / 2)
        return min(max(position, minimum), available - minimum)
    }

    private func sizePanes() {
        let extent = isVertical ? bounds.width : bounds.height
        let cross = isVertical ? bounds.height : bounds.width
        guard !isSizing, subviews.count == 2, cross > 0, extent > dividerThickness else { return }
        isSizing = true
        defer { isSizing = false }
        let total = extent - dividerThickness
        let first = constrainSplitPosition(floor(total * ratio))
        let second = total - first
        if isVertical {
            subviews[0].frame = NSRect(x: bounds.minX, y: bounds.minY, width: first, height: bounds.height)
            subviews[1].frame = NSRect(x: bounds.minX + first + dividerThickness, y: bounds.minY, width: second, height: bounds.height)
        } else {
            let topY = isFlipped ? bounds.minY : bounds.minY + second + dividerThickness
            let bottomY = isFlipped ? bounds.minY + first + dividerThickness : bounds.minY
            subviews[0].frame = NSRect(x: bounds.minX, y: topY, width: bounds.width, height: first)
            subviews[1].frame = NSRect(x: bounds.minX, y: bottomY, width: bounds.width, height: second)
        }
        lastSize = bounds.size
    }

    private func constrainSplitPosition(_ position: CGFloat) -> CGFloat {
        splitView(self, constrainSplitPosition: position, ofSubviewAt: 0)
    }
}
