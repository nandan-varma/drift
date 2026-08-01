import Foundation

enum APIError: LocalizedError, Equatable {
    case noInstances
    case decodingFailed
    case badStatus(Int)
    case cancelled
    case invalidURL
    case noData
    case timeout

    var errorDescription: String? {
        switch self {
        case .noInstances:        return "No Invidious instances configured"
        case .decodingFailed:     return "Could not parse server response"
        case .badStatus(let c):   return "Server returned HTTP \(c)"
        case .cancelled:          return "Request cancelled"
        case .invalidURL:         return "Invalid URL"
        case .noData:             return "No data received"
        case .timeout:            return "Request timed out"
        }
    }
}
