import { MODEL_PRESETS, store } from "./store.js";
import { VoiceRecorder } from "./recorder.js";
import { fetchAvailableModels, processVoiceWithGemini, testGeminiConnection } from "./gemini.js";

// DOM references
const statusDot = document.getElementById("statusDot");
const modelBadge = document.getElementById("modelBadge");
const apiKeyBanner = document.getElementById("apiKeyBanner");
const modeDictationBtn = document.getElementById("modeDictationBtn");
const modeCommandBtn = document.getElementById("modeCommandBtn");
const modeHint = document.getElementById("modeHint");
const editorLabel = document.getElementById("editorLabel");
const outputText = document.getElementById("outputText");
const pasteBtn = document.getElementById("pasteBtn");
const undoBtn = document.getElementById("undoBtn");
const clearBtn = document.getElementById("clearBtn");
const copyBtn = document.getElementById("copyBtn");
const shareBtn = document.getElementById("shareBtn");
const voiceErrorBox = document.getElementById("voiceErrorBox");
const recorderStatus = document.getElementById("recorderStatus");
const cancelRecordBtn = document.getElementById("cancelRecordBtn");
const micHalo = document.getElementById("micHalo");
const micBtn = document.getElementById("micBtn");
const micIcon = document.getElementById("micIcon");
const recordTimer = document.getElementById("recordTimer");

// Library tab
const subDictBtn = document.getElementById("subDictBtn");
const subHistoryBtn = document.getElementById("subHistoryBtn");
const subviewDict = document.getElementById("subview-dictionary");
const subviewHistory = document.getElementById("subview-history");
const dictForm = document.getElementById("dictForm");
const dictTerm = document.getElementById("dictTerm");
const dictHint = document.getElementById("dictHint");
const dictNote = document.getElementById("dictNote");
const addSampleDictBtn = document.getElementById("addSampleDictBtn");
const dictCount = document.getElementById("dictCount");
const dictList = document.getElementById("dictList");
const historyCount = document.getElementById("historyCount");
const historyList = document.getElementById("historyList");
const clearHistoryBtn = document.getElementById("clearHistoryBtn");

// Settings tab
const apiKeyInput = document.getElementById("apiKeyInput");
const toggleKeyVisibilityBtn = document.getElementById("toggleKeyVisibilityBtn");
const saveKeyBtn = document.getElementById("saveKeyBtn");
const testKeyBtn = document.getElementById("testKeyBtn");
const keyTestStatus = document.getElementById("keyTestStatus");
const modelSelect = document.getElementById("modelSelect");
const refreshModelsBtn = document.getElementById("refreshModelsBtn");
const customModelWrap = document.getElementById("customModelWrap");
const customModelInput = document.getElementById("customModelInput");
const languageHintInput = document.getElementById("languageHintInput");
const autoCopyToggle = document.getElementById("autoCopyToggle");

const toastEl = document.getElementById("toast");

// State
let currentMode = store.getMode();
let phase = "idle"; // idle | recording | processing
let timerInterval = null;
let recordStartMs = 0;
let undoTextSnapshot = null;
let toastTimer = null;

const recorder = new VoiceRecorder({
  onLevel(level) {
    if (phase !== "recording") {
      micHalo.classList.remove("active");
      micHalo.style.transform = "scale(0.85)";
      return;
    }
    micHalo.classList.add("active");
    const scale = 1.0 + level * 0.55;
    micHalo.style.transform = `scale(${scale.toFixed(2)})`;
  }
});

// Icons (inline SVG for crisp rendering on iOS)
const SVG_MIC = `<svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 2a3 3 0 0 0-3 3v7a3 3 0 0 0 6 0V5a3 3 0 0 0-3-3Z"/><path d="M19 10v2a7 7 0 0 1-14 0v-2"/><line x1="12" y1="19" x2="12" y2="22"/></svg>`;
const SVG_SPARKLES = `<svg width="30" height="30" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"><path d="m12 3-1.9 5.8a2 2 0 0 1-1.3 1.3L3 12l5.8 1.9a2 2 0 0 1 1.3 1.3L12 21l1.9-5.8a2 2 0 0 1 1.3-1.3L21 12l-5.8-1.9a2 2 0 0 1-1.3-1.3Z"/></svg>`;
const SVG_STOP = `<svg width="26" height="26" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="6" width="12" height="12" rx="2.5"/></svg>`;

