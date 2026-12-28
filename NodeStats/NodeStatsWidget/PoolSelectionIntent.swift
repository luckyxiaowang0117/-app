import AppIntents
import Foundation

enum WidgetPoolOption: String, AppEnum {
    case main
    case night
    case vultr

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "流量池"
    }

    static var caseDisplayRepresentations: [WidgetPoolOption: DisplayRepresentation] {
        [
            .main: "日本主力 666",
            .night: "临时节点 666",
            .vultr: "店内 Vultr"
        ]
    }
}

struct WidgetUserOption: AppEntity, Identifiable {
    let id: String
    let displayName: String

    static var typeDisplayRepresentation: TypeDisplayRepresentation {
        "统计用户"
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(displayName)")
    }

    static var defaultQuery = WidgetUserQuery()
}

struct WidgetUserQuery: EntityQuery {
    func entities(for identifiers: [WidgetUserOption.ID]) async throws -> [WidgetUserOption] {
        let options = availableOptions()
        return identifiers.compactMap { id in
            options.first(where: { $0.id == id })
        }
    }

    func suggestedEntities() async throws -> [WidgetUserOption] {
        availableOptions()
    }

    func defaultResult() async -> WidgetUserOption? {
        let options = availableOptions()
        if let defaultUser = WidgetDataStore.load()?.defaultUsername,
           let matched = options.first(where: { $0.id == defaultUser }) {
            return matched
        }
        return options.first
    }

    private func availableOptions() -> [WidgetUserOption] {
        if let snapshot = WidgetDataStore.load(), !snapshot.users.isEmpty {
            return snapshot.users.map { WidgetUserOption(id: $0.username, displayName: $0.displayName) }
        }
        return WidgetUserSummary.previewUsers.map { WidgetUserOption(id: $0.username, displayName: $0.displayName) }
    }
}

struct SelectPoolIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "配置小组件"
    static var description = IntentDescription("小号选择显示的流量池；中号左侧固定显示日本主力，右侧显示指定用户的今日用量。")

    @Parameter(title: "小号流量池", default: .main)
    var pool: WidgetPoolOption

    @Parameter(title: "中号统计用户")
    var user: WidgetUserOption?
}
