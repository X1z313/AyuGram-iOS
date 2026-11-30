import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext

private struct AyuGramSettingsState: Equatable {
    var hideTyping: Bool
    var hideOnline: Bool
    var hideRead: Bool
    var saveDeleted: Bool
    var deletedMarkerColor: AyuDeletedMessageMarkerColor
    var showGhostModeButton: Bool

    init() {
        self.hideTyping = AyuGhostSettings.hideTyping
        self.hideOnline = AyuGhostSettings.hideOnline
        self.hideRead = AyuGhostSettings.hideRead
        self.saveDeleted = AyuGhostSettings.saveDeleted
        self.deletedMarkerColor = AyuGhostSettings.deletedMessageMarkerColor
        self.showGhostModeButton = AyuGhostSettings.showGhostModeButton
    }

    var ghostMode: Bool {
        return self.hideTyping && self.hideOnline && self.hideRead
    }
}

private final class AyuGramSettingsArguments {
    let updateGhostMode: (Bool) -> Void
    let updateGhostModeButton: (Bool) -> Void
    let updateHideTyping: (Bool) -> Void
    let updateHideOnline: (Bool) -> Void
    let updateHideRead: (Bool) -> Void
    let updateAntiDelete: (Bool) -> Void
    let cycleDeletedMarkerColor: () -> Void

    init(
        updateGhostMode: @escaping (Bool) -> Void,
        updateGhostModeButton: @escaping (Bool) -> Void,
        updateHideTyping: @escaping (Bool) -> Void,
        updateHideOnline: @escaping (Bool) -> Void,
        updateHideRead: @escaping (Bool) -> Void,
        updateAntiDelete: @escaping (Bool) -> Void,
        cycleDeletedMarkerColor: @escaping () -> Void
    ) {
        self.updateGhostMode = updateGhostMode
        self.updateGhostModeButton = updateGhostModeButton
        self.updateHideTyping = updateHideTyping
        self.updateHideOnline = updateHideOnline
        self.updateHideRead = updateHideRead
        self.updateAntiDelete = updateAntiDelete
        self.cycleDeletedMarkerColor = cycleDeletedMarkerColor
    }
}

private enum AyuGramSettingsEntry: ItemListNodeEntry {
    case ghostModeHeader
    case ghostMode(Bool)
    case showGhostModeButton(Bool)
    case ghostModeFooter
    case typing(Bool)
    case online(Bool)
    case read(Bool)
    case privacyFooter
    case antiDelete(Bool)
    case deletedMarkerColor(AyuDeletedMessageMarkerColor)
    case deletedMarkerColorFooter
    case antiDeleteFooter

    var section: ItemListSectionId {
        switch self {
        case .ghostModeHeader, .ghostMode, .showGhostModeButton, .ghostModeFooter:
            return 0
        case .typing, .online, .read, .privacyFooter:
            return 1
        case .antiDelete, .deletedMarkerColor, .deletedMarkerColorFooter, .antiDeleteFooter:
            return 2
        }
    }

    var stableId: Int32 {
        switch self {
        case .ghostModeHeader: return 0
        case .ghostMode: return 1
        case .showGhostModeButton: return 2
        case .ghostModeFooter: return 3
        case .typing: return 4
        case .online: return 5
        case .read: return 6
        case .privacyFooter: return 7
        case .antiDelete: return 8
        case .deletedMarkerColor: return 9
        case .deletedMarkerColorFooter: return 10
        case .antiDeleteFooter: return 11
        }
    }

    static func ==(lhs: AyuGramSettingsEntry, rhs: AyuGramSettingsEntry) -> Bool {
        switch lhs {
        case .ghostModeHeader:
            if case .ghostModeHeader = rhs { return true } else { return false }
        case let .ghostMode(value):
            if case let .ghostMode(other) = rhs { return value == other } else { return false }
        case let .showGhostModeButton(value):
            if case let .showGhostModeButton(other) = rhs { return value == other } else { return false }
        case .ghostModeFooter:
            if case .ghostModeFooter = rhs { return true } else { return false }
        case let .typing(value):
            if case let .typing(other) = rhs { return value == other } else { return false }
        case let .online(value):
            if case let .online(other) = rhs { return value == other } else { return false }
        case let .read(value):
            if case let .read(other) = rhs { return value == other } else { return false }
        case .privacyFooter:
            if case .privacyFooter = rhs { return true } else { return false }
        case let .antiDelete(value):
            if case let .antiDelete(other) = rhs { return value == other } else { return false }
        case let .deletedMarkerColor(value):
            if case let .deletedMarkerColor(other) = rhs { return value == other } else { return false }
        case .deletedMarkerColorFooter:
            if case .deletedMarkerColorFooter = rhs { return true } else { return false }
        case .antiDeleteFooter:
            if case .antiDeleteFooter = rhs { return true } else { return false }
        }
    }