function showToast(message) {
  toastEl.textContent = message;
  toastEl.classList.remove("hidden");
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    toastEl.classList.add("hidden");
  }, 2100);
}

function showError(message) {
  if (!message) {
    voiceErrorBox.classList.add("hidden");
    voiceErrorBox.textContent = "";
    return;
  }
  voiceErrorBox.textContent = message;
  voiceErrorBox.classList.remove("hidden");
}

async function copyToClipboard(text) {
  if (!text) return false;
  try {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      await navigator.clipboard.writeText(text);
      return true;
    }
  } catch {
    // Fallback below
  }

  try {
    const temp = document.createElement("textarea");
    temp.value = text;
    temp.style.position = "fixed";
    temp.style.opacity = "0";
    document.body.appendChild(temp);
    temp.focus();
    temp.select();
    const ok = document.execCommand("copy");
    document.body.removeChild(temp);
    return ok;
  } catch {
    return false;
  }
}

function formatTimer(seconds) {
  const m = String(Math.floor(seconds / 60)).padStart(2, "0");
  const s = String(Math.floor(seconds % 60)).padStart(2, "0");
  return `${m}:${s}`;
}

function switchTab(tabName) {
  document.querySelectorAll(".tab-panel").forEach((el) => {
    el.classList.toggle("active", el.id === `panel-${tabName}`);
  });
  document.querySelectorAll(".tab-btn").forEach((btn) => {
    btn.classList.toggle("active", btn.dataset.tab === tabName);
  });
  if (tabName === "library") {
    renderDictionary();
    renderHistory();
  }
}

function updateModeUI() {
  modeDictationBtn.classList.toggle("active", currentMode === "dictation");
  modeCommandBtn.classList.toggle("active", currentMode === "command");

  const hasText = outputText.value.trim().length > 0;
  if (currentMode === "command") {
    modeHint.textContent = hasText
      ? "입력창의 텍스트를 음성 명령으로 편집합니다 (예: “더 정중하게 바꿔줘”, “영어로 번역해줘”)."
      : "원하는 글을 음성으로 지시하면 초안을 작성합니다 (예: “금요일 미팅 요청 메일 써줘”).";
    editorLabel.textContent = hasText ? "편집 대상 텍스트" : "AI 작성 결과";
  } else {
    modeHint.textContent = "말버릇(음, 어)과 말실수를 정리해 자연스러운 문장으로 변환합니다.";
    editorLabel.textContent = "받아쓰기 결과";
  }

  updateRecorderUI();
}

function updateRecorderUI() {
  const hasApiKey = Boolean(store.getApiKey());
  apiKeyBanner.classList.toggle("hidden", hasApiKey);
  modelBadge.textContent = store.getEffectiveModelId();

  statusDot.className = "brand-dot";
  micBtn.className = "mic-btn";

  if (phase === "recording") {
    statusDot.classList.add("recording");
    micBtn.classList.add("recording");
    micIcon.innerHTML = SVG_STOP;
    recorderStatus.textContent = currentMode === "command"
      ? "음성 명령 듣는 중 · 탭해서 완료"
      : "듣는 중 · 탭해서 변환";
    cancelRecordBtn.classList.remove("hidden");
    recordTimer.classList.remove("hidden");
    micBtn.disabled = false;
  } else if (phase === "processing") {
    statusDot.classList.add("processing");
    micBtn.classList.add("processing");
    micIcon.innerHTML = `<span class="spinner"></span>`;
    recorderStatus.textContent = "Gemini가 문장을 다듬고 있습니다...";
    cancelRecordBtn.classList.add("hidden");
    recordTimer.classList.add("hidden");
    micBtn.disabled = true;
  } else {
    if (!hasApiKey) {
      statusDot.classList.add("warning");
    }
    if (currentMode === "command") {
      micBtn.classList.add("command-mode");
      micIcon.innerHTML = SVG_SPARKLES;
      recorderStatus.textContent = outputText.value.trim()
        ? "탭해서 편집 명령 말하기"
        : "탭해서 AI 작성 명령 말하기";
    } else {
      micIcon.innerHTML = SVG_MIC;
      recorderStatus.textContent = "탭해서 받아쓰기 시작";
    }
    cancelRecordBtn.classList.add("hidden");
    recordTimer.classList.add("hidden");
    micHalo.classList.remove("active");
    micBtn.disabled = false;
  }

  undoBtn.classList.toggle("hidden", undoTextSnapshot === null);
}

