import AppKit
import PinstageCore
import SwiftUI

/// ウインドウバーの外でポインタについて動く見本。同じアプリのまとまりやアプリグループは、枚数も表示する。
struct StripWindowDragPreview: View {
    let title: String
    let icon: NSImage?
    let count: Int
    var symbolName: String = "macwindow"

    static let size = CGSize(width: 210, height: 44)

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let icon {
                    Image(nsImage: icon).resizable().scaledToFit()
                } else {
                    Image(systemName: symbolName).font(.system(size: 18))
                }
            }
            .frame(width: 24, height: 24)
            Text(title)
                .font(.callout.weight(.medium))
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            if count > 1 {
                Text("\(count) 枚")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.2), in: Capsule())
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 1.5))
        .accessibilityHidden(true)
    }
}

/// ウインドウの行またはアプリグループをドラッグするときの情報
struct WindowDragInfo {
    /// バーの外で、ポインタについて動く見本（別のディスプレイのバーに重ねているかで、動かす枚数が変わる）
    let preview: (_ isOverOtherStrip: Bool) -> StripWindowDragPreview
    /// 別のディスプレイのバーの、その位置に落とせるか（ウインドウ行のドラッグ時）
    let canDropOnOtherStrip: (StripDropTarget, StripController) -> Bool
    /// アプリグループごとドラッグしている場合のグループ ID（nil ならウインドウ行ドラッグ）
    var draggedGroupID: UUID? = nil
    /// 別のディスプレイのウインドウバーで離した（行き先と、行の落とす位置・グループの落とす位置）
    let onDropOnOtherStrip: (StripController, StripDropTarget?, Int?) -> Void
}

/// バーのスクロール欄で切り取られないよう、見本を独立したパネルに出す。
/// 別のディスプレイのバーに重ねている間は、そのバーを光らせ、その一覧の落とす位置に線を出す
final class StripWindowDragFeedback {
    private let dropTarget: (StripController, CGPoint) -> StripController?
    private weak var source: StripController?
    private weak var target: StripController?
    private var panel: NSPanel?
    private var hosting: NSHostingView<StripWindowDragPreview>?
    /// いまドラッグしている行の情報
    private var drag: WindowDragInfo?

    init(dropTarget: @escaping (StripController, CGPoint) -> StripController?) {
        self.dropTarget = dropTarget
    }

    /// そのバーからのドラッグを、別のディスプレイのバーに重ねているか
    func isOverOtherStrip(from strip: StripController) -> Bool {
        source === strip && target != nil
    }

    func update(from strip: StripController, pointer: CGPoint, drag: WindowDragInfo) {
        if source !== strip {
            finish()
            source = strip
        }
        self.drag = drag
        // 元のバーに戻ったら、バー内で動く行だけを出す（見本を二重に出さない）。
        guard !strip.frame.contains(pointer) else {
            setTarget(nil)
            if let panel, panel.isVisible { panel.orderOut(nil) }
            return
        }
        guard strip.isShown, strip.isOnActiveSpace else {
            finish(from: strip)
            return
        }
        retarget(from: strip, at: pointer)
        let screen = StageController.screen(at: pointer) ?? strip.screen
        let frame = StripDragGeometry.previewFrame(pointer: pointer, size: StripWindowDragPreview.size, in: screen.visibleFrame)
        let previewPanel: NSPanel
        if let panel {
            previewPanel = panel
        } else {
            previewPanel = makePanel(drag.preview(target != nil))
            panel = previewPanel
        }
        if previewPanel.frame.size == frame.size {
            previewPanel.setFrameOrigin(frame.origin)
        } else {
            previewPanel.setFrame(frame, display: true)
        }
        if !previewPanel.isVisible { previewPanel.orderFrontRegardless() }
    }

    /// ポインタを止めてから行き先のバーが自動で現れた場合にも、枠を光らせる。
    func refreshDropTarget(from strip: StripController) {
        guard source === strip, panel?.isVisible == true else { return }
        retarget(from: strip, at: NSEvent.mouseLocation)
    }

    /// 重ねている別のディスプレイのウインドウバーと、線を出している落とす位置（ドラッグを終えるとき、見本を消す前に聞く。線の位置にそのまま落とす）
    func refreshDropTarget(over strip: StripController) {
        guard target === strip, let source else { return }
        retarget(from: source, at: NSEvent.mouseLocation)
    }

    func destination(from strip: StripController) -> (strip: StripController, position: StripDropTarget?, groupDropIndex: Int?)? {
        refreshDropTarget(from: strip)
        guard source === strip, let target else { return nil }
        return (target, target.windowReorder.target, target.appGroupReorder.dropIndex)
    }

    /// ドラッグの終了時、または元のバーを閉じたときに消す。
    func finish(from strip: StripController? = nil) {
        if let strip, source !== strip {
            if target === strip { setTarget(nil) }
            return
        }
        // 消す直前に、見本の枚数を書き換えない
        hosting = nil
        setTarget(nil)
        panel?.orderOut(nil)
        panel = nil
        source = nil
        drag = nil
    }

    private func setTarget(_ strip: StripController?) {
        guard target !== strip else { return }
        target?.spaceState.isWindowDropTarget = false
        target?.windowReorder.setDropIndex(nil)
        target?.appGroupReorder.setDropIndex(nil)
        let changesPreview = (target == nil) != (strip == nil)
        target = strip
        if changesPreview, let hosting, let drag { hosting.rootView = drag.preview(strip != nil) }
        strip?.spaceState.isWindowDropTarget = true
    }

    /// ポインタの下の行き先のバーを光らせ、その一覧の落とす位置に線を出す（同じバーの中で並べ替えるときと同じ線）
    private func retarget(from strip: StripController, at pointer: CGPoint) {
        setTarget(dropTarget(strip, pointer))
        guard let target else { return }
        if let groupID = drag?.draggedGroupID {
            target.windowReorder.setDropIndex(nil)
            target.appGroupReorder.setDropIndex(groupDropPosition(in: target, dragging: groupID, at: pointer))
        } else {
            target.appGroupReorder.setDropIndex(nil)
            target.windowReorder.setTarget(dropPosition(in: target, at: pointer))
        }
    }

    /// そのバーの固定した並びでの、ポインタの位置に対応する挿入位置（固定したものがない・位置が取れないときは nil）
    private func groupDropPosition(in target: StripController, dragging groupID: UUID, at pointer: CGPoint) -> Int? {
        let listFrame = target.windowReorder.listFrame
        guard !listFrame.isNull, let contentPoint = target.pointerInContent(at: pointer) else { return nil }
        let localPoint = CGPoint(x: contentPoint.x - listFrame.minX, y: contentPoint.y - listFrame.minY)
        return target.groupDropIndex(at: localPoint, dragging: groupID)
    }

    /// そのバーの一覧の、ポインタの位置での落とす位置（行がない・落とせない位置なら nil）
    private func dropPosition(in target: StripController, at pointer: CGPoint) -> StripDropTarget? {
        let reorder = target.windowReorder
        guard let point = target.pointerInContent(at: pointer), let position = reorder.dropTarget(atContentPoint: point),
              drag?.canDropOnOtherStrip(position, target) == true else { return nil }
        return position
    }

    private func makePanel(_ preview: StripWindowDragPreview) -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        // ポインタに付いて動いても、下のバーへのドロップやキー入力を横取りしない。
        panel.ignoresMouseEvents = true
        let hosting = NSHostingView(rootView: preview)
        hosting.sizingOptions = []
        panel.contentView = hosting
        self.hosting = hosting
        return panel
    }
}
