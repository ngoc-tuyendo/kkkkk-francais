import Foundation

public enum ContentLoaderError: Error, LocalizedError {
    case fileNotFound(String)
    case decodingFailed(String, Error)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let name):
            return "Không tìm thấy tệp dữ liệu: \(name)"
        case .decodingFailed(let name, let err):
            return "Lỗi giải mã JSON (\(name)): \(err.localizedDescription)"
        }
    }
}

public enum ContentLoader {
    private static let decoder = JSONDecoder()

    public static func load<T: Decodable>(_ type: T.Type, from url: URL) throws -> T {
        let data = try Data(contentsOf: url)
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            throw ContentLoaderError.decodingFailed(url.lastPathComponent, error)
        }
    }

    public static func load<T: Decodable>(
        _ type: T.Type,
        resourceName: String,
        subdirectory: String? = nil,
        bundle: Bundle = .main
    ) throws -> T {
        if let url = bundle.url(forResource: resourceName, withExtension: "json", subdirectory: subdirectory)
            ?? bundle.url(forResource: resourceName, withExtension: "json") {
            return try load(type, from: url)
        }
        throw ContentLoaderError.fileNotFound("\(resourceName).json")
    }
}
