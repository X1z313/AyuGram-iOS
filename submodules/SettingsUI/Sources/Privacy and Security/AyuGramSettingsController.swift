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

    init() {
        self.hideTyping = AyuGhostSettings.hideTyping
        self.hideOnline = AyuGhostSettings.hideOnline
        self.hideRead = AyuGhostSettings.hideRead
        self.saveDeleted = AyuGhostSettings.saveDeleted
    }

    var ghostMode: Bool {
        return self.hideTyping && self.hideOnline && self.hideRead
    }
}

private final class AyuGramSettingsArguments {
    let updateGhostMode: (Bool) -> Void
    let updateHideTyping: (Bool) -> Void
    let updateHideOnline: (Bool) -> Void
    let updateHideRead: (Bool) -> Void
    let updateAntiDelete: (Bool) -> Void

    init(
        updateGhostMode: @escaping (Bool) -> Void,
        updateHideTyping: @escaping (Bool) -> Void,
        updateHideOnline: @escaping (Bool) -> Void,
        updateHideRead: @escaping (Bool) -> Void,
        updateAntiDelete: @escaping (Bool) -> Void
    ) {
        self.updateGhostMode = updateGhostMode
        self.updateHideTyping = updateHideTyping
        self.updateHideOnline = updateHideOnline
        self.updateHideRead = updateHideRead
        self.updateAntiDelete = updateAntiDelete
    }
}

private enum AyuGramSettingsEntry: ItemListNodeEntry {
    case ghostModeHeader
    case ghostMode(Bool)
    case ghostModeFooter
    case typing(Bool)
    case online(Bool)
    case read(Bool)
    case privacyFooter
    case antiDelete(Bool)
    case antiDeleteFooter

    var section: ItemListSectionId {
        switch self {
        case .ghostModeHeader, .ghostMode, .ghostModeFooter:
            return 0
        case .typing, .online, .read, .privacyFooter:
            return 1
        case .antiDelete, .antiDeleteFooter:
            return 2
        }
    }

    var stableId: Int32 {
        switch self {
        case .ghostModeHeader: return 0
        case .ghostMode: return 1
        case .ghostModeFooter: return 2
        case .typing: return 3
        case .online: return 4
        case .read: return 5
        case .privacyFooter: return 6
        case .antiDelete: return 7
        case .antiDeleteFooter: return 8
        }
    }

    static func ==(lhs: AyuGramSettingsEntry, rhs: AyuGramSettingsEntry) -> Bool {
        switch lhs {
        case .ghostModeHeader:
            if case .ghostModeHeader = rhs { return true } else { return false }
        case let .ghostMode(value):
            if case let .ghostMode(other) = rhs { return value == other } else { return false }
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
        case .ghostModeFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Enables the three privacy controls below. Telegram may still show activity that was sent before the setting was enabled."), sectionId: self.section)
        case let .typing(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Typing", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideTyping)
        case let .online(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Online Status", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideOnline)
        case let .read(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Hide Read Receipts", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateHideRead)
        case .privacyFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Hide Read suppresses outgoing read acknowledgements for supported message-history paths. Some Telegram actions, such as forum-specific reads and secret-chat timers, may have different behavior."), sectionId: self.section)
        case let .antiDelete(value):
            return ItemListSwitchItem(presentationData: presentationData, systemStyle: .glass, title: "Anti-Delete", value: value, sectionId: self.section, style: .blocks, updated: arguments.updateAntiDelete)
        case .antiDeleteFooter:
            return ItemListTextItem(presentationData: presentationData, text: .plain("Keeps messages already cached on this device when Telegram sends a deletion update. It cannot restore messages that were never downloaded before deletion. Media retention and automatic expiry are not implemented yet."), sectionId: self.section)
        }
    }
}

private func ayuGramSettingsEntries(state: AyuGramSettingsState) -> [AyuGramSettingsEntry] {
    return [
        .ghostModeHeader,
        .ghostMode(state.ghostMode),
        .ghostModeFooter,
        .typing(state.hideTyping),
        .online(state.hideOnline),
        .read(state.hideRead),
        .privacyFooter,
        .antiDelete(state.saveDeleted),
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
