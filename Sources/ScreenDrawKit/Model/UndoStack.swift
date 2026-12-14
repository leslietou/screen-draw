import CoreGraphics
import Foundation

/// One user change that can be undone.
public enum Edit: Equatable {
    case add([Mark])
    case remove([Mark])
    case move([UUID], CGVector)
    /// Marks changed in place (labels, groups, align, bindings).
    case update(before: [Mark], after: [Mark])
    /// Several changes that undo as one step.
    indirect case batch([Edit])

    var markIDs: [UUID] {
        switch self {
        case .add(let m), .remove(let m): return m.map(\.id)
        case .move(let ids, _): return ids
        case .update(let b, _): return b.map(\.id)
        case .batch(let list): return list.flatMap(\.markIDs)
        }
    }

    var isEmpty: Bool {
        switch self {
        case .add(let m), .remove(let m): return m.isEmpty
        case .move(let ids, let d): return ids.isEmpty || (d.dx == 0 && d.dy == 0)
        case .update(let b, let a): return b.isEmpty || b == a
        case .batch(let list): return list.allSatisfy(\.isEmpty)
        }
    }

    func without(_ ids: Set<UUID>) -> Edit {
        switch self {
        case .add(let m): return .add(m.filter { !ids.contains($0.id) })
        case .remove(let m): return .remove(m.filter { !ids.contains($0.id) })
        case .move(let list, let d): return .move(list.filter { !ids.contains($0) }, d)
        case .update(let b, let a): return .update(before: b.filter { !ids.contains($0.id) }, after: a.filter { !ids.contains($0.id) })
        case .batch(let list): return .batch(list.map { $0.without(ids) }.filter { !$0.isEmpty })
        }
    }
}

public struct UndoStack {
    public private(set) var undoItems: [Edit] = []
    public private(set) var redoItems: [Edit] = []
    public var limit = 200

    public init() {}

    public var canUndo: Bool { !undoItems.isEmpty }
    public var canRedo: Bool { !redoItems.isEmpty }

    /// Records a change. Empty changes (a click that moved nothing) are ignored.
    public mutating func record(_ edit: Edit) {
        guard !edit.isEmpty else { return }
        undoItems.append(edit)
        if undoItems.count > limit { undoItems.removeFirst(undoItems.count - limit) }
        redoItems.removeAll()
    }

    /// Folds a follow-up change into the last step, so one undo reverts both.
    public mutating func amendLast(with edit: Edit) {
        guard !edit.isEmpty else { return }
        guard let last = undoItems.popLast() else { record(edit); return }
        undoItems.append(.batch([last, edit]))
        redoItems.removeAll()
    }

    public mutating func popUndo() -> Edit? {
        guard let e = undoItems.popLast() else { return nil }
        redoItems.append(e)
        return e
    }

    public mutating func popRedo() -> Edit? {
        guard let e = redoItems.popLast() else { return nil }
        undoItems.append(e)
        return e
    }

    /// Faded marks are gone for good, so every step that mentions them forgets them.
    public mutating func forget(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        undoItems = undoItems.map { $0.without(ids) }.filter { !$0.isEmpty }
        redoItems = redoItems.map { $0.without(ids) }.filter { !$0.isEmpty }
    }

    public mutating func reset() {
        undoItems.removeAll()
        redoItems.removeAll()
    }
}