async function handleMicPress() {
  showError("");

  if (phase === "processing") return;

  if (phase === "recording") {
    await stopAndProcess();
    return;
  }

  if (!store.getApiKey()) {
    switchTab("settings");
    showToast("먼저 Gemini API 키를 등록해 주세요");
    return;
  }

  try {
    await recorder.start();
    phase = "recording";
    recordStartMs = Date.now();
    recordTimer.textContent = "00:00";
    clearInterval(timerInterval);
    timerInterval = setInterval(() => {
      const elapsed = (Date.now() - recordStartMs) / 1000;
      recordTimer.textContent = formatTimer(elapsed);
    }, 250);
    updateRecorderUI();
  } catch (err) {
    phase = "idle";
    showError(err.message);
    updateRecorderUI();
  }
}

async function stopAndProcess() {
  clearInterval(timerInterval);
  phase = "processing";
  updateRecorderUI();

  try {
    const clip = await recorder.stop();
    if (!clip) {
      phase = "idle";
      updateRecorderUI();
      return;
    }

    const settings = store.getSettings();
    const existingText = outputText.value;
    const result = await processVoiceWithGemini({
      apiKey: store.getApiKey(),
      modelId: store.getEffectiveModelId(settings),
      audioBase64: clip.base64,
      mimeType: clip.mimeType,
      mode: currentMode,
      dictionary: store.getDictionary(),
      existingText,
      languageHint: settings.languageHint
    });

    undoTextSnapshot = existingText;

    if (currentMode === "command") {
      outputText.value = result;
    } else if (!existingText.trim()) {
      outputText.value = result;
    } else {
      outputText.value = `${existingText.trimEnd()}\n${result}`;
    }

    store.addHistory({ mode: currentMode, text: result });

    if (settings.autoCopy) {
      const copied = await copyToClipboard(outputText.value);
      showToast(copied ? "변환 완료 · 클립보드에 복사됨 ✓" : "변환 완료 · 복사하기를 눌러 주세요");
    } else {
      showToast("변환 완료");
    }
  } catch (err) {
    showError(err.message);
  } finally {
    phase = "idle";
    updateModeUI();
  }
}

function handleCancelRecording() {
  clearInterval(timerInterval);
  recorder.cancel();
  phase = "idle";
  updateRecorderUI();
  showToast("녹음이 취소되었습니다");
}

// Dictionary Rendering
function renderDictionary() {
  const entries = store.getDictionary();
  dictCount.textContent = String(entries.length);

  if (!entries.length) {
    dictList.innerHTML = `<div class="empty-state">등록된 단어가 없습니다.<br/>고유명사·영어 전문용어를 추가하면 인식률이 올라갑니다.</div>`;
    return;
  }

  dictList.innerHTML = "";
  for (const entry of entries) {
    const el = document.createElement("div");
    el.className = "list-item";

    const top = document.createElement("div");
    top.className = "list-item-top";

    const info = document.createElement("div");
    const termSpan = document.createElement("span");
    termSpan.className = "item-term";
    termSpan.textContent = entry.term;
    info.appendChild(termSpan);

    if (entry.pronunciationHint) {
      const badge = document.createElement("span");
      badge.className = "item-badge";
      badge.textContent = entry.pronunciationHint;
      info.appendChild(badge);
    }

    const delBtn = document.createElement("button");
    delBtn.type = "button";
    delBtn.className = "chip-btn danger";
    delBtn.textContent = "삭제";
    delBtn.addEventListener("click", () => {
      store.deleteDictionaryEntry(entry.id);
      renderDictionary();
    });

    top.appendChild(info);
    top.appendChild(delBtn);
    el.appendChild(top);

    if (entry.note) {
      const noteEl = document.createElement("div");
      noteEl.className = "item-note";
      noteEl.textContent = entry.note;
      el.appendChild(noteEl);
    }

    dictList.appendChild(el);
  }
}

