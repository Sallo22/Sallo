import Foundation
import Combine
import MapKit
import AVFoundation
import Speech
import AssistantCore

@MainActor final class Maps: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var waiting: CheckedContinuation<Point, Error>?
    private var timeout: Task<Void, Never>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func current() async throws -> Point {
        try Task.checkCancellation()
        guard waiting == nil else { throw AssistantIssue("Геопозиция уже запрашивается.") }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                waiting = continuation
                timeout = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(25)) } catch { return }
                    self?.finish(.failure(LocationIssue.unavailable))
                }
                authorizeOrLocate()
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }

    private func authorizeOrLocate() {
        guard waiting != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: manager.requestLocation()
        default: finish(.failure(LocationIssue.unavailable))
        }
    }

    private func finish(_ result: Result<Point, Error>) {
        guard let waiting else { return }
        self.waiting = nil
        timeout?.cancel()
        timeout = nil
        manager.stopUpdatingLocation()
        waiting.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.authorizeOrLocate() }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let point = locations.last.map { Point($0.coordinate.latitude, $0.coordinate.longitude) }
        Task { @MainActor in
            if let point { self.finish(.success(point)) }
            else { self.finish(.failure(LocationIssue.unavailable)) }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.finish(.failure(LocationIssue.unavailable)) }
    }

    func find(_ query: String, near: Point?) async throws -> [Place] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let near {
            request.region = MKCoordinateRegion(center: near.coordinate, latitudinalMeters: 14_000, longitudinalMeters: 14_000)
        }
        let search = MKLocalSearch(request: request)
        do {
            let response = try await withTaskCancellationHandler {
                try await search.start()
            } onCancel: { search.cancel() }
            try Task.checkCancellation()
            var seen = Set<String>()
            return Array(response.mapItems.compactMap { item -> Place? in
                guard let name = item.name else { return nil }
                let coordinate = item.placemark.coordinate
                if let near {
                    let start = CLLocation(latitude: near.latitude, longitude: near.longitude)
                    let end = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
                    guard start.distance(from: end) <= 20_000 else { return nil }
                }
                let address = item.placemark.title ?? "Адрес отсутствует в Apple Maps"
                guard seen.insert("\(name)|\(address)").inserted else { return nil }
                return Place(name: name, address: address, point: Point(coordinate.latitude, coordinate.longitude),
                             website: item.url.flatMap { $0.safeHTTPS ? $0 : nil })
            }.prefix(5))
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        } catch {
            try Task.checkCancellation()
            throw AssistantIssue("Apple Maps не удалось выполнить поиск. Проверь сеть и повтори.")
        }
    }

    func walk(_ start: Point, _ end: Place) async throws -> WalkingRoute {
        let request = MKDirections.Request()
        request.source = start.mapItem("Старт")
        request.destination = end.point.mapItem(end.name)
        request.transportType = .walking
        let directions = MKDirections(request: request)
        let result: MKDirections.Response
        do {
            result = try await withTaskCancellationHandler {
                try await directions.calculate()
            } onCancel: { directions.cancel() }
        } catch {
            try Task.checkCancellation()
            throw AssistantIssue("Apple Maps не вернул пеший маршрут между этими точками.")
        }
        guard let route = result.routes.first else { throw AssistantIssue("Apple Maps не вернул пеший маршрут.") }
        var coordinates = Array(repeating: kCLLocationCoordinate2DInvalid, count: route.polyline.pointCount)
        route.polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: coordinates.count))
        return WalkingRoute(start: start, destination: end, seconds: route.expectedTravelTime, meters: route.distance,
                            path: coordinates.map { Point($0.latitude, $0.longitude) })
    }
}

extension Point {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
    func mapItem(_ name: String) -> MKMapItem {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        return item
    }
}

@MainActor final class Voice: ObservableObject {
    @Published private(set) var recording = false
    @Published var issue = ""
    private let engine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU"))
    private let speaker = AVSpeechSynthesizer()
    private var recognition: SFSpeechRecognitionTask?
    private var ownedRequest: SFSpeechAudioBufferRecognitionRequest?
    private var generation = UUID()
    private var finishTimeout: Task<Void, Never>?

    func start(update: @escaping (String, Bool) -> Void) async {
        guard !recording else { return }
        issue = ""
        guard let recognizer, recognizer.isAvailable else { issue = "Распознавание речи сейчас недоступно."; return }
        guard recognizer.supportsOnDeviceRecognition else {
            issue = "На этом устройстве недоступна офлайн-диктовка по-русски. Можно ввести текст."
            return
        }
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        let mic = await AVAudioApplication.requestRecordPermission()
        guard speech == .authorized, mic else { issue = "Разреши микрофон и распознавание речи в настройках iOS."; return }
        guard !recording else { return }
        do {
            speaker.stopSpeaking(at: .immediate)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            let node = engine.inputNode
            let format = node.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else { throw AssistantIssue("Нет доступного входа микрофона.") }
            node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in request.append(buffer) }
            recording = true
            ownedRequest = request
            try engine.start()
            let id = UUID()
            generation = id
            recognition = recognizer.recognitionTask(with: request) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let final = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor in
                    guard let self, self.generation == id else { return }
                    if final || failed { self.stop() }
                    if let text { update(text, final && !failed) }
                }
            }
        } catch {
            stop()
            issue = "Не удалось включить микрофон."
        }
    }

    func finishRecording() {
        guard recording, finishTimeout == nil else { return }
        engine.pause()
        ownedRequest?.endAudio()
        finishTimeout = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            self?.stop()
        }
    }

    func stop() {
        finishTimeout?.cancel()
        finishTimeout = nil
        generation = UUID()
        if recording {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
        }
        recording = false
        ownedRequest?.endAudio()
        recognition?.cancel()
        recognition = nil
        ownedRequest = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speak(_ text: String) {
        if recording { stop() }
        speaker.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        speaker.usesApplicationAudioSession = false
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        speaker.speak(utterance)
    }
}
