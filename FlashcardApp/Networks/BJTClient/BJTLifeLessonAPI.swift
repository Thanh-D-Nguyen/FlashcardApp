import Alamofire
import Foundation
import RxSwift

protocol BJTLifeLessonAPIInterface: AnyObject {
    /// Today's weather lesson for a city of the server's fixed list. Read-only; safe to repeat.
    func weatherLesson(cityID: String) -> Single<BJTLifeLessonDTO>
}

/// Public read of the life lessons. It sends no token and no cookie: the lesson is the same for everyone, so a
/// session never has to reach this request. Disposing the subscription cancels the request.
final class BJTLifeLessonAPI: BJTLifeLessonAPIInterface {
    static let shared = BJTLifeLessonAPI()

    private let session: Session
    private let baseURL: () -> String

    init(session: Session? = nil, baseURL: @escaping () -> String = { EnvironmentConfig.baseUrl() }) {
        self.session = session ?? BJTPublicGet.makeEphemeralSession()
        self.baseURL = baseURL
    }

    func weatherLesson(cityID: String) -> Single<BJTLifeLessonDTO> {
        // Only an id of the fixed list ever becomes a query value.
        guard LifeCity.city(id: cityID) != nil else { return .error(LearnerAPIError.invalidRequest(nil)) }
        return BJTPublicGet.get(session: session, baseURL: baseURL,
                                path: ["life", "lessons", "weather"],
                                query: [URLQueryItem(name: "city", value: cityID)])
    }
}