// History Rendering
function renderHistory() {
  const items = store.getHistory();
  historyCount.textContent = String(items.length);

  if (!items.length) {
    historyList.innerHTML = `<div class="empty-state">아직 변환 기록이 없습니다.</div>`;
    return;
  }

  historyList.innerHTML = "";
  for (const item of items) {
    const el = document.createElement("div");
    el.className = "list-item";

    const meta = document.createElement("div");
    meta.className = "list-item-top";

    const label = document.createElement("span");
    label.className = "item-meta";
    const dateStr = new Date(item.createdAt).toLocaleString("ko-KR", {
      month: "short",
      day: "numeric",
      hour: "2-digit",
      minute: "2-digit"
    });
    label.textContent = `${item.mode === "command" ? "✨ AI 명령" : "🎙️ 받아쓰기"} · ${dateStr}`;

    const delBtn = document.createElement("button");
    delBtn.type = "button";
    delBtn.className = "chip-btn danger";
    delBtn.textContent = "삭제";
    delBtn.addEventListener("click", () => {
      store.deleteHistoryItem(item.id);
      renderHistory();
    });

    meta.appendChild(label);
    meta.appendChild(delBtn);

    const textP = document.createElement("p");
    textP.className = "history-text";
    textP.textContent = item.text;

    const actions = document.createElement("div");
    actions.className = "history-actions";

    const copyItemBtn = document.createElement("button");
    copyItemBtn.type = "button";
    copyItemBtn.className = "chip-btn";
    copyItemBtn.textContent = "복사";
    copyItemBtn.addEventListener("click", async () => {
      const ok = await copyToClipboard(item.text);
      showToast(ok ? "복사되었습니다 ✓" : "복사에 실패했습니다");
    });

    const loadBtn = document.createElement("button");
    loadBtn.type = "button";
    loadBtn.className = "chip-btn";
    loadBtn.textContent = "편집창으로 불러오기";
    loadBtn.addEventListener("click", () => {
      undoTextSnapshot = outputText.value;
      outputText.value = item.text;
      switchTab("voice");
      updateModeUI();
      showToast("편집창에 불러왔습니다");
    });

    actions.appendChild(copyItemBtn);
    actions.appendChild(loadBtn);

    el.appendChild(meta);
    el.appendChild(textP);
    el.appendChild(actions);
    historyList.appendChild(el);
  }
}

function renderModelOptions(extraModels = []) {
  const settings = store.getSettings();
  const seen = new Set();
  modelSelect.innerHTML = "";

  const appendOption = (id, label) => {
    if (seen.has(id)) return;
    seen.add(id);
    const opt = document.createElement("option");
    opt.value = id;
    opt.textContent = label;
    modelSelect.appendChild(opt);
  };

  for (const preset of MODEL_PRESETS) {
    if (preset.id === "custom") continue;
    appendOption(preset.id, `${preset.title} — ${preset.subtitle}`);
  }
  for (const m of extraModels) {
    appendOption(m.id, `${m.displayName} (${m.id})`);
  }
  if (settings.modelPreset !== "custom" && !seen.has(settings.modelPreset)) {
    appendOption(settings.modelPreset, settings.modelPreset);
  }
  appendOption("custom", "직접 입력 (원하는 모델 ID)");

  modelSelect.value = settings.modelPreset;
  customModelWrap.classList.toggle("hidden", settings.modelPreset !== "custom");
}

