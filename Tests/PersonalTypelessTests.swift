import XCTest
@testable import PersonalTypeless

final class PersonalTypelessTests: XCTestCase {
    func testDictationPromptIncludesDictionaryAndBeforeContext() {
        let dictionary = [
            DictionaryEntry(term: "Typeless", pronunciationHint: "타입리스", note: "AI 음성 키보드"),
            DictionaryEntry(term: "XcodeGen", pronunciationHint: "엑스코드젠", note: "")
        ]
        let context = PendingCommandContext(
            mode: .dictation,
            textBeforeCursor: "안녕하세요, 오늘 회의에서 ",
            source: .keyboard
        )

        let built = PromptBuilder.build(
            mode: .dictation,
            dictionary: dictionary,
            context: context,
            languageHint: "한국어"
        )

        XCTAssertTrue(built.systemInstruction.contains("Typeless"))
        XCTAssertTrue(built.systemInstruction.contains("타입리스"))
        XCTAssertTrue(built.systemInstruction.contains("XcodeGen"))
        XCTAssertTrue(built.userPrompt.contains("안녕하세요, 오늘 회의에서"))
        XCTAssertEqual(built.temperature, 0.2, accuracy: 0.001)
    }

    func testCommandPromptWithSelectedTextTargetsEditMode() {
        let context = PendingCommandContext(
            mode: .command,
            selectedText: "내일 시간 됨?",
            source: .keyboard
        )

        let built = PromptBuilder.build(
            mode: .command,
            dictionary: [],
            context: context,
            languageHint: "한국어"
        )

        XCTAssertTrue(built.userPrompt.contains("SELECTED TEXT"))
        XCTAssertTrue(built.userPrompt.contains("내일 시간 됨?"))
        XCTAssertEqual(built.temperature, 0.4, accuracy: 0.001)
    }

    func testGeminiOutputSanitizerStripsMarkdownCodeFences() {
        let client = GeminiClient()
        let fenced = """
        ```text
        내일 오후 3시에 미팅 가능하실까요?
        ```
        """
        XCTAssertEqual(client.sanitizeOutput(fenced), "내일 오후 3시에 미팅 가능하실까요?")
    }

    func testSessionSnapshotStalenessDetection() {
        let fresh = SessionSnapshot(phase: .standby, heartbeatAt: Date())
        XCTAssertTrue(fresh.isBackgroundSessionAlive)

        let stale = SessionSnapshot(phase: .standby, heartbeatAt: Date().addingTimeInterval(-30))
        XCTAssertFalse(stale.isBackgroundSessionAlive)

        let inactive = SessionSnapshot(phase: .inactive, heartbeatAt: Date())
        XCTAssertFalse(inactive.isBackgroundSessionAlive)
    }

    func testCustomModelSelectionFallback() {
        var settings = AppSettings(selectedModelPreset: "custom", customModelID: "  gemini-3.7-flash  ")
        XCTAssertEqual(settings.effectiveModelID, "gemini-3.7-flash")

        settings.customModelID = "   "
        XCTAssertEqual(settings.effectiveModelID, "gemini-3.5-flash-lite")
    }
}
