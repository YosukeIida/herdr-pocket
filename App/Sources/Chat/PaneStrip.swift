import SwiftUI
import HerdrKit

/// The tab's panes under the bar: each one's place in the desktop's split, its name and its status.
struct PaneStrip: View {
    let tab: TabRef
    let current: String
    let select: (PaneRef) -> Void
    @Environment(AppStore.self) private var store

    var body: some View {
        let names = Names.paneNames(tab.panes, terminals: store.terminals)
        let shown = tab.panes.first { $0.terminal == current }?.id
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(tab.panes.enumerated()), id: \.element.id) { i, pane in
                        chip(pane, name: names[i], index: i, on: pane.id == shown)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
            .onAppear { proxy.scrollTo(shown, anchor: .center) }
            .onChange(of: shown) { _, id in withAnimation { proxy.scrollTo(id, anchor: .center) } }
        }
        .frame(height: 44)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) { HC.border.frame(height: HM.hairline) }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func chip(_ pane: PaneRef, name: String, index: Int, on: Bool) -> some View {
        let attention = pane.terminal.map { store.attention(of: $0) } ?? .none
        return Button { if !on { select(pane) } } label: {
            HStack(spacing: 6) {
                LayoutGlyph(rects: tab.panes.map(\.rect), index: index, on: on)
                Text(name)
                    .font(HF.ui(13.5, on ? .semibold : .medium))
                    .foregroundStyle(on ? HC.fg : HC.muted)
                    .lineLimit(1)
                    .frame(maxWidth: 96)
                    .fixedSize()
                if !on { StatusMark(attention: attention, compact: true) }
            }
            .padding(.horizontal, 9)
            .frame(height: 34)
            .background(attention == .blocked && !on ? HC.blocked.opacity(0.2) : on ? HC.selected : .clear, in: .rect(cornerRadius: HM.chipRadius))
            .overlay(RoundedRectangle(cornerRadius: HM.chipRadius).strokeBorder(HC.border, lineWidth: 1))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), pane \(index + 1) of \(tab.panes.count)")
        .accessibilityValue(on ? "" : StatusMark(attention: attention).label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("pane\(index + 1)")
    }
}

private struct LayoutGlyph: View {
    let rects: [PaneRect]
    let index: Int
    let on: Bool

    var body: some View {
        Canvas { context, size in
            func path(_ r: PaneRect, inset: Double) -> Path {
                let box = CGRect(x: r.x * size.width, y: r.y * size.height, width: r.width * size.width, height: r.height * size.height)
                return Path(roundedRect: box.insetBy(dx: min(inset, box.width / 3), dy: min(inset, box.height / 3)), cornerRadius: 1)
            }
            for (i, r) in rects.enumerated() where i != index { context.stroke(path(r, inset: 1), with: .color(HC.muted), lineWidth: 1) }
            context.fill(path(rects[index], inset: 0.5), with: .color(on ? HC.accent : HC.fg))
        }
        .frame(width: 20, height: 15)
        .accessibilityHidden(true)
    }
}