// Settings Initialization
function initSettingsUI() {
  apiKeyInput.value = store.getApiKey();
  renderModelOptions();

  const settings = store.getSettings();
  customModelInput.value = settings.customModelId;
  languageHintInput.value = settings.languageHint;
  autoCopyToggle.checked = settings.autoCopy;
}

function persistSettingsFromInputs() {
  const next = {
    modelPreset: modelSelect.value,
    customModelId: customModelInput.value.trim(),
    languageHint: languageHintInput.value.trim() || "한국어 (영어 전문용어 혼용 자연스럽게 지원)",
    autoCopy: autoCopyToggle.checked
  };
  store.saveSettings(next);
  customModelWrap.classList.toggle("hidden", next.modelPreset !== "custom");
  updateRecorderUI();
}

// Event Wiring
document.querySelectorAll(".tab-btn").forEach((btn) => {
  btn.addEventListener("click", () => switchTab(btn.dataset.tab));
});

apiKeyBanner.addEventListener("click", () => switchTab("settings"));

modeDictationBtn.addEventListener("click", () => {
  if (phase !== "idle") return;
  currentMode = "dictation";
  store.setMode(currentMode);
  updateModeUI();
});

modeCommandBtn.addEventListener("click", () => {
  if (phase !== "idle") return;
  currentMode = "command";
  store.setMode(currentMode);
  updateModeUI();
});

outputText.addEventListener("input", () => updateModeUI());

micBtn.addEventListener("click", handleMicPress);
cancelRecordBtn.addEventListener("click", handleCancelRecording);

pasteBtn.addEventListener("click", async () => {
  try {
    const clipText = await navigator.clipboard.readText();
    if (!clipText) {
      showToast("클립보드가 비어 있습니다");
      return;
    }
    undoTextSnapshot = outputText.value;
    outputText.value = clipText;
    updateModeUI();
    showToast("붙여넣기 완료");
  } catch {
    outputText.focus();
    showToast("입력창을 길게 눌러 직접 붙여넣어 주세요");
  }
});

undoBtn.addEventListener("click", () => {
  if (undoTextSnapshot === null) return;
  outputText.value = undoTextSnapshot;
  undoTextSnapshot = null;
  updateModeUI();
  showToast("이전 내용으로 되돌렸습니다");
});

clearBtn.addEventListener("click", () => {
  if (!outputText.value) return;
  undoTextSnapshot = outputText.value;
  outputText.value = "";
  updateModeUI();
});

copyBtn.addEventListener("click", async () => {
  const text = outputText.value.trim();
  if (!text) {
    showToast("복사할 텍스트가 없습니다");
    return;
  }
  const ok = await copyToClipboard(text);
  if (ok) {
    copyBtn.classList.add("success");
    copyBtn.textContent = "복사됨 ✓";
    setTimeout(() => {
      copyBtn.classList.remove("success");
      copyBtn.textContent = "복사하기";
    }, 1500);
  } else {
    showToast("텍스트를 길게 눌러 복사해 주세요");
  }
});

shareBtn.addEventListener("click", async () => {
  const text = outputText.value.trim();
  if (!text) {
    showToast("공유할 텍스트가 없습니다");
    return;
  }
  if (navigator.share) {
    try {
      await navigator.share({ text });
    } catch {
      // user cancelled
    }
  } else {
    const ok = await copyToClipboard(text);
    showToast(ok ? "공유 미지원 브라우저 · 클립보드에 복사됨" : "공유 기능을 지원하지 않는 브라우저입니다");
  }
});

// Library sub-tabs
subDictBtn.addEventListener("click", () => {
  subDictBtn.classList.add("active");
  subHistoryBtn.classList.remove("active");
  subviewDict.classList.remove("hidden");
  subviewHistory.classList.add("hidden");
  renderDictionary();
});

subHistoryBtn.addEventListener("click", () => {
  subHistoryBtn.classList.add("active");
  subDictBtn.classList.remove("active");
  subviewHistory.classList.remove("hidden");
  subviewDict.classList.add("hidden");
  renderHistory();
});

