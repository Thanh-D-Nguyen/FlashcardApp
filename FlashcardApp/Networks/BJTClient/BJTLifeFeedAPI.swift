import Alamofire
import Foundation
import RxSwift

protocol BJTLifeFeedAPIInterface: AnyObject {
    /// The life hub for a city. Read-only; safe to repeat. `LearnerAPIError.notFound` means the server does not offer a feed.
    func feed(cityID: String) -> Single<BJTLifeFeedDTO>
}

/// Public read of the life feed: no token, no cookie, only an id of the fixed city list. Disposing cancels the request.
final class BJTLifeFeedAPI: BJTLifeFeedAPIInterface {
    static let shared = BJTLifeFeedAPI()

    private let session: Session
    private let baseURL: () -> String

    init(session: Session? = nil, baseURL: @escaping () -> String = { EnvironmentConfig.baseUrl() }) {
        self.session = session ?? BJTPublicGet.makeEphemeralSession()
        self.baseURL = baseURL
    }

    func feed(cityID: String) -> Single<BJTLifeFeedDTO> {
        guard LifeCity.city(id: cityID) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return BJTPublicGet.get(session: session, baseURL: baseURL,
                                path: ["life", "feed"],
                                query: [URLQueryItem(name: "city", value: cityID)])
    }
}
