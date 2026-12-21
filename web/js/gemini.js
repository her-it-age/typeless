function formatDictionarySection(entries) {
  const valid = (entries || []).filter((e) => e.term && e.term.trim());
  if (!valid.length) return "";

  const lines = valid.slice(0, 200).map((entry) => {
    const parts = [`- ${entry.term.trim()}`];
    if (entry.pronunciationHint && entry.pronunciationHint.trim()) {
      parts.push(`(spoken/alias: ${entry.pronunciationHint.trim()})`);
    }
    if (entry.note && entry.note.trim()) {
      parts.push(`— ${entry.note.trim()}`);
    }
    return parts.join(" ");
  });

  return `\n\nPersonal Dictionary (ALWAYS prefer these exact spellings, proper nouns, and technical terms when heard or referenced):\n${lines.join("\n")}`;
}

export function buildPrompt({ mode, dictionary, existingText, languageHint }) {
  const dictSection = formatDictionarySection(dictionary);
  const trimmedExisting = (existingText || "").trim();

  if (mode === "command") {
    const hasExisting = trimmedExisting.length > 0;
    const systemInstruction = `You are Typeless Voice Command, a personal AI writing and editing assistant on iOS.
The user is speaking a voice instruction (not literal dictation). Follow their instruction accurately.

Core Rules:
1. If EXISTING TEXT is provided, apply the user's spoken editing instruction directly to that text (e.g., rewrite politely, make casual, shorten, fix typos, translate, format as bullets) and output ONLY the updated replacement text.
2. If NO existing text is provided, fulfill the user's spoken drafting request directly (e.g., "금요일 오후 미팅 가능한지 정중하게 메일 써줘", "Write a friendly Slack update") and output ONLY the ready-to-send text.
3. Primary language context: ${languageHint}. Match the language requested by the user (defaulting to the language spoken).
4. Output ONLY the final result ready to copy and paste. Do NOT include explanations, preambles like "알겠습니다", or markdown code fences unless specifically requested.
5. If the audio is empty or unintelligible, return an empty string.${dictSection}`;

    const userPrompt = hasExisting
      ? `TASK: Edit the EXISTING TEXT below according to the spoken instruction in the audio.\n\nEXISTING TEXT:\n"""\n${trimmedExisting}\n"""`
      : "TASK: Follow the spoken instruction in the audio to draft or generate the requested text.";

    return { systemInstruction, userPrompt, temperature: 0.4 };
  }

  const systemInstruction = `You are Typeless, an ultra-accurate personal AI voice-to-text editor on iOS.
Listen to the user's audio and transform their natural speech into clean, polished, ready-to-paste text.

Core Rules:
1. Remove filler words, hesitations, and accidental stutters/repetitions (e.g., "음", "어", "그", "약간", "뭐지", "저기", "um", "uh", "like", "you know").
2. Resolve mid-sentence self-corrections intelligently and keep ONLY the speaker's final intended meaning (e.g., "내일 3시에, 아 아니 4시에 만나자" -> "내일 4시에 만나자").
3. Apply natural punctuation, spacing, and capitalization. If the speaker enumerates items or steps, format them cleanly with line breaks or bullet points.
4. Preserve the speaker's original language, honorifics (반말/존댓말), tone, and seamless Korean-English code-switching. Do NOT translate unless explicitly asked.
5. Primary language context: ${languageHint}.
6. Output ONLY the final polished text ready to paste. Never include quotes, explanations, markdown code fences, or introductory phrases.
7. If the audio contains only silence or unintelligible background noise with no speech, return an empty string.${dictSection}`;

  let userPrompt = "Transcribe and polish the attached voice recording following the system instructions.";
  if (trimmedExisting) {
    const snippet = trimmedExisting.slice(-220);
    userPrompt += `\n\nContext already written above (DO NOT repeat this text; use it only for tone/continuity): "${snippet}"`;
  }

  return { systemInstruction, userPrompt, temperature: 0.2 };
}

