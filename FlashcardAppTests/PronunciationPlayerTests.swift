import AVFoundation
import XCTest
@testable import FlashcardApp

final class PronunciationPlayerTests: XCTestCase {
    private let clipName = String(repeating: "c", count: 64) + ".mp3"

    // MARK: URL policy

    func testOnlyHTTPSOrTheLocalAPIOriginIsAccepted() {
        let prod = "https://kiokoto.com/api"
        XCTAssertEqual(APIContentMediaURL.resolve("https://kiokoto.com/api/media/tts-audio/\(clipName)", apiBaseURL: prod)?.absoluteString,
                       "https://kiokoto.com/api/media/tts-audio/\(clipName)")
        XCTAssertEqual(APIContentMediaURL.resolve("https://cdn.example.com/tts-audio/\(clipName)", apiBaseURL: prod)?.host, "cdn.example.com",
                       "TTS_AUDIO_BASE_URL may point at a CDN, always over HTTPS")
        XCTAssertNil(APIContentMediaURL.resolve("http://kiokoto.com/api/media/tts-audio/\(clipName)", apiBaseURL: prod), "No plain HTTP in production")
        XCTAssertNil(APIContentMediaURL.resolve("file:///etc/passwd", apiBaseURL: prod))
        XCTAssertNil(APIContentMediaURL.resolve("javascript:alert(1)", apiBaseURL: prod))
        XCTAssertNil(APIContentMediaURL.resolve("https://user:pw@kiokoto.com/a.mp3", apiBaseURL: prod))
        XCTAssertNil(APIContentMediaURL.resolve("//evil.example/a.mp3", apiBaseURL: prod))
        XCTAssertNil(APIContentMediaURL.resolve("  ", apiBaseURL: prod))
        XCTAssertNil(APIContentMediaURL.resolve(nil, apiBaseURL: prod))

        let local = "http://localhost:18081/api"
        XCTAssertEqual(APIContentMediaURL.resolve("http://localhost:18081/api/media/tts-audio/\(clipName)", apiBaseURL: local)?.port, 18081)
        XCTAssertNil(APIContentMediaURL.resolve("http://other.example/api/media/tts-audio/\(clipName)", apiBaseURL: local))
    }

    func testARelativePathResolvesAgainstTheAPIOrigin() {
        XCTAssertEqual(APIContentMediaURL.resolve("/api/media/tts-audio/\(clipName)", apiBaseURL: "https://kiokoto.com/api")?.absoluteString,
                       "https://kiokoto.com/api/media/tts-audio/\(clipName)")
        XCTAssertEqual(APIContentMediaURL.resolve("/api/media/tts-audio/\(clipName)", apiBaseURL: "http://localhost:18081/api")?.absoluteString,
                       "http://localhost:18081/api/media/tts-audio/\(clipName)")
    }

    // MARK: Payloads

    func testKanjiDetailDecodesReadingAndWordAudioAndToleratesBadValues() throws {
        let json = """
        {"id":"k1","character":"米","onyomi":"ベイ マイ","kunyomi":"こめ よね-",
         "audioUrl":"/api/media/tts-audio/\(clipName)",
         "readingAudio":[{"reading":"ベイ","audioUrl":"https://kiokoto.com/api/media/tts-audio/\(clipName)"},
                         {"reading":"よね-","audioUrl":"http://evil.example/x.mp3"}],
         "examples":[{"id":"e1","word":"米","reading":"こめ","audioUrl":"https://kiokoto.com/api/media/tts-audio/\(clipName)"},
                     {"id":"e2","word":"新米","reading":null,"audioUrl":42}],
         "components":[]}
        """
        let dto = try JSONDecoder().decode(BJTKanjiDetailDTO.self, from: Data(json.utf8))
        XCTAssertEqual(dto.readingAudio.count, 2)
        XCTAssertNil(dto.examples[1].audioUrl, "A malformed audioUrl is no clip, not a failed entry")
        let detail = DictionaryEntryMapper.kanji(dto, apiBaseURL: "https://kiokoto.com/api")
        XCTAssertEqual(detail.audioURL?.lastPathComponent, clipName)
        XCTAssertEqual(detail.readingAudio.keys.sorted(), ["ベイ"], "Readings are keyed by the displayed token; unsafe URLs are dropped")
        XCTAssertEqual(detail.words.first?.audioURL?.lastPathComponent, clipName)
        XCTAssertNil(detail.words.last?.audioURL)
        XCTAssertEqual(detail.onyomi, ["ベイ", "マイ"])
        XCTAssertEqual(detail.kunyomi, ["こめ", "よね-"])
    }