    static func <(lhs: AyuGramSettingsEntry, rhs: AyuGramSettingsEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! AyuGramSettingsArguments
        switch self {
        case .ghostModeHeader:
            return ItemListSectionHeaderItem(presentationData: presentationData, text: "Ghost Mode", sectionId: self.section)
        case let .ghostMode(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Enable Ghost Mode", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateGhostMode)
        case let .showGhostModeButton(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Show Ghost Mode button", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateGhostModeButton)
        case .ghostModeFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("The chat-list ghost button toggles all three privacy controls below. Telegram may still show activity that was sent before the setting was enabled."), sectionId: self.section)
        case let .typing(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Typing", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideTyping)
        case let .online(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Online Status", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideOnline)
        case let .read(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Read Receipts", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideRead)
        case .privacyFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Suppresses supported message, story, and sponsored-ad view receipts. Requests already in flight cannot be recalled."), sectionId: self.section)
        case let .antiDelete(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Anti-Delete", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateAntiDelete)
        case let .deletedMarkerColor(color):
            return ItemListDisclosureItem(presentationData: presentationData, systemStyle: .glass, title: "Deleted message marker color", label: color.title, labelStyle: .badge(UIColor(rgb: UInt32(bitPattern: color.rgb))), sectionId: self.section, style: .blocks, action: arguments.cycleDeletedMarkerColor)
        case .deletedMarkerColorFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Tap to cycle through marker colors. The color applies to all messages retained by Anti-Delete."), sectionId: self.section)
        case .antiDeleteFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Keeps messages already cached on this device when Telegram sends a deletion update, and labels them as deleted. Disabling Anti-Delete affects future deletion updates; messages already retained stay in the chat. It cannot restore messages that were never downloaded before deletion."), sectionId: self.section)
        }
    }
}

private func ayuGramSettingsEntries(state: AyuGramSettingsState) -> [AyuGramSettingsEntry] {
    return [
        .ghostModeHeader,
        .ghostMode(state.ghostMode),
        .showGhostModeButton(state.showGhostModeButton),
        .ghostModeFooter,
        .typing(state.hideTyping),
        .online(state.hideOnline),
        .read(state.hideRead),
        .privacyFooter,
        .antiDelete(state.saveDeleted),
        .deletedMarkerColor(state.deletedMarkerColor),
        .deletedMarkerColorFooter,
        .antiDeleteFooter
    ]
}

public func ayuGramSettingsController(context: AccountContext) -> ViewController {
    let statePromise = ValuePromise<AyuGramSettingsState>(AyuGramSettingsState(), ignoreRepeated: true)

    let updateState: (Bool?) -> Void = { _ in
        statePromise.set(AyuGramSettingsState())
    }

    let arguments = AyuGramSettingsArguments(
        updateGhostMode: { value in
            AyuGhostSettings.ghostModeEnabled = value
            updateState(nil)
        },
        updateGhostModeButton: { value in
            AyuGhostSettings.showGhostModeButton = value
            updateState(nil)
        },
        updateHideTyping: { value in
            AyuGhostSettings.hideTyping = value
            updateState(nil)
        },
        updateHideOnline: { value in
            AyuGhostSettings.hideOnline = value
            updateState(nil)
        },
        updateHideRead: { value in
            AyuGhostSettings.hideRead = value
            updateState(nil)
        },
        updateAntiDelete: { value in
            AyuGhostSettings.saveDeleted = value
            updateState(nil)
        },
        cycleDeletedMarkerColor: {
            AyuGhostSettings.deletedMessageMarkerColor = AyuGhostSettings.deletedMessageMarkerColor.next
            updateState(nil)
        }
    )

    let signal = combineLatest(queue: .mainQueue(), context.sharedContext.presentationData, statePromise.get())
    |> map { presentationData, state -> (ItemListControllerState, (ItemListNodeState, Any)) in
        var presentationData = presentationData
        presentationData = presentationData.withUpdated(theme: presentationData.theme.withModalBlocksBackground())

        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text("AyuGram"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: ayuGramSettingsEntries(state: state),
            style: .blocks,
            animateChanges: true
        )
        return (controllerState, (listState, arguments))
    }

    return ItemListController(context: context, state: signal)
}
