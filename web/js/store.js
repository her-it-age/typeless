const KEYS = {
  apiKey: "typeless.pwa.apiKey",
  settings: "typeless.pwa.settings",
  dictionary: "typeless.pwa.dictionary",
  history: "typeless.pwa.history",
  mode: "typeless.pwa.mode"
};

export const MODEL_PRESETS = [
  {
    id: "gemini-2.5-flash",
    title: "Gemini 2.5 Flash (추천)",
    subtitle: "음성 이해·한영 혼용·문장 다듬기 균형 최적"
  },
  {
    id: "gemini-2.5-flash-lite",
    title: "Gemini 2.5 Flash-Lite",
    subtitle: "가장 빠르고 저렴한 초저지연 모델"
  },
  {
    id: "gemini-2.0-flash",
    title: "Gemini 2.0 Flash",
    subtitle: "안정적인 멀티모달 Flash 모델"
  },
  {
    id: "custom",
    title: "직접 입력 (최신 모델명)",
    subtitle: "예: gemini-3.7-flash 등 원하는 모델 ID 입력"
  }
];

export const DEFAULT_SETTINGS = {
  modelPreset: "gemini-2.5-flash",
  customModelId: "",
  languageHint: "한국어 (영어 전문용어 혼용 자연스럽게 지원)",
  autoCopy: true
};

function readJSON(key, fallback) {
  try {
    const raw = localStorage.getItem(key);
    if (!raw) return fallback;
    return JSON.parse(raw);
  } catch {
    return fallback;
  }
}

function writeJSON(key, value) {
  try {
    localStorage.setItem(key, JSON.stringify(value));
  } catch {
    // Ignore quota errors
  }
}

export const store = {
  getApiKey() {
    return (localStorage.getItem(KEYS.apiKey) || "").trim();
  },

  setApiKey(key) {
    const trimmed = (key || "").trim();
    if (!trimmed) {
      localStorage.removeItem(KEYS.apiKey);
    } else {
      localStorage.setItem(KEYS.apiKey, trimmed);
    }
  },

  getSettings() {
    return { ...DEFAULT_SETTINGS, ...readJSON(KEYS.settings, {}) };
  },

  saveSettings(settings) {
    writeJSON(KEYS.settings, { ...DEFAULT_SETTINGS, ...settings });
  },

  getEffectiveModelId(settings = this.getSettings()) {
    if (settings.modelPreset === "custom") {
      const custom = (settings.customModelId || "").trim();
      return custom || "gemini-2.5-flash";
    }
    return settings.modelPreset || "gemini-2.5-flash";
  },

  getMode() {
    const saved = localStorage.getItem(KEYS.mode);
    return saved === "command" ? "command" : "dictation";
  },

  setMode(mode) {
    localStorage.setItem(KEYS.mode, mode === "command" ? "command" : "dictation");
  },

  getDictionary() {
    const list = readJSON(KEYS.dictionary, []);
    return Array.isArray(list) ? list : [];
  },

  saveDictionary(entries) {
    writeJSON(KEYS.dictionary, entries);
  },

  addDictionaryEntry({ term, pronunciationHint = "", note = "" }) {
    const cleanTerm = term.trim();
    if (!cleanTerm) return this.getDictionary();
    const entries = this.getDictionary();
    const entry = {
      id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random()),
      term: cleanTerm,
      pronunciationHint: pronunciationHint.trim(),
      note: note.trim(),
      createdAt: new Date().toISOString()
    };
    const next = [entry, ...entries];
    this.saveDictionary(next);
    return next;
  },

  deleteDictionaryEntry(id) {
    const next = this.getDictionary().filter((item) => item.id !== id);
    this.saveDictionary(next);
    return next;
  },

  getHistory() {
    const list = readJSON(KEYS.history, []);
    return Array.isArray(list) ? list : [];
  },

  addHistory({ mode, text }) {
    const clean = (text || "").trim();
    if (!clean) return this.getHistory();
    const item = {
      id: crypto.randomUUID ? crypto.randomUUID() : String(Date.now() + Math.random()),
      mode,
      text: clean,
      createdAt: new Date().toISOString()
    };
    const next = [item, ...this.getHistory()].slice(0, 30);
    writeJSON(KEYS.history, next);
    return next;
  },

  deleteHistoryItem(id) {
    const next = this.getHistory().filter((item) => item.id !== id);
    writeJSON(KEYS.history, next);
    return next;
  },

  clearHistory() {
    writeJSON(KEYS.history, []);
    return [];
  }
};