function sanitizeOutput(text) {
  let result = (text || "").trim();
  if (result.startsWith("```") && result.endsWith("```")) {
    const lines = result.split(/\r?\n/);
    if (lines.length >= 3) {
      result = lines.slice(1, -1).join("\n").trim();
    }
  }
  return result;
}

async function callGenerateContent({ apiKey, modelId, body }) {
  const cleanKey = (apiKey || "").trim();
  if (!cleanKey) {
    throw new Error("Gemini API 키가 설정되지 않았습니다. 오른쪽 위 ⚙️ 설정에서 API 키를 입력해 주세요.");
  }

  const cleanModel = (modelId || "gemini-3.5-flash-lite")
    .trim()
    .replace(/^models\//, "");

  const url = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(cleanModel)}:generateContent?key=${encodeURIComponent(cleanKey)}`;

  let response;
  try {
    response = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json"
      },
      body: JSON.stringify(body)
    });
  } catch (err) {
    throw new Error(`네트워크 오류: ${err?.message || "인터넷 연결을 확인해 주세요."}`);
  }

  const data = await response.json().catch(() => null);

  if (!response.ok) {
    const message = data?.error?.message || `HTTP ${response.status}`;
    throw new Error(`Gemini API 오류 (${response.status}): ${message}`);
  }

  const parts = data?.candidates?.[0]?.content?.parts || [];
  const text = parts.map((p) => p.text || "").join("");
  return text;
}

export async function processVoiceWithGemini({
  apiKey,
  modelId,
  audioBase64,
  mimeType,
  mode,
  dictionary,
  existingText,
  languageHint
}) {
  const prompt = buildPrompt({ mode, dictionary, existingText, languageHint });
  const raw = await callGenerateContent({
    apiKey,
    modelId,
    body: {
      systemInstruction: {
        parts: [{ text: prompt.systemInstruction }]
      },
      contents: [
        {
          role: "user",
          parts: [
            {
              inlineData: {
                mimeType,
                data: audioBase64
              }
            },
            {
              text: prompt.userPrompt
            }
          ]
        }
      ],
      generationConfig: {
        temperature: prompt.temperature
      }
    }
  });

  const cleaned = sanitizeOutput(raw);
  if (!cleaned) {
    throw new Error("인식된 음성이 없거나 응답이 비어 있습니다. 마이크 가까이에서 다시 말씀해 주세요.");
  }
  return cleaned;
}

export async function testGeminiConnection({ apiKey, modelId }) {
  const raw = await callGenerateContent({
    apiKey,
    modelId,
    body: {
      contents: [
        {
          role: "user",
          parts: [{ text: "Reply with exactly: OK" }]
        }
      ],
      generationConfig: {
        temperature: 0
      }
    }
  });
  return raw.trim() || "OK";
}

export async function fetchAvailableModels({ apiKey }) {
  const cleanKey = (apiKey || "").trim();
  if (!cleanKey) {
    throw new Error("먼저 Gemini API 키를 입력해 주세요.");
  }

  const url = `https://generativelanguage.googleapis.com/v1beta/models?key=${encodeURIComponent(cleanKey)}`;
  const response = await fetch(url);
  const data = await response.json().catch(() => null);

  if (!response.ok) {
    const message = data?.error?.message || `HTTP ${response.status}`;
    throw new Error(`모델 목록 조회 실패 (${response.status}): ${message}`);
  }

  const models = (data?.models || [])
    .filter((m) => Array.isArray(m.supportedGenerationMethods) && m.supportedGenerationMethods.includes("generateContent"))
    .map((m) => ({
      id: String(m.name || "").replace(/^models\//, ""),
      displayName: m.displayName || String(m.name || "").replace(/^models\//, "")
    }))
    .filter((m) => m.id.includes("gemini"));

  return models;
}
