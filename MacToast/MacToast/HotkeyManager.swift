import Carbon.HIToolbox
import Foundation

// ─────────────────────────────────────────────────────────────────────────────
// HotkeyManager.swift — system-wide hotkeys (work while another app is in
// front, like AeroShot/CPPShot). Uses Carbon RegisterEventHotKey, which needs
// no Accessibility or Input Monitoring permission and works on Big Sur → Tahoe.
// ─────────────────────────────────────────────────────────────────────────────

final class HotkeyManager {
    static let shared = HotkeyManager()

    private var refs: [EventHotKeyRef] = []
    private var handlers: [UInt32: () -> Void] = [:]
    private var handlerInstalled = false
    private let signature: OSType = 0x4D545354 // 'MTST'

    private init() {}

    func register(keyCode: Int, modifiers: Int, id: UInt32, handler: @escaping () -> Void) {
        installHandlerIfNeeded()
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let r = ref {
            refs.append(r)
            handlers[id] = handler
        }
    }

    func unregisterAll() {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        handlers.removeAll()
    }

    fileprivate func fire(_ id: UInt32) {
        guard let h = handlers[id] else { return }
        DispatchQueue.main.async(execute: h)
    }

    private func installHandlerIfNeeded() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                        EventParamType(typeEventHotKeyID), nil,
                                        MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if err == noErr { HotkeyManager.shared.fire(hk.id) }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
