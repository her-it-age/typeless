/**
 * iOS Safari & Chrome compatible audio recorder using MediaRecorder + Web Audio Analyser.
 * Automatically picks audio/mp4 (AAC) on iOS Safari and audio/webm (Opus) on Chromium/Firefox.
 */

const PREFERRED_MIME_TYPES = [
  "audio/mp4",
  "audio/webm;codecs=opus",
  "audio/webm",
  "audio/ogg;codecs=opus"
];

function pickSupportedMimeType() {
  if (typeof MediaRecorder === "undefined") {
    return "";
  }
  for (const type of PREFERRED_MIME_TYPES) {
    if (typeof MediaRecorder.isTypeSupported === "function" && MediaRecorder.isTypeSupported(type)) {
      return type;
    }
  }
  return "";
}

function normalizeMimeType(rawType) {
  if (!rawType) return "audio/mp4";
  const base = rawType.split(";")[0].trim().toLowerCase();
  if (base === "audio/x-m4a" || base === "audio/m4a") return "audio/mp4";
  return base || "audio/mp4";
}

function blobToBase64(blob) {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onerror = () => reject(new Error("녹음 데이터를 읽는 데 실패했습니다."));
    reader.onloadend = () => {
      const result = String(reader.result || "");
      const commaIndex = result.indexOf(",");
      resolve(commaIndex >= 0 ? result.slice(commaIndex + 1) : result);
    };
    reader.readAsDataURL(blob);
  });
}

export class VoiceRecorder {
  constructor({ onLevel } = {}) {
    this.onLevel = onLevel;
    this.stream = null;
    this.mediaRecorder = null;
    this.chunks = [];
    this.startedAt = 0;
    this.mimeType = "";
    this.audioContext = null;
    this.analyser = null;
    this.rafId = null;
    this.isRecording = false;
  }

  async start() {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) {
      throw new Error("이 브라우저에서는 마이크 녹음을 지원하지 않습니다. iOS Safari(HTTPS)에서 열어 주세요.");
    }
    if (typeof MediaRecorder === "undefined") {
      throw new Error("이 브라우저는 오디오 녹음(MediaRecorder)을 지원하지 않습니다. iOS를 최신 버전으로 업데이트해 주세요.");
    }

    try {
      this.stream = await navigator.mediaDevices.getUserMedia({
        audio: {
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true
        }
      });
    } catch (err) {
      if (err && (err.name === "NotAllowedError" || err.name === "PermissionDeniedError")) {
        throw new Error("마이크 권한이 거부되었습니다. Safari 주소창 설정 또는 iOS 설정 > Safari > 마이크에서 허용해 주세요.");
      }
      throw new Error(`마이크를 시작할 수 없습니다: ${err?.message || "알 수 없는 오류"}`);
    }

    const chosenType = pickSupportedMimeType();
    const options = chosenType ? { mimeType: chosenType } : undefined;
    this.mediaRecorder = options
      ? new MediaRecorder(this.stream, options)
      : new MediaRecorder(this.stream);

    this.mimeType = this.mediaRecorder.mimeType || chosenType || "audio/mp4";
    this.chunks = [];

    this.mediaRecorder.ondataavailable = (event) => {
      if (event.data && event.data.size > 0) {
        this.chunks.push(event.data);
      }
    };

    this.setupLevelMeter();
    this.startedAt = Date.now();
    this.isRecording = true;
    this.mediaRecorder.start(250);
  }

  async stop() {
    if (!this.mediaRecorder || !this.isRecording) {
      return null;
    }

    const durationSec = (Date.now() - this.startedAt) / 1000;
    this.isRecording = false;

    const blob = await new Promise((resolve, reject) => {
      const recorder = this.mediaRecorder;
      recorder.onerror = (e) => reject(new Error(e?.error?.message || "녹음 종료 중 오류가 발생했습니다."));
      recorder.onstop = () => {
        const finalType = recorder.mimeType || this.mimeType || "audio/mp4";
        resolve(new Blob(this.chunks, { type: finalType }));
      };
      try {
        recorder.stop();
      } catch (err) {
        reject(err);
      }
    });

    this.cleanup();

    if (durationSec < 0.35 || !blob || blob.size < 256) {
      throw new Error("녹음이 너무 짧습니다. 0.5초 이상 말씀해 주세요.");
    }

    const base64 = await blobToBase64(blob);
    return {
      base64,
      mimeType: normalizeMimeType(blob.type || this.mimeType),
      durationSec
    };
  }

  cancel() {
    this.isRecording = false;
    if (this.mediaRecorder && this.mediaRecorder.state !== "inactive") {
      try {
        this.mediaRecorder.onstop = null;
        this.mediaRecorder.stop();
      } catch {
        // ignore
      }
    }
    this.cleanup();
  }

  setupLevelMeter() {
    if (!this.onLevel || !this.stream) return;
    try {
      const AudioCtx = window.AudioContext || window.webkitAudioContext;
      if (!AudioCtx) return;
      this.audioContext = new AudioCtx();
      const source = this.audioContext.createMediaStreamSource(this.stream);
      this.analyser = this.audioContext.createAnalyser();
      this.analyser.fftSize = 256;
      source.connect(this.analyser);

      const dataArray = new Uint8Array(this.analyser.fftSize);
      const tick = () => {
        if (!this.isRecording || !this.analyser) return;
        this.analyser.getByteTimeDomainData(dataArray);
        let sum = 0;
        for (let i = 0; i < dataArray.length; i += 1) {
          const v = (dataArray[i] - 128) / 128;
          sum += v * v;
        }
        const rms = Math.sqrt(sum / dataArray.length);
        const normalized = Math.min(Math.max(rms * 4.5, 0), 1);
        this.onLevel(normalized);
        this.rafId = requestAnimationFrame(tick);
      };
      this.rafId = requestAnimationFrame(tick);
    } catch {
      // Non-fatal: recording works even without waveform meter
    }
  }

  cleanup() {
    if (this.rafId) {
      cancelAnimationFrame(this.rafId);
      this.rafId = null;
    }
    if (this.onLevel) {
      this.onLevel(0);
    }
    if (this.audioContext) {
      this.audioContext.close().catch(() => {});
      this.audioContext = null;
      this.analyser = null;
    }
    if (this.stream) {
      this.stream.getTracks().forEach((track) => track.stop());
      this.stream = null;
    }
    this.mediaRecorder = null;
    this.chunks = [];
  }
}