    func testKanjiDetailWithoutAudioStaysAsBefore() throws {
        let dto = try JSONDecoder().decode(BJTKanjiDetailDTO.self, from: Data(#"{"id":"k1","character":"米"}"#.utf8))
        XCTAssertTrue(dto.readingAudio.isEmpty)
        XCTAssertTrue(DictionaryEntryMapper.kanji(dto, apiBaseURL: "https://kiokoto.com/api").readingAudio.isEmpty)
    }

    func testLexemeAudioMapsToTheVocabularyEntry() throws {
        let json = #"{"id":"w1","headword":"食べる","reading":"たべる","audioUrl":"/api/media/tts-audio/\#(clipName)","senses":[]}"#
        let dto = try JSONDecoder().decode(BJTLexemeDetailDTO.self, from: Data(json.utf8))
        let detail = DictionaryEntryMapper.vocabulary(dto, apiBaseURL: "https://kiokoto.com/api")
        XCTAssertEqual(detail.audioURL?.absoluteString, "https://kiokoto.com/api/media/tts-audio/\(clipName)")
        let bad = try JSONDecoder().decode(BJTLexemeDetailDTO.self, from: Data(#"{"id":"w1","headword":"食べる","audioUrl":{"x":1}}"#.utf8))
        XCTAssertNil(bad.audioUrl)
    }

    func testLinkedSentencesDecodeWithTheLexemeAndKeepTheirClip() throws {
        let json = """
        {"id":"w1","headword":"どうも","senses":[{"meaningVi":"cảm ơn","partOfSpeech":"adv",
          "exampleLinks":[{"exampleSentence":{"id":"s1","japaneseText":"どうもありがとう。",
          "audioUrl":"/api/media/tts-audio/\(clipName)"}}]}]}
        """
        let dto = try JSONDecoder().decode(BJTLexemeDetailDTO.self, from: Data(json.utf8))
        let detail = DictionaryEntryMapper.vocabulary(dto, apiBaseURL: "https://kiokoto.com/api")
        XCTAssertEqual(detail.meanings.first?.text, "cảm ơn")
        XCTAssertEqual(detail.linkedExamples.first?.id, "s1")
        XCTAssertEqual(detail.linkedExamples.first?.audioURL?.lastPathComponent, clipName)
    }

    func testExampleSentencesCarryTheirRecording() throws {
        let json = """
        [{"id":"s1","kind":"example","title":"食べるな。","reading":"たべるな。","description":"Cấm ăn.",
          "audioUrl":"https://kiokoto.com/api/media/tts-audio/\(clipName)"},
         {"id":"s2","kind":"example","title":"食べるものには気をつけてください。","reading":"たべるものにはきをつけてください。","description":"…"}]
        """
        let results = try JSONDecoder().decode([BJTSearchResultDTO].self, from: Data(json.utf8))
        let examples = CardExampleLookup.examples(from: results, term: "食べる", cardReading: "たべる", apiBaseURL: "https://kiokoto.com/api")
        XCTAssertEqual(examples.first { $0.id == "s1" }?.audioURL?.lastPathComponent, clipName)
        XCTAssertNil(examples.first { $0.id == "s2" }?.audioURL)
    }

    func testKanjiWordSpeaksItsFirstReadingWithoutNotation() {
        XCTAssertEqual(KanjiDetail.Word(word: "生~", reading: "なま~", meaning: nil, hanViet: nil).spokenText, "なま")
        XCTAssertEqual(KanjiDetail.Word(word: "新米", reading: nil, meaning: nil, hanViet: nil).spokenText, "新米")
    }

    // MARK: Player

    func testPlayerWithoutRecordingSpeaksAtOnceAndNeverTouchesTheNetwork() {
        let clips = FakeClipPlayer()
        var spoken: [String] = []
        PronunciationPlayer(clips: clips).play(Pronunciation(text: "こめ")) { spoken.append($0) }
        XCTAssertEqual(spoken, ["こめ"])
        XCTAssertTrue(clips.played.isEmpty)
    }

    func testPlayerFallsBackOnlyOnceAndOnlyForTheCurrentClip() throws {
        let clips = FakeClipPlayer()
        let player = PronunciationPlayer(clips: clips)
        var spoken: [String] = []
        let url = try XCTUnwrap(URL(string: "https://kiokoto.com/a.mp3"))
        player.play(Pronunciation(text: "いち", audioURL: url)) { spoken.append($0) }
        player.play(Pronunciation(text: "に", audioURL: url)) { spoken.append($0) }
        clips.failLast()
        clips.failLast()
        XCTAssertEqual(spoken, ["に"], "The first clip was replaced: its failure must not speak")
    }

    /// Real AVPlayer against a refused local port: the failure arrives (offline path) and calls back exactly once.
    func testRemoteClipPlayerReportsAnUnreachableClipAsFailure() throws {
        let player = RemoteAudioClipPlayer(readyTimeout: 8)
        let url = try XCTUnwrap(URL(string: "http://127.0.0.1:9/api/media/tts-audio/\(clipName)"))
        let failed = expectation(description: "fallback")
        failed.assertForOverFulfill = true
        player.play(url) { failed.fulfill() }
        wait(for: [failed], timeout: 10)
        player.stop()
    }

    /// A clip that never becomes ready (blackholed address) times out into the fallback instead of staying silent.
    func testRemoteClipPlayerTimesOutIntoTheFallback() throws {
        let player = RemoteAudioClipPlayer(readyTimeout: 0.5)
        let url = try XCTUnwrap(URL(string: "https://10.255.255.1/api/media/tts-audio/\(clipName)"))
        let failed = expectation(description: "timeout fallback")
        player.play(url) { failed.fulfill() }
        wait(for: [failed], timeout: 3)
        player.stop()
    }

    func testStoppingARemoteClipCancelsItsFallback() throws {
        let player = RemoteAudioClipPlayer(readyTimeout: 0.3)
        let url = try XCTUnwrap(URL(string: "https://10.255.255.1/x.mp3"))
        let failed = expectation(description: "no fallback after stop")
        failed.isInverted = true
        player.play(url) { failed.fulfill() }
        player.stop()
        wait(for: [failed], timeout: 1)
    }

    /// A playable local clip plays to its end without ever calling the fallback.
    @MainActor
    func testRemoteClipPlayerPlaysAValidClipWithoutFallback() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pronunciation-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        try {
            // Scoped so the file is finalized (closed) before it is played.
            let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 22_050, channels: 1))
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1])
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 11_025))
            buffer.frameLength = 11_025
            try file.write(from: buffer)
            file.close()
        }()
        let playable = try await AVURLAsset(url: url).load(.isPlayable)
        XCTAssertTrue(playable, "fixture must be a playable clip")

        let player = RemoteAudioClipPlayer(readyTimeout: 3)
        let failed = expectation(description: "no fallback for a valid clip")
        failed.isInverted = true
        player.play(url) { failed.fulfill() }
        await fulfillment(of: [failed], timeout: 4)
        player.stop()
    }
}
