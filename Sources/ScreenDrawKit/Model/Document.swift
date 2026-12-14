import CoreGraphics
import Foundation

/// What the renderer needs to redraw after a change.
public enum DocumentChange {
    case added([Mark])
    case removed([UUID])
    case updated([Mark])
    case selection(Set<UUID>)
    case reset
}

/// All marks on one display (or one whiteboard). The only writer of marks.
public final class Document {
    public private(set) var marks: [Mark] = []
    public private(set) var selection: Set<UUID> = []
    public private(set) var undo = UndoStack()
    /// The display size these marks were drawn for. Used to rescale on resolution change.
    public var canvasSize: CGSize

    public var onChange: ((DocumentChange) -> Void)?

    public init(canvasSize: CGSize = .zero, marks: [Mark] = []) {
        self.canvasSize = canvasSize
        self.marks = marks
    }

    public func mark(_ id: UUID) -> Mark? { marks.first { $0.id == id } }
    public var selectedMarks: [Mark] { marks.filter { selection.contains($0.id) } }
    public var isEmpty: Bool { marks.isEmpty }

    // MARK: user edits (recorded for undo)

    public func add(_ new: [Mark]) {
        guard !new.isEmpty else { return }
        insert(new)
        undo.record(.add(new))
    }

    public func delete(_ ids: Set<UUID>) {
        let gone = marks.filter { ids.contains($0.id) }
        guard !gone.isEmpty else { return }
        remove(ids)
        undo.record(.remove(gone))
    }

    public func deleteSelection() { delete(selection) }

    public func clearAll() {
        guard !marks.isEmpty else { return }
        let gone = marks
        remove(Set(gone.map(\.id)))
        undo.record(.remove(gone))
    }

    /// Moves marks live while dragging. Call `commitMove` once at mouse up.
    public func translate(_ ids: Set<UUID>, by d: CGVector) {
        guard d.dx != 0 || d.dy != 0 else { return }
        var changed: [Mark] = []
        for i in marks.indices where ids.contains(marks[i].id) {
            marks[i] = marks[i].moved(by: d)
            changed.append(marks[i])
        }
        if !changed.isEmpty { onChange?(.updated(changed)) }
    }

    /// Records a finished drag. A zero move (a plain click) records nothing.
    public func commitMove(_ ids: Set<UUID>, total d: CGVector) {
        undo.record(.move(Array(ids), d))
    }

    // MARK: selection

    public func select(_ ids: Set<UUID>) {
        let valid = ids.filter { id in marks.contains { $0.id == id } }
        guard valid != selection else { return }
        selection = valid
        onChange?(.selection(selection))
    }

    // MARK: undo / redo

    @discardableResult
    public func performUndo() -> Bool {
        guard let e = undo.popUndo() else { return false }
        apply(inverse(of: e))
        return true
    }

    @discardableResult
    public func performRedo() -> Bool {
        guard let e = undo.popRedo() else { return false }
        apply(e)
        return true
    }

    // MARK: fade

    /// Removes marks that faded. Not undoable.
    public func fadeOut(_ ids: Set<UUID>) {
        remove(ids)
        undo.forget(ids)
    }

    public func setFadeDeadline(_ date: Date?, for ids: Set<UUID>) {
        for i in marks.indices where ids.contains(marks[i].id) {
            marks[i].fadeAt = marks[i].pinned ? nil : date
        }
    }

    public func update(_ mark: Mark) {
        guard let i = marks.firstIndex(where: { $0.id == mark.id }) else { return }
        marks[i] = mark
        onChange?(.updated([mark]))
    }

    /// Fits marks to a new display size.
    public func rescale(to size: CGSize) {
        defer { canvasSize = size }
        guard canvasSize.width > 0, canvasSize.height > 0, size != canvasSize, size.width > 0 else { return }
        let sx = Double(size.width / canvasSize.width)
        let sy = Double(size.height / canvasSize.height)
        marks = marks.map { $0.scaled(x: sx, y: sy) }
        onChange?(.reset)
    }

    public func replaceAll(_ new: [Mark]) {
        marks = new
        selection = []
        undo.reset()
        onChange?(.reset)
    }

    // MARK: internals

    private func insert(_ new: [Mark]) {
        marks.append(contentsOf: new)
        onChange?(.added(new))
    }

    private func remove(_ ids: Set<UUID>) {
        let before = marks.count
        marks.removeAll { ids.contains($0.id) }
        guard marks.count != before else { return }
        if !selection.isDisjoint(with: ids) {
            selection.subtract(ids)
            onChange?(.selection(selection))
        }
        onChange?(.removed(Array(ids)))
    }

    private func inverse(of e: Edit) -> Edit {
        switch e {
        case .add(let m): return .remove(m)
        case .remove(let m): return .add(m)
        case .move(let ids, let d): return .move(ids, CGVector(dx: -d.dx, dy: -d.dy))
        }
    }

    private func apply(_ e: Edit) {
        switch e {
        case .add(let m):
            // Re-added marks come back without a fade deadline so undo never loses them again at once.
            insert(m.filter { mark in !marks.contains { $0.id == mark.id } })
        case .remove(let m):
            remove(Set(m.map(\.id)))
        case .move(let ids, let d):
            translate(Set(ids), by: d)
        }
    }
}
