import Foundation
import RxRelay
import RxSwift
import UIKit

enum ScanState: Equatable {
    /// Waiting for a photo.
    case choosing(camera: CameraAccess)
    case recognizing
    case recognized(String)
    /// Recognition ran and found no text.
    case noText
    case failed(String)
}

protocol DictionaryScanPresenterInterface: AnyObject {
    var state: BehaviorRelay<ScanState> { get }
    func viewWillAppear()
    func takePhoto()
    func choosePhoto()
    func imagePicked(_ image: UIImage)
    func pickerCancelled()
    /// Looks up `text` in the dictionary and closes the scanner. Only text a search accepts is looked up.
    func lookUp(_ text: String)
    func scanAnother()
    func matchWords()
    func close()
    func openSettings()
}

extension DictionaryScanPresenterInterface {
    func matchWords() {}
}

final class DictionaryScanPresenter: DictionaryScanPresenterInterface {
    let state: BehaviorRelay<ScanState>

    private let interactor: DictionaryScanInteractorInterface
    private let wireframe: DictionaryScanWireframeInterface
    private let proGate: ProFeatureGateProtocol
    private var usedResult = false
    private var didFinishLookup = false
    private var recognitionBag = DisposeBag()
    private let permissionBag = DisposeBag()

    init(interactor: DictionaryScanInteractorInterface,
         wireframe: DictionaryScanWireframeInterface,
         proGate: ProFeatureGateProtocol = ProFeatureGate.shared) {
        self.interactor = interactor
        self.wireframe = wireframe
        self.proGate = proGate
        state = BehaviorRelay(value: .choosing(camera: interactor.cameraAccess))
    }

    func viewWillAppear() {
        // The learner may have changed the permission in Settings and come back.
        if case .choosing = state.value { state.accept(.choosing(camera: interactor.cameraAccess)) }
    }

    func takePhoto() {
        switch interactor.cameraAccess {
        case .available:
            wireframe.showCamera()
        case .notDetermined:
            interactor.requestCamera()
                .observe(on: MainScheduler.instance)
                .subscribe(onSuccess: { [weak self] granted in
                    guard let self else { return }
                    self.state.accept(.choosing(camera: self.interactor.cameraAccess))
                    if granted { self.wireframe.showCamera() }
                })
                .disposed(by: permissionBag)
        case .denied:
            state.accept(.choosing(camera: .denied))
        case .unavailable:
            state.accept(.choosing(camera: .unavailable))
        }
    }

    func choosePhoto() { wireframe.showPhotoPicker() }

    func imagePicked(_ image: UIImage) {
        recognitionBag = DisposeBag()
        usedResult = false
        didFinishLookup = false
        state.accept(.recognizing)
        interactor.recognize(image)
            .observe(on: MainScheduler.instance)
            .subscribe(onSuccess: { [weak self] recognized in
                self?.state.accept(recognized.isEmpty ? .noText : .recognized(recognized.text))
            }, onFailure: { [weak self] error in
                self?.state.accept(.failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription))
            })
            .disposed(by: recognitionBag)
    }

    func pickerCancelled() {
        // Cancelling the picker keeps whatever was on screen; only an unfinished recognition is abandoned.
        if state.value == .recognizing { recognitionBag = DisposeBag(); state.accept(.choosing(camera: interactor.cameraAccess)) }
    }

    func lookUp(_ text: String) {
        guard case .valid(let query) = DictionaryQuery.validate(text) else { return }
        guard !didFinishLookup, useResult() else { return }
        didFinishLookup = true
        wireframe.finish(lookingUp: query.text)
    }

    func scanAnother() {
        recognitionBag = DisposeBag()
        state.accept(.choosing(camera: interactor.cameraAccess))
    }

    func matchWords() {
        guard case .recognized(let text) = state.value else { return }
        var seen = Set<String>()
        let lines = text.components(separatedBy: .newlines).compactMap { line -> String? in
            guard line.count <= 24, !line.isEmpty,
                  line.unicodeScalars.allSatisfy({ $0.properties.isIdeographic || (0x3041...0x30FE).contains($0.value) }),
                  case .valid(let query) = DictionaryQuery.validate(line),
                  seen.insert(query.text).inserted else { return nil }
            return query.text
        }
        wireframe.showMatches(for: Array(lines.prefix(DictionaryBatchPresenter.limit))) { [weak self] in
            self?.useResult() == true
        }
    }

    private func useResult() -> Bool {
        if usedResult { return true }
        guard proGate.consumeDailyToolUse(.scan) else {
            wireframe.showPaywall(context: .dailyToolLimit(.scan))
            return false
        }
        usedResult = true
        return true
    }

    func close() { wireframe.close() }
    func openSettings() { wireframe.openSystemSettings() }
}
