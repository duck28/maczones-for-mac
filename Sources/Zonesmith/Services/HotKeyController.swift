import Carbon.HIToolbox
import Foundation

enum HotKeyAction: UInt32, CaseIterable, Sendable {
    // Arrow keys (behavior depends on ArrowKeyMode: Magnet Halves vs FancyZones cycle)
    case arrowLeft = 1
    case arrowRight = 2
    case arrowUp = 3
    case arrowDown = 4

    // Always-available FancyZones cycling & display switching
    case previousZone = 10
    case nextZone = 11
    case previousDisplay = 12
    case nextDisplay = 13

    // Standard Magnet-style snap shortcuts
    case topLeftQuarter = 20
    case topRightQuarter = 21
    case bottomLeftQuarter = 22
    case bottomRightQuarter = 23
    case leftThird = 24
    case centerThird = 25
    case rightThird = 26
    case firstTwoThirds = 27
    case lastTwoThirds = 28
    case center = 29

    // Utility shortcuts
    case maximize = 40
    case undoSnap = 41
    case undoSnapBackspace = 42
    case openEditor = 43

    // Direct FancyZone 1–9
    case zone1 = 101
    case zone2 = 102
    case zone3 = 103
    case zone4 = 104
    case zone5 = 105
    case zone6 = 106
    case zone7 = 107
    case zone8 = 108
    case zone9 = 109

    var zoneIndex: Int? {
        guard rawValue >= 101 && rawValue <= 109 else { return nil }
        return Int(rawValue - 101)
    }
}

/// Registers system-wide macOS hotkeys via Carbon HIToolbox (requires no Input Monitoring permission).
@MainActor
final class HotKeyController {
    private static let signature: OSType = 0x4D5A4E53 // 'MZNS'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private let onAction: @MainActor (HotKeyAction) -> Void

    init(onAction: @escaping @MainActor (HotKeyAction) -> Void) {
        self.onAction = onAction
        installHandler()
    }

    func registerAll() {
        unregisterAll()

        let ctrlOption = UInt32(controlKey | optionKey)
        let ctrlOptionCmd = UInt32(controlKey | optionKey | cmdKey)
        let ctrlOptionShift = UInt32(controlKey | optionKey | shiftKey)

        let bindings: [(HotKeyAction, UInt32, UInt32)] = [
            // Arrows (Magnet halves or FancyZones cycle depending on user setting)
            (.arrowLeft, UInt32(kVK_LeftArrow), ctrlOption),
            (.arrowRight, UInt32(kVK_RightArrow), ctrlOption),
            (.arrowUp, UInt32(kVK_UpArrow), ctrlOption),
            (.arrowDown, UInt32(kVK_DownArrow), ctrlOption),

            // Dedicated FancyZones cycle & multi-display move
            (.previousZone, UInt32(kVK_ANSI_LeftBracket), ctrlOption),
            (.nextZone, UInt32(kVK_ANSI_RightBracket), ctrlOption),
            (.previousDisplay, UInt32(kVK_LeftArrow), ctrlOptionCmd),
            (.nextDisplay, UInt32(kVK_RightArrow), ctrlOptionCmd),

            // Magnet-style quarters, thirds, center
            (.topLeftQuarter, UInt32(kVK_ANSI_U), ctrlOption),
            (.topRightQuarter, UInt32(kVK_ANSI_I), ctrlOption),
            (.bottomLeftQuarter, UInt32(kVK_ANSI_J), ctrlOption),
            (.bottomRightQuarter, UInt32(kVK_ANSI_K), ctrlOption),
            (.leftThird, UInt32(kVK_ANSI_D), ctrlOption),
            (.centerThird, UInt32(kVK_ANSI_F), ctrlOption),
            (.rightThird, UInt32(kVK_ANSI_G), ctrlOption),
            (.firstTwoThirds, UInt32(kVK_ANSI_E), ctrlOption),
            (.lastTwoThirds, UInt32(kVK_ANSI_T), ctrlOption),
            (.center, UInt32(kVK_ANSI_C), ctrlOption),

            // Utility
            (.maximize, UInt32(kVK_Return), ctrlOption),
            (.undoSnap, UInt32(kVK_ANSI_Z), ctrlOption),
            (.undoSnapBackspace, UInt32(kVK_Delete), ctrlOption),
            (.openEditor, UInt32(kVK_ANSI_E), ctrlOptionShift),

            // Direct FancyZones 1–9
            (.zone1, UInt32(kVK_ANSI_1), ctrlOption),
            (.zone2, UInt32(kVK_ANSI_2), ctrlOption),
            (.zone3, UInt32(kVK_ANSI_3), ctrlOption),
            (.zone4, UInt32(kVK_ANSI_4), ctrlOption),
            (.zone5, UInt32(kVK_ANSI_5), ctrlOption),
            (.zone6, UInt32(kVK_ANSI_6), ctrlOption),
            (.zone7, UInt32(kVK_ANSI_7), ctrlOption),
            (.zone8, UInt32(kVK_ANSI_8), ctrlOption),
            (.zone9, UInt32(kVK_ANSI_9), ctrlOption)
        ]

        for (action, keyCode, modifiers) in bindings {
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                keyCode,
                modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs.append(ref)
            }
        }
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return OSStatus(eventNotHandledErr) }

            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == HotKeyController.signature else {
                return OSStatus(eventNotHandledErr)
            }

            let controller = Unmanaged<HotKeyController>.fromOpaque(userData).takeUnretainedValue()
            if let action = HotKeyAction(rawValue: hotKeyID.id) {
                Task { @MainActor in
                    controller.onAction(action)
                }
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventSpec,
            selfPointer,
            &eventHandlerRef
        )
    }
}
