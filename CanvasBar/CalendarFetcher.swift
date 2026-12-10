import Foundation

nonisolated enum CalendarFetcher {
    enum FetchError: LocalizedError {
        case invalidURL
        case offline
        case rejected(status: Int)
        case notACalendar
        case network(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                "That doesn’t look like a calendar feed link."
            case .offline:
                "You’re offline. Showing the last saved list."
            case .rejected(let status) where status == 401 || status == 403 || status == 404:
                "Canvas didn’t accept this feed link. Copy it again from Canvas."
            case .rejected(let status):
                "Canvas returned an error (\(status)). Try again in a bit."
            case .notACalendar:
                "That link didn’t return a calendar. Make sure it’s the Calendar Feed link."
            case .network(let message):
                message
            }
        }
    }

    /// Cleans up a pasted link: trims whitespace and line breaks, and turns
    /// `webcal://` (which Canvas sometimes hands out) into `https://`.
    static func normalizedURL(from string: String) -> URL? {
        var cleaned = string.filter { !$0.isWhitespace }
        if cleaned.lowercased().hasPrefix("webcal://") {
            cleaned = "https://" + cleaned.dropFirst("webcal://".count)
        }
        guard let url = URL(string: cleaned),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              url.host() != nil
        else { return nil }
        return url
    }

    /// An ephemeral session: the feed link works like a password, so neither it
    /// nor the downloaded calendar is written to the shared URL cache on disk.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: config)
    }()

    static func fetch(_ url: URL) async throws -> String {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                throw FetchError.offline
            case .cancelled:
                throw CancellationError()
            default:
                throw FetchError.network(error.localizedDescription)
            }
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw FetchError.rejected(status: http.statusCode)
        }

        let text = String(decoding: data, as: UTF8.self)
        guard text.contains("BEGIN:VCALENDAR") else { throw FetchError.notACalendar }
        return text
    }
}
