import AppKit
import Carbon.HIToolbox

/// Global shortcuts through Carbon RegisterEventHotKey. Needs no permission.
@MainActor
public final class HotKeyCenter {
    public static let shared = HotKeyCenter()

    public var onAction: ((Action) -> Void)?
    /// Actions whose combo the system refused at the last registration.
    public private(set) var failures: Set<Action> = []

    private var refs: [UInt32: (ref: EventHotKeyRef, action: Action)] = [:]
    private var handlerRef: EventHandlerRef?
    private var nextID: UInt32 = 1
    private var suspended = false
    private var lastMap: [(Action, KeyCombo)] = []

    private init() {}

    public func install() {
        guard handlerRef == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), hotKeyCallback, 1, &spec, nil, &handlerRef)
    }

    /// Replaces every registration.
    public func register(_ map: [(Action, KeyCombo)]) {
        lastMap = map
        unregisterAll()
        guard !suspended else { return }
        failures = []
        var seen = Set<KeyCombo>()
        for (action, combo) in map {
            guard !seen.contains(combo) else { failures.insert(action); continue }
            seen.insert(combo)
            let id = nextID
            nextID &+= 1
            var ref: EventHotKeyRef?
            let hkID = EventHotKeyID(signature: OSType(0x5344_5257), id: id) // "SDRW"
            let status = RegisterEventHotKey(combo.keyCode, combo.carbonModifiers, hkID, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                refs[id] = (ref, action)
            } else {
                failures.insert(action)
            }
        }
    }

    /// While recording a new shortcut, existing ones must not fire.
    public func suspend(_ on: Bool) {
        suspended = on
        if on { unregisterAll() } else { register(lastMap) }
    }

    public func unregisterAll() {
        for (_, v) in refs { UnregisterEventHotKey(v.ref) }
        refs.removeAll()
    }

    fileprivate func fire(_ id: UInt32) {
        guard let entry = refs[id] else { return }
        onAction?(entry.action)
    }
}

private func hotKeyCallback(_ next: EventHandlerCallRef?, _ event: EventRef?, _ data: UnsafeMutableRawPointer?) -> OSStatus {
    guard let event else { return OSStatus(eventNotHandledErr) }
    var hk = EventHotKeyID()
    let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                   nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
    guard status == noErr else { return status }
    let id = hk.id
    MainActor.assumeIsolated { HotKeyCenter.shared.fire(id) }
    return noErr
}
