import Foundation

/// A value kept in a JSON file.
struct JSONFile<Value: Codable> {
    let url: URL

    func load() -> Value? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            return try JSONDecoder().decode(Value.self, from: data)
        } catch {
            // Saving would replace it, so keep a copy that could still be repaired.
            Log.error(.storage, "Couldn't read \(url.lastPathComponent): \(error)")
            let copy = url.appendingPathExtension("unreadable")
            try? FileManager.default.removeItem(at: copy)
            try? FileManager.default.copyItem(at: url, to: copy)
            return nil
        }
    }

    func save(_ value: Value) {
        do {
            try JSONEncoder().encode(value).write(to: url, options: .atomic)
        } catch {
            Log.error(.storage, "Couldn't save \(url.lastPathComponent): \(error)")
        }
    }
}
