import XCTest
@testable import LifeOS

@MainActor
final class SupabaseConfigurationTests: XCTestCase {
    /// Construye un JWT de prueba (sin firma real) con el rol indicado.
    private func fakeJWT(role: String) -> String {
        let payload = Data(#"{"role":"\#(role)"}"#.utf8)
            .base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
        return "eyJhbGciOiJIUzI1NiJ9.\(payload).firma"
    }

    func test_validConfiguration_isAccepted() throws {
        let configuration = try XCTUnwrap(SupabaseConfiguration(dictionary: [
            "SUPABASE_URL": " https://abcd.supabase.co ",
            "SUPABASE_KEY": " sb_publishable_123 ",
        ]))

        XCTAssertEqual(configuration.url.absoluteString, "https://abcd.supabase.co")
        XCTAssertEqual(configuration.key, "sb_publishable_123")
    }

    func test_anonJWT_isAccepted() {
        XCTAssertNotNil(SupabaseConfiguration(dictionary: [
            "SUPABASE_URL": "https://abcd.supabase.co",
            "SUPABASE_KEY": fakeJWT(role: "anon"),
        ]))
    }

    func test_secretKeys_areRejected() {
        XCTAssertTrue(SupabaseConfiguration.isSecretKey("sb_secret_123"))
        XCTAssertTrue(SupabaseConfiguration.isSecretKey(fakeJWT(role: "service_role")))
        XCTAssertFalse(SupabaseConfiguration.isSecretKey(fakeJWT(role: "anon")))
        XCTAssertNil(SupabaseConfiguration(dictionary: [
            "SUPABASE_URL": "https://abcd.supabase.co",
            "SUPABASE_KEY": "sb_secret_123",
        ]))
    }

    func test_invalidValues_areRejected() {
        XCTAssertNil(SupabaseConfiguration(dictionary: [
            "SUPABASE_URL": "http://abcd.supabase.co", "SUPABASE_KEY": "sb_publishable_1",
        ]))
        XCTAssertNil(SupabaseConfiguration(dictionary: [
            "SUPABASE_URL": "https://abcd.supabase.co", "SUPABASE_KEY": "  ",
        ]))
        XCTAssertNil(SupabaseConfiguration(dictionary: ["SUPABASE_URL": "https://abcd.supabase.co"]))
        XCTAssertNil(SupabaseConfiguration(dictionary: [:]))
    }
}
