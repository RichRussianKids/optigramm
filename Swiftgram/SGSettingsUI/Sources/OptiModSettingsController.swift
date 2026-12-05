import Foundation
import UIKit
import Display
import SwiftSignalKit
import TelegramCore
import TelegramPresentationData
import ItemListUI
import PresentationDataUtils
import AccountContext
import SGSimpleSettings

private enum OptiModSection: Int32 {
    case privacy
    case media
    case performance
}

private enum OptiModSettingKey: String {
    case ghostDontReadMessages
    case ghostDontSendTyping
    case saveDeletedMessages
    case bypassCopyProtection
    case saveViewOnceMedia
    case hideStories
    case optiDisableBlur
    case optiDisableAutoplay
    case optiDisablePrefetch
    case optiDisableAds
}

private final class OptiModArguments {
    let setBoolValue: (OptiModSettingKey, Bool) -> Void

    init(setBoolValue: @escaping (OptiModSettingKey, Bool) -> Void) {
        self.setBoolValue = setBoolValue
    }
}

private enum OptiModEntry: ItemListNodeEntry {
    case header(Int32, OptiModSection, String)
    case toggle(Int32, OptiModSection, OptiModSettingKey, Bool, String)
    case notice(Int32, OptiModSection, String)

    var section: ItemListSectionId {
        switch self {
        case let .header(_, section, _),
             let .toggle(_, section, _, _, _),
             let .notice(_, section, _):
            return section.rawValue
        }
    }

    var stableId: Int32 {
        switch self {
        case let .header(id, _, _),
             let .toggle(id, _, _, _, _),
             let .notice(id, _, _):
            return id
        }
    }

    static func == (lhs: OptiModEntry, rhs: OptiModEntry) -> Bool {
        switch lhs {
        case let .header(lhsId, lhsSection, lhsText):
            if case let .header(rhsId, rhsSection, rhsText) = rhs {
                return lhsId == rhsId && lhsSection == rhsSection && lhsText == rhsText
            }
            return false
        case let .toggle(lhsId, lhsSection, lhsKey, lhsValue, lhsText):
            if case let .toggle(rhsId, rhsSection, rhsKey, rhsValue, rhsText) = rhs {
                return lhsId == rhsId && lhsSection == rhsSection && lhsKey == rhsKey && lhsValue == rhsValue && lhsText == rhsText
            }
            return false
        case let .notice(lhsId, lhsSection, lhsText):
            if case let .notice(rhsId, rhsSection, rhsText) = rhs {
                return lhsId == rhsId && lhsSection == rhsSection && lhsText == rhsText
            }
            return false
        }
    }

    static func < (lhs: OptiModEntry, rhs: OptiModEntry) -> Bool {
        return lhs.stableId < rhs.stableId
    }

    func item(presentationData: ItemListPresentationData, arguments: Any) -> ListViewItem {
        let arguments = arguments as! OptiModArguments
        switch self {
        case let .header(_, _, text):
            return ItemListSectionHeaderItem(presentationData: presentationData, text: text, sectionId: self.section)
        case let .toggle(_, _, key, value, text):
            return ItemListSwitchItem(
                presentationData: presentationData,
                systemStyle: .glass,
                title: text,
                value: value,
                enabled: true,
                maximumNumberOfLines: 0,
                sectionId: self.section,
                style: .blocks,
                updated: { updatedValue in
                    arguments.setBoolValue(key, updatedValue)
                }
            )
        case let .notice(_, _, text):
            return ItemListTextItem(presentationData: presentationData, text: .plain(text), sectionId: self.section)
        }
    }
}

