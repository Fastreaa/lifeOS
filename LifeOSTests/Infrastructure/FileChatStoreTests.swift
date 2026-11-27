import XCTest
@testable import LifeOS

@MainActor
final class FileChatStoreTests: XCTestCase {
    private func makeStore() -> FileChatStore {
        let folder = FileManager.default.temporaryDirectory.appending(path: "lifeos-chat-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return FileChatStore(url: folder.appending(path: "chat.json"))
    }

    func test_saveAndLoad_roundTrip_withActionStates() throws {
        let store = makeStore()
        XCTAssertEqual(try store.load(), [])
        let message = ChatMessage(
            role: .assistant, text: "Te dejo una propuesta.", createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            actions: [
                ChatActionItem(action: .createTask(title: "Leer", priority: "low", estimatedMinutes: 20, dueToday: true)),
                ChatActionItem(action: .checkIn(energy: 3, mood: 4, stress: 2, sleepHours: 7.5), state: .failed("Motivo"))
            ]
        )

        try store.save([ChatMessage(role: .user, text: "Hola", createdAt: .now), message])

        let loaded = try store.load()
        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(loaded[1], message)
    }

    func test_keepsOnlyTheMostRecentMessages_andClears() throws {
        let store = makeStore()
        let messages = (0..<(FileChatStore.maxStoredMessages + 10)).map {
            ChatMessage(role: .user, text: "m\($0)", createdAt: .now)
        }

        try store.save(messages)
        XCTAssertEqual(try store.load().count, FileChatStore.maxStoredMessages)
        XCTAssertEqual(try store.load().last?.text, "m\(FileChatStore.maxStoredMessages + 9)")

        try store.clear()
        XCTAssertEqual(try store.load(), [])
    }
}
