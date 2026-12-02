import AppKit
import Carbon
import Combine

struct Shortcut: Codable, Equatable {
    let keyCode: UInt16
    let modifiers: UInt32
    let keyName: String

    static let defaultValue = Shortcut(
        keyCode: UInt16(kVK_ANSI_W),
        modifiers: UInt32(controlKey | optionKey | cmdKey),
        keyName: "W"
    )

    var displayText: String {
        var symbols = ""
        if modifiers & UInt32(controlKey) != 0 { symbols += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { symbols += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { symbols += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { symbols += "⌘" }
        return symbols + keyName
    }

    var spokenText: String {
        var names: [String] = []
        if modifiers & UInt32(controlKey) != 0 { names.append("Control") }
        if modifiers & UInt32(optionKey) != 0 { names.append("Option") }
        if modifiers & UInt32(shiftKey) != 0 { names.append("Shift") }
        if modifiers & UInt32(cmdKey) != 0 { names.append("Command") }

        let spokenKey: String = switch Int(keyCode) {
        case kVK_Return: "Return"
        case kVK_ANSI_KeypadEnter: "Keypad Enter"
        case kVK_Tab: "Tab"
        case kVK_Delete: "Delete"
        case kVK_ForwardDelete: "Forward Delete"
        case kVK_LeftArrow: "Left Arrow"
        case kVK_RightArrow: "Right Arrow"
        case kVK_UpArrow: "Up Arrow"
        case kVK_DownArrow: "Down Arrow"
        default: keyName
        }
        names.append(spokenKey)
        return names.joined(separator: ", ")
    }

    init?(event: NSEvent) {
        guard event.type == .keyDown, !event.isARepeat, event.keyCode != UInt16(kVK_Escape) else {
            return nil
        }

        let flags = event.modifierFlags
        guard !flags.intersection([.command, .option, .control]).isEmpty,
              let name = Self.keyName(for: event)
        else { return nil }

        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        self.init(keyCode: event.keyCode, modifiers: modifiers, keyName: name)
    }

    private init(keyCode: UInt16, modifiers: UInt32, keyName: String) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.keyName = keyName
    }

    private static func keyName(for event: NSEvent) -> String? {
        switch Int(event.keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return, kVK_ANSI_KeypadEnter: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ForwardDelete: return "⌦"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default: break
        }

        guard let characters = event.characters(byApplyingModifiers: []), characters.count == 1,
              let scalar = characters.unicodeScalars.first
        else { return nil }

        if (0xF704...0xF726).contains(scalar.value) {
            return "F\(scalar.value - 0xF704 + 1)"
        }

        guard !CharacterSet.controlCharacters.contains(scalar),
              scalar.properties.generalCategory != .privateUse
        else { return nil }
        return characters.uppercased()
    }
}

@MainActor
final class GlobalShortcut: ObservableObject {
    @Published private(set) var shortcut: Shortcut?
    @Published private(set) var errorMessage: String?

    private struct SavedShortcut: Codable {
        let shortcut: Shortcut?
    }

    private static let preferenceKey = "shortcut.closeAllWindows"
    private static let eventSignature: UInt32 = 0x46535750
    private static let unavailable = "This shortcut is unavailable. Try a different combination."

    private let defaults: UserDefaults
    private var action: (@MainActor () -> Void)?
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private var registrationID: UInt32 = 0
    private var isRecording = false
    private var isPressed = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.preferenceKey),
           let saved = try? JSONDecoder().decode(SavedShortcut.self, from: data) {
            shortcut = saved.shortcut
        } else {
            shortcut = .defaultValue
        }
    }

    isolated deinit {
        unregister()
        if let handler { RemoveEventHandler(handler) }
    }

    func start(action: @escaping @MainActor () -> Void) {
        self.action = action
        guard let shortcut, !isRecording, registration == nil else { return }
        errorMessage = register(shortcut) ? nil : Self.unavailable
    }

    @discardableResult
    func setShortcut(_ shortcut: Shortcut?) -> Bool {
        if let shortcut {
            let isRegistered = registration != nil
                && shortcut.keyCode == self.shortcut?.keyCode
                && shortcut.modifiers == self.shortcut?.modifiers
            if action != nil, !isRegistered, !register(shortcut) {
                errorMessage = Self.unavailable
                return false
            }
        } else {
            unregister()
        }

        self.shortcut = shortcut
        let saved = SavedShortcut(shortcut: shortcut)
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: Self.preferenceKey)
        }
        errorMessage = nil
        return true
    }

    func beginRecording() {
        guard !isRecording else { return }
        isRecording = true
        unregister()
    }

    func endRecording() {
        guard isRecording else { return }
        isRecording = false
        errorMessage = nil
        guard action != nil, let shortcut, registration == nil else { return }
        if !register(shortcut) { errorMessage = Self.unavailable }
    }

    private func register(_ shortcut: Shortcut) -> Bool {
        guard installHandler() else { return false }

        let nextID = registrationID &+ 1
        let id = EventHotKeyID(signature: Self.eventSignature, id: nextID)
        var newRegistration: EventHotKeyRef?
        let result = RegisterEventHotKey(
            UInt32(shortcut.keyCode), shortcut.modifiers, id, GetApplicationEventTarget(),
            UInt32(kEventHotKeyExclusive), &newRegistration
        )
        guard result == noErr, let newRegistration else { return false }

        unregister()
        registration = newRegistration
        registrationID = nextID
        return true
    }

    private func unregister() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
        isPressed = false
    }

    private func installHandler() -> Bool {
        guard handler == nil else { return true }

        let types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let result = InstallEventHandler(
            GetApplicationEventTarget(), { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                let owner = Unmanaged<GlobalShortcut>.fromOpaque(context).takeUnretainedValue()
                var id = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &id
                )
                guard result == noErr else { return OSStatus(eventNotHandledErr) }
                let signature = id.signature
                let hotKeyID = id.id
                let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                return MainActor.assumeIsolated {
                    owner.handle(signature: signature, id: hotKeyID, pressed: pressed)
                }
            },
            types.count, types, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        return result == noErr
    }

    private func handle(signature: UInt32, id: UInt32, pressed: Bool) -> OSStatus {
        guard signature == Self.eventSignature, id == registrationID, registration != nil else {
            return OSStatus(eventNotHandledErr)
        }

        let shouldFire = pressed && !isPressed && !isRecording
        isPressed = pressed
        if shouldFire { action?() }
        return noErr
    }
}
