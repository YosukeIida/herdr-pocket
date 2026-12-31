import Foundation
import Observation

public struct PromptScreen: Equatable, Sendable {
    public let generation: Int
    public let dialog: AgentDialog?
    public let picker: AgentDialog?
    private let yesNo: Bool
    private let state: String?
    private let message: String?
    private let pid: Int?
    private let turn: UInt64

    public init?(text: String, record: TerminalRecord?, generation: Int) {
        guard let record, record.isLive, !text.allSatisfy(\.isWhitespace) else { return nil }
        self.generation = generation
        state = record.statusWord
        message = record.statusMessage
        pid = record.raw["pid"].int
        turn = record.turn
        dialog = AgentDialog.parse(text)
        picker = AgentDialog.picker(text)
        yesNo = text.contains(#/(?i)[\[(]\s*(?:y/n|n/y|yes/no)\s*[\])]\s*[:?]?\s*$/#)
    }

    public var question: AgentDialog? { state == "blocked" ? dialog : nil }

    public func allows(_ key: String, inPicker: Bool) -> Bool {
        guard state != "error" else { return false }
        let menu = inPicker ? picker : question
        return menu?.choices.contains { $0.key == key } == true
    }

    public func messageParameters(_ text: String, terminal: String) throws -> JSONValue {
        try checkMessage()
        return ["terminal": .string(terminal), "text": .string(text)]
    }

    public func checkMessage() throws {
        if picker != nil && state != "blocked" { throw InputFailure.picker }
        if state == "blocked" || yesNo || dialog != nil { throw InputFailure.choice }
    }
}

public enum InputFailure: LocalizedError, Equatable {
    case changed, unreadable, choice, picker, uncertain

    public var errorDescription: String? {
        switch self {
        case .changed: "Question changed. Check the new screen."
        case .unreadable: "Could not verify the agent’s screen."
        case .choice: "Choose an option or use the keyboard in Terminal."
        case .picker: "Choose an option in Codex or close the list first."
        case .uncertain: "Check the terminal before sending again."
        }
    }

    public static func delivery(_ error: Error) -> Error {
        guard let kind = (error as? HerdrError)?.kind else { return error }
        return ["timeout", "lost", "closed", "unavailable"].contains(kind) ? InputFailure.uncertain : error
    }
}

@MainActor @Observable public final class AgentInput {
    public enum Route { case agent, shell, unavailable }

    public static func route(record: TerminalRecord?, agent: Bool, live: Bool) -> Route {
        guard let record, record.isLive else { return .unavailable }
        if agent || record.statusWord != nil { return .agent }
        return live ? .shell : .unavailable
    }

    public init() {}
    public var draft = ""
    public private(set) var sending = false
    public private(set) var screen: PromptScreen?
    public private(set) var answered: PromptScreen?
    public private(set) var changed = false

    public func observe(_ current: PromptScreen?) {
        if current != nil && current != screen {
            if current != answered { answered = nil }
            changed = false
        }
        screen = current
    }

    public func begin() -> Bool {
        guard !sending else { return false }
        sending = true
        changed = false
        return true
    }

    public func finish(sent original: String? = nil) {
        if draft == original { draft = "" }
        sending = false
    }

    public func answer(_ key: String, shown: PromptScreen, inPicker: Bool,
                       read: () async -> PromptScreen?, send: (String) async throws -> Void) async throws {
        guard answered != shown, begin() else { return }
        defer { finish() }
        let current = await read()
        observe(current)
        guard let current else { throw InputFailure.unreadable }
        guard current == shown, current.allows(key, inPicker: inPicker) else {
            changed = true
            throw InputFailure.changed
        }
        do { try await send(key) }
        catch { throw InputFailure.delivery(error) }
        answered = shown
    }
}
