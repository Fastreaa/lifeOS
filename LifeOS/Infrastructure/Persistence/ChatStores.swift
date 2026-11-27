import Foundation

/// Guarda la conversación con Choppa en un archivo JSON dentro de la app,
/// protegido mientras el iPhone está bloqueado. Nunca sale del dispositivo
/// salvo los mensajes que se envían a la IA (D-035).
nonisolated final class FileChatStore: ChatStore {
    /// Mensajes que se conservan como máximo; los más antiguos se descartan.
    static let maxStoredMessages = 200

    private let url: URL

    init(url: URL) {
        self.url = url
    }

    /// Archivo en Application Support/LifeOS.
    static func standard() -> FileChatStore {
        let folder = URL.applicationSupportDirectory.appending(path: "LifeOS", directoryHint: .isDirectory)
        return FileChatStore(url: folder.appending(path: "choppa-chat.json"))
    }

    @MainActor
    func load() throws -> [ChatMessage] {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return [] }
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode([ChatMessage].self, from: data)
    }

    @MainActor
    func save(_ messages: [ChatMessage]) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(Array(messages.suffix(Self.maxStoredMessages)))
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }

    @MainActor
    func clear() throws {
        guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
        try FileManager.default.removeItem(at: url)
    }
}

/// Conversación en memoria: pruebas y modo sin cuenta.
nonisolated final class InMemoryChatStore: ChatStore {
    private var messages: [ChatMessage] = []

    init(messages: [ChatMessage] = []) {
        self.messages = messages
    }

    @MainActor
    func load() throws -> [ChatMessage] { messages }

    @MainActor
    func save(_ messages: [ChatMessage]) throws { self.messages = messages }

    @MainActor
    func clear() throws { messages = [] }
}
