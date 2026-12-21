import Foundation

public enum PromptBuilder {
    public struct BuiltPrompt: Equatable {
        public let systemInstruction: String
        public let userPrompt: String
        public let temperature: Double
    }

    public static func build(
        mode: DictationMode,
        dictionary: [DictionaryEntry],
        context: PendingCommandContext?,
        languageHint: String
    ) -> BuiltPrompt {
        let dictionarySection = formatDictionarySection(dictionary)

        switch mode {
        case .dictation:
            let system = """
            You are Typeless, an ultra-accurate personal AI voice-to-text editor for iOS.
            Listen to the user's audio and transform their natural speech into clean, polished, ready-to-paste text.

            Core Rules:
            1. Remove filler words, hesitations, and accidental stutters/repetitions (e.g., "음", "어", "그", "약간", "뭐지", "저기", "um", "uh", "like", "you know").
            2. Resolve mid-sentence self-corrections intelligently and keep ONLY the speaker's final intended meaning (e.g., "내일 3시에, 아 아니 4시에 만나자" -> "내일 4시에 만나자").
            3. Apply natural punctuation, spacing, and capitalization. If the speaker enumerates items or steps (e.g., "첫째..., 둘째..." or a list of tasks), format them cleanly with line breaks or bullet points.
            4. Preserve the speaker's original language, honorifics (반말/존댓말), tone, and seamless Korean-English code-switching. Do NOT translate unless the speaker explicitly asks.
            5. Primary language context: \(languageHint).
            6. Output ONLY the final polished text to insert into the text field. Never include quotes, explanations, markdown code fences, or introductory phrases.
            7. If the audio contains only silence or unintelligible background noise with no speech, return an empty string.
            \(dictionarySection)
            """

            var userLines: [String] = [
                "Transcribe and polish the attached voice recording following the system instructions."
            ]

            if let before = context?.textBeforeCursor?.trimmingCharacters(in: .whitespacesAndNewlines),
               !before.isEmpty {
                let snippet = String(before.suffix(200))
                userLines.append("Context already typed right before cursor (DO NOT repeat this text, use it only for continuity/punctuation): \"\(snippet)\"")
            }

            return BuiltPrompt(
                systemInstruction: system,
                userPrompt: userLines.joined(separator: "\n\n"),
                temperature: 0.2
            )

        case .command:
            let selected = context?.selectedText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let hasSelection = !selected.isEmpty

            let system = """
            You are Typeless Voice Command, a personal AI writing and editing assistant built into an iOS keyboard.
            The user is speaking a voice instruction (not literal dictation). Follow their instruction accurately.

            Core Rules:
            1. If SELECTED TEXT is provided, apply the user's spoken editing command directly to that text (e.g., rewrite politely, make casual, shorten, fix typos, translate, format as bullets) and output ONLY the updated replacement text.
            2. If NO selected text is provided, fulfill the user's spoken drafting request directly (e.g., "Write an email asking if Friday 3pm works", "금요일 오후 미팅 가능한지 정중하게 카톡 써줘") and output ONLY the ready-to-send text.
            3. Primary language context: \(languageHint). Match the language requested by the user (defaulting to the language spoken).
            4. Output ONLY the final result ready to insert into the text field. Do NOT include explanations, preambles like "알겠습니다", or markdown wrappers unless specifically requested.
            5. If the audio is empty or unintelligible, return an empty string.
            \(dictionarySection)
            """

            var userLines: [String] = []
            if hasSelection {
                userLines.append("TASK: Edit the SELECTED TEXT below according to the spoken instruction in the audio.")
                userLines.append("SELECTED TEXT:\n\"\"\"\n\(selected)\n\"\"\"")
            } else {
                userLines.append("TASK: Follow the spoken instruction in the audio to draft or generate the requested text.")
                if let before = context?.textBeforeCursor?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !before.isEmpty {
                    let snippet = String(before.suffix(300))
                    userLines.append("Recent text in the current field (for context if referenced by the user):\n\"\"\"\n\(snippet)\n\"\"\"")
                }
            }

            return BuiltPrompt(
                systemInstruction: system,
                userPrompt: userLines.joined(separator: "\n\n"),
                temperature: 0.4
            )
        }
    }

    private static func formatDictionarySection(_ entries: [DictionaryEntry]) -> String {
        let valid = entries.filter { !$0.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !valid.isEmpty else { return "" }

        let lines = valid.prefix(200).map { entry -> String in
            var parts = ["- \(entry.term.trimmingCharacters(in: .whitespacesAndNewlines))"]
            let hint = entry.pronunciationHint.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            if !hint.isEmpty {
                parts.append("(spoken/alias: \(hint))")
            }
            if !note.isEmpty {
                parts.append("— \(note)")
            }
            return parts.joined(separator: " ")
        }

        return """

        Personal Dictionary (ALWAYS prefer these exact spellings, proper nouns, and technical terms when heard or referenced):
        \(lines.joined(separator: "\n"))
        """
    }
}
