import Foundation

/// URL y clave PÚBLICA del proyecto de Supabase, leídas de
/// `LifeOS/Resources/Supabase.plist` (ignorado por Git, ver D-025).
///
/// Rechaza claves secretas: esas nunca deben estar dentro de la app.
nonisolated struct SupabaseConfiguration: Equatable, Sendable {
    static let resourceName = "Supabase"

    let url: URL
    let key: String

    init?(dictionary: [String: Any]) {
        guard
            let rawURL = (dictionary["SUPABASE_URL"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
            let url = URL(string: rawURL),
            url.scheme == "https",
            let host = url.host, !host.isEmpty,
            let key = (dictionary["SUPABASE_KEY"] as? String)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
            !key.isEmpty,
            !Self.isSecretKey(key)
        else {
            return nil
        }
        self.url = url
        self.key = key
    }

    /// La configuración del bundle de la app, o `nil` si no existe o no es válida.
    static func load(from bundle: Bundle = .main) -> SupabaseConfiguration? {
        guard
            let fileURL = bundle.url(forResource: resourceName, withExtension: "plist"),
            let data = try? Data(contentsOf: fileURL),
            let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
            let dictionary = plist as? [String: Any]
        else {
            return nil
        }
        return SupabaseConfiguration(dictionary: dictionary)
    }

    /// `sb_secret_…` o un JWT con `"role": "service_role"`.
    static func isSecretKey(_ key: String) -> Bool {
        if key.hasPrefix("sb_secret_") {
            return true
        }
        let parts = key.split(separator: ".")
        guard parts.count == 3 else { return false }
        var payload = parts[1]
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 {
            payload += "="
        }
        guard
            let data = Data(base64Encoded: payload),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let role = json["role"] as? String
        else {
            return false
        }
        return role == "service_role"
    }
}