private func optiModEntries() -> [OptiModEntry] {
    let settings = SGSimpleSettings.shared
    var entries: [OptiModEntry] = []
    var id: Int32 = 0
    func nextId() -> Int32 {
        id += 1
        return id
    }

    entries.append(.header(nextId(), .privacy, "ПРИЗРАК И ПРИВАТНОСТЬ"))
    entries.append(.toggle(nextId(), .privacy, .ghostDontReadMessages, settings.ghostDontReadMessages, "Нечиталка (не читать сообщения)"))
    entries.append(.toggle(nextId(), .privacy, .ghostDontSendTyping, settings.ghostDontSendTyping, "Скрывать статус «печатает / записывает»"))
    entries.append(.toggle(nextId(), .privacy, .saveDeletedMessages, settings.saveDeletedMessages, "Сохранять удалённые сообщения"))
    entries.append(.notice(nextId(), .privacy, "При включённой нечиталке галочки прочтения не отправляются на сервер. Удалённые сообщения остаются в локальной базе и помечаются."))

    entries.append(.header(nextId(), .media, "КОНТЕНТ И СТОРИС"))
    entries.append(.toggle(nextId(), .media, .bypassCopyProtection, settings.bypassCopyProtection, "Скачивание и копирование из защищённых чатов"))
    entries.append(.toggle(nextId(), .media, .saveViewOnceMedia, settings.saveViewOnceMedia, "Сохранение одноразовых фото/видео и бесконечный просмотр"))
    entries.append(.toggle(nextId(), .media, .hideStories, settings.hideStories, "Скрывать истории в списке чатов"))
    entries.append(.notice(nextId(), .media, "Сторис, звонки и Mini Apps продолжают работать. При скрытии историй их фоновая предзагрузка также отключается."))

    entries.append(.header(nextId(), .performance, "ОПТИМИЗАЦИЯ 120 ГЦ"))
    entries.append(.toggle(nextId(), .performance, .optiDisableBlur, settings.optiDisableBlur, "Убрать живой блюр (меньше нагрев GPU)"))
    entries.append(.toggle(nextId(), .performance, .optiDisableAutoplay, settings.optiDisableAutoplay, "Отключить автовоспроизведение GIF и видео"))
    entries.append(.toggle(nextId(), .performance, .optiDisablePrefetch, settings.optiDisablePrefetch, "Отключить фоновый префетч чатов и медиа"))
    entries.append(.toggle(nextId(), .performance, .optiDisableAds, settings.optiDisableAds, "Вырезать рекламу в каналах (Sponsored)"))
    entries.append(.notice(nextId(), .performance, "Премиум эмодзи и статусы сохранены. Отключение живого блюра, автоплея и префетча убирает нагрев и просадки FPS."))

    return entries
}

public func optiModSettingsController(context: AccountContext) -> ViewController {
    let refreshPromise = ValuePromise<Int32>(0, ignoreRepeated: false)
    var refreshCounter: Int32 = 0

    let arguments = OptiModArguments(
        setBoolValue: { key, value in
            let settings = SGSimpleSettings.shared
            switch key {
            case .ghostDontReadMessages:
                settings.ghostDontReadMessages = value
            case .ghostDontSendTyping:
                settings.ghostDontSendTyping = value
            case .saveDeletedMessages:
                settings.saveDeletedMessages = value
            case .bypassCopyProtection:
                settings.bypassCopyProtection = value
            case .saveViewOnceMedia:
                settings.saveViewOnceMedia = value
            case .hideStories:
                settings.hideStories = value
            case .optiDisableBlur:
                settings.optiDisableBlur = value
            case .optiDisableAutoplay:
                settings.optiDisableAutoplay = value
            case .optiDisablePrefetch:
                settings.optiDisablePrefetch = value
            case .optiDisableAds:
                settings.optiDisableAds = value
            }
            refreshCounter += 1
            refreshPromise.set(refreshCounter)
        }
    )

    let signal = combineLatest(refreshPromise.get(), context.sharedContext.presentationData)
    |> map { _, presentationData -> (ItemListControllerState, (ItemListNodeState, Any)) in
        let entries = optiModEntries()
        let controllerState = ItemListControllerState(
            presentationData: ItemListPresentationData(presentationData),
            title: .text("OptiMod"),
            leftNavigationButton: nil,
            rightNavigationButton: nil,
            backNavigationButton: ItemListBackButton(title: presentationData.strings.Common_Back)
        )
        let listState = ItemListNodeState(
            presentationData: ItemListPresentationData(presentationData),
            entries: entries,
            style: .blocks,
            ensureVisibleItemTag: nil,
            initialScrollToItem: nil
        )
        return (controllerState, (listState, arguments))
    }

    return ItemListController(context: context, state: signal)
}