dictForm.addEventListener("submit", (e) => {
  e.preventDefault();
  if (!dictTerm.value.trim()) return;
  store.addDictionaryEntry({
    term: dictTerm.value,
    pronunciationHint: dictHint.value,
    note: dictNote.value
  });
  dictTerm.value = "";
  dictHint.value = "";
  dictNote.value = "";
  renderDictionary();
  showToast("개인 사전에 추가되었습니다");
});

addSampleDictBtn.addEventListener("click", () => {
  const samples = [
    { term: "Typeless", pronunciationHint: "타입리스", note: "AI 음성 입력 앱" },
    { term: "Gemini 2.5 Flash", pronunciationHint: "제미나이 플래시", note: "Google 멀티모달 AI 모델" },
    { term: "SwiftUI", pronunciationHint: "스위프트유아이", note: "Apple UI 프레임워크" },
    { term: "GitHub Pages", pronunciationHint: "깃허브 페이지", note: "정적 웹앱 호스팅" }
  ];
  for (const s of samples) {
    store.addDictionaryEntry(s);
  }
  renderDictionary();
  showToast("샘플 단어 4개를 추가했습니다");
});

clearHistoryBtn.addEventListener("click", () => {
  store.clearHistory();
  renderHistory();
  showToast("기록을 모두 삭제했습니다");
});

// Settings events
toggleKeyVisibilityBtn.addEventListener("click", () => {
  const isPassword = apiKeyInput.type === "password";
  apiKeyInput.type = isPassword ? "text" : "password";
  toggleKeyVisibilityBtn.textContent = isPassword ? "숨기기" : "보기";
});

saveKeyBtn.addEventListener("click", () => {
  store.setApiKey(apiKeyInput.value);
  updateRecorderUI();
  keyTestStatus.className = "inline-status ok";
  keyTestStatus.textContent = apiKeyInput.value.trim()
    ? "API 키가 이 기기에 저장되었습니다."
    : "저장된 API 키를 삭제했습니다.";
});

testKeyBtn.addEventListener("click", async () => {
  const key = apiKeyInput.value.trim();
  store.setApiKey(key);
  updateRecorderUI();
  const modelId = store.getEffectiveModelId();

  testKeyBtn.disabled = true;
  testKeyBtn.textContent = "테스트 중...";
  keyTestStatus.classList.add("hidden");

  try {
    const reply = await testGeminiConnection({ apiKey: key, modelId });
    keyTestStatus.className = "inline-status ok";
    keyTestStatus.textContent = `연결 성공 (${modelId}): ${reply}`;
  } catch (err) {
    keyTestStatus.className = "inline-status err";
    keyTestStatus.textContent = err.message;
  } finally {
    testKeyBtn.disabled = false;
    testKeyBtn.textContent = "연결 테스트";
  }
});

modelSelect.addEventListener("change", persistSettingsFromInputs);
customModelInput.addEventListener("input", persistSettingsFromInputs);
languageHintInput.addEventListener("input", persistSettingsFromInputs);
autoCopyToggle.addEventListener("change", persistSettingsFromInputs);

refreshModelsBtn.addEventListener("click", async () => {
  const key = apiKeyInput.value.trim() || store.getApiKey();
  if (!key) {
    showToast("먼저 Gemini API 키를 입력해 주세요");
    return;
  }
  store.setApiKey(key);
  refreshModelsBtn.disabled = true;
  refreshModelsBtn.textContent = "불러오는 중...";
  try {
    const models = await fetchAvailableModels({ apiKey: key });
    renderModelOptions(models);
    showToast(`사용 가능한 모델 ${models.length}개를 불러왔습니다`);
  } catch (err) {
    keyTestStatus.className = "inline-status err";
    keyTestStatus.textContent = err.message;
  } finally {
    refreshModelsBtn.disabled = false;
    refreshModelsBtn.textContent = "사용 가능한 모델 불러오기";
  }
});

// Register Service Worker
if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("./sw.js").catch(() => {});
  });
}

// Initial render
initSettingsUI();
updateModeUI();
renderDictionary();
renderHistory();
