import Alamofire
import Foundation
import RxSwift

protocol BJTMagazineAPIInterface: AnyObject {
    /// One page of articles, newest first. `kind` nil means every kind. Read-only; safe to repeat.
    func articles(kind: MagazineKind?, page: Int, limit: Int) -> Single<BJTMagazineListDTO>
    /// One article with its vocabulary and quiz. Read-only; safe to repeat.
    func article(slug: String) -> Single<BJTMagazineArticleDTO>
}

/// Shared public GET transport for anonymous read-only BJT endpoints (no bearer, no cookies, no URL cache).
enum BJTPublicGet {
    static func makeEphemeralSession() -> Session {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        return Session(configuration: configuration)
    }

    static func makeURL(baseURL: String, path: [String], query: [URLQueryItem]) -> URL? {
        guard let base = URL(string: baseURL), let scheme = base.scheme, ["https", "http"].contains(scheme), base.host != nil,
              base.user == nil, base.password == nil, base.query == nil, base.fragment == nil,
              var components = URLComponents(url: path.reduce(base) { $0.appendingPathComponent($1) }, resolvingAgainstBaseURL: false) else {
            return nil
        }
        if !query.isEmpty { components.queryItems = query }
        return components.url
    }

    static func get<Response: Decodable>(session: Session,
                                         baseURL: @escaping () -> String,
                                         path: [String],
                                         query: [URLQueryItem],
                                         timeout: TimeInterval = 15) -> Single<Response> {
        Single.create { observer in
            guard let url = makeURL(baseURL: baseURL(), path: path, query: query) else {
                observer(.failure(LearnerAPIError.server(0)))
                return Disposables.create()
            }
            let request = session.request(url, headers: ["Accept": "application/json"], requestModifier: { $0.timeoutInterval = timeout })
            request.responseData { response in
                observer(BJTLearnerAPI.result(of: response))
            }
            return Disposables.create { request.cancel() }
        }
    }

    static func getData(session: Session,
                        baseURL: @escaping () -> String,
                        path: [String],
                        query: [URLQueryItem],
                        timeout: TimeInterval = 30) -> Single<Data> {
        Single.create { observer in
            guard let url = makeURL(baseURL: baseURL(), path: path, query: query) else {
                observer(.failure(LearnerAPIError.server(0)))
                return Disposables.create()
            }
            let request = session.request(url, method: .get, headers: ["Accept": "application/json"], requestModifier: { $0.timeoutInterval = timeout })
            request.responseData { response in
                if let error = response.error, response.response == nil {
                    return observer(.failure(BJTLearnerAPI.transportError(error)))
                }
                guard let status = response.response?.statusCode else { return observer(.failure(LearnerAPIError.invalidResponse)) }
                let data = response.data ?? Data()
                guard (200..<300).contains(status) else { return observer(.failure(BJTLearnerAPI.statusError(status, data: data))) }
                observer(.success(data))
            }
            return Disposables.create { request.cancel() }
        }
    }
}

/// Public read of the magazine. It sends no token and no cookie: the articles are the same for everyone, so a session
/// never has to reach these requests. Disposing the subscription cancels the request.
final class BJTMagazineAPI: BJTMagazineAPIInterface {
    static let shared = BJTMagazineAPI()

    static let pageSizeRange = 1...50
    fileprivate static let slugPattern = try! NSRegularExpression(pattern: "^[A-Za-z0-9][A-Za-z0-9_.-]{0,199}$")

    private let session: Session
    private let baseURL: () -> String

    init(session: Session? = nil, baseURL: @escaping () -> String = { EnvironmentConfig.baseUrl() }) {
        self.session = session ?? BJTPublicGet.makeEphemeralSession()
        self.baseURL = baseURL
    }

    func articles(kind: MagazineKind?, page: Int, limit: Int) -> Single<BJTMagazineListDTO> {
        guard page >= 1, Self.pageSizeRange.contains(limit) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        var query = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "limit", value: String(limit))]
        if let kind { query.append(URLQueryItem(name: "kind", value: kind.apiValue)) }
        return get(path: ["magazine"], query: query)
    }

    func article(slug: String) -> Single<BJTMagazineArticleDTO> {
        // The slug becomes a path segment: accept only the characters the server generates so nothing can alter the route.
        let range = NSRange(slug.startIndex..., in: slug)
        guard Self.slugPattern.firstMatch(in: slug, range: range) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return get(path: ["magazine", slug], query: [])
    }

    fileprivate func get<Response: Decodable>(path: [String], query: [URLQueryItem]) -> Single<Response> {
        BJTPublicGet.get(session: session, baseURL: baseURL, path: path, query: query)
    }
}

protocol BJTLotoAPIInterface: AnyObject {
    /// The Loto articles (both games), newest draw first. Read-only; safe to repeat.
    func lotoArticles(page: Int, limit: Int) -> Single<BJTMagazineListDTO>
    /// One Loto article with its number sets. Read-only; safe to repeat.
    func lotoArticle(slug: String) -> Single<BJTLotoArticleDTO>
}

extension BJTMagazineAPI: BJTLotoAPIInterface {
    func lotoArticles(page: Int, limit: Int) -> Single<BJTMagazineListDTO> {
        guard page >= 1, Self.pageSizeRange.contains(limit) else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return get(path: ["magazine"], query: [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "limit", value: String(limit)),
                                               URLQueryItem(name: "kind", value: "loto")])
    }

    func lotoArticle(slug: String) -> Single<BJTLotoArticleDTO> {
        let range = NSRange(slug.startIndex..., in: slug)
        guard Self.slugPattern.firstMatch(in: slug, range: range) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return get(path: ["magazine", slug], query: [])
    }
}
