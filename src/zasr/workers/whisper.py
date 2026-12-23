# -*- coding: utf-8 -*-
"""faster-whisper large-v3-turbo adapter (Whisper via faster-whisper / CTranslate2).

The worker owns one loaded ``faster_whisper.WhisperModel`` instance and serves
``transcribe`` commands one at a time.  Everything runs offline from the local
model directory: ``model.bin``, ``config.json``, ``tokenizer.json``,
``vocabulary.json`` and ``preprocessor_config.json`` are read from
``spec["model_dir"]``.

Audio is decoded locally with ``soundfile`` and resampled to 16 kHz mono with
``scipy.signal.resample_poly`` before being passed to faster-whisper.  This
avoids a runtime dependency on PyAV and works with WAV, MP3, FLAC and OGG files.

Upstream code: https://github.com/SYSTRAN/faster-whisper
Model family:  OpenAI Whisper large-v3-turbo, packaged in faster-whisper format.
"""

from __future__ import annotations

import math
import os
import time
import wave

_state = {}


def _audio_meta(path: str):
    """Return (duration_s, sample_rate, channels) using local decoders."""
    try:
        import soundfile as sf  # noqa: WPS433

        info = sf.info(path)
        return float(info.duration), int(info.samplerate), int(info.channels or 1)
    except Exception:  # noqa: BLE001
        pass
    try:
        with wave.open(path, "rb") as wf:
            frames = wf.getnframes()
            rate = wf.getframerate() or 1
            return frames / float(rate), int(rate), int(wf.getnchannels())
    except Exception:  # noqa: BLE001
        pass
    return 0.0, 0, 0


def _decode_audio(path: str):
    """Decode an audio file to a contiguous 16 kHz mono float32 numpy array."""
    import numpy as np  # noqa: WPS433

    last_error = None
    data = None
    sr = 0
    try:
        import soundfile as sf  # noqa: WPS433

        data, sr = sf.read(path, dtype="float32", always_2d=False)
    except Exception as exc:  # noqa: BLE001
        last_error = exc

    if data is None:
        try:
            import torchaudio  # noqa: WPS433

            waveform, sr = torchaudio.load(path)
            if waveform.ndim == 2:
                waveform = waveform.mean(dim=0)
            data = waveform.detach().cpu().numpy().astype(np.float32)
        except Exception as exc:  # noqa: BLE001
            last_error = exc

    if data is None:
        raise RuntimeError(
            "cannot decode audio file %s: %s" % (path, last_error)
        )

    data = np.asarray(data, dtype=np.float32)
    if data.ndim > 1:
        data = data.mean(axis=1)
    sr = int(sr or 0)
    if sr <= 0:
        raise RuntimeError("audio sample rate is unknown: %s" % path)

    target_sr = 16000
    if sr != target_sr:
        from scipy.signal import resample_poly  # noqa: WPS433

        g = math.gcd(target_sr, sr)
        data = resample_poly(data, target_sr // g, sr // g).astype(np.float32)
    return np.ascontiguousarray(data, dtype=np.float32), sr


def _resolve_device(requested: str):
    import ctranslate2  # noqa: WPS433

    requested = (requested or "auto").strip().lower()
    cuda_count = int(ctranslate2.get_cuda_device_count())
    if requested == "auto":
        return ("cuda" if cuda_count > 0 else "cpu"), cuda_count
    if requested.startswith("cuda") and cuda_count <= 0:
        raise RuntimeError(
            "CUDA device requested but ctranslate2.get_cuda_device_count() is 0; "
            "install a CUDA-enabled ctranslate2 build and CUDA/cuDNN libraries, or use ASR_DEVICE=cpu"
        )
    return requested, cuda_count


def _resolve_compute_type(device: str, spec):
    env_value = (os.environ.get("ASR_COMPUTE_TYPE") or "").strip()
    if env_value:
        return env_value
    spec_value = str(spec.get("compute_type") or "").strip().lower()
    if spec_value and spec_value != "auto":
        return spec_value
    if device.startswith("cuda"):
        return "float32"
    return "int8"


def init(spec, cfg):
    model_dir = spec.get("model_dir") or ""
    if not model_dir or not os.path.isdir(model_dir):
        raise FileNotFoundError("faster-whisper large-v3-turbo model directory not found: %s" % model_dir)

    from faster_whisper import WhisperModel  # noqa: WPS433
    import ctranslate2  # noqa: WPS433

    requested = os.environ.get("ASR_DEVICE") or spec.get("device") or "auto"
    device, cuda_count = _resolve_device(requested)
    compute_type = _resolve_compute_type(device, spec)

    cpu_threads = int(os.environ.get("ASR_CPU_THREADS") or spec.get("cpu_threads") or 0)
    if device.startswith("cuda") and cpu_threads <= 0:
        cpu_threads = 4

    t0 = time.time()
    model = WhisperModel(
        model_dir,
        device=device,
        compute_type=compute_type,
        cpu_threads=cpu_threads,
    )
    load_s = round(time.time() - t0, 3)

    try:
        import sys as _sys

        runtime_python = _sys.version.split()[0]
    except Exception:  # noqa: BLE001
        runtime_python = "unknown"
    try:
        import faster_whisper as _fw

        fw_version = getattr(_fw, "__version__", "unknown")
    except Exception:  # noqa: BLE001
        fw_version = "unknown"

    languages = spec.get("languages") or []
    if not isinstance(languages, list) or not languages:
        languages = ["auto", "zh", "en", "ja", "ko"]

    _state.update(
        {
            "model": model,
            "model_dir": os.path.abspath(model_dir),
            "device": device,
            "compute_type": compute_type,
            "model_id": "whisper-large-v3-turbo",
            "languages": list(languages),
            "beam_size": int(spec.get("beam_size") or 5),
            "cpu_threads": cpu_threads,
        }
    )
    cuda_name = ""
    if device.startswith("cuda"):
        try:
            import torch  # noqa: WPS433

            if torch.cuda.is_available():
                cuda_name = torch.cuda.get_device_name(0)
        except Exception:  # noqa: BLE001
            cuda_name = ""
    return {
        "model_id": "whisper-large-v3-turbo",
        "backend": "faster_whisper.WhisperModel",
        "upstream_model": "openai/whisper-large-v3-turbo (faster-whisper format)",
        "runtime": "faster-whisper %s / CTranslate2 %s" % (fw_version, getattr(ctranslate2, "__version__", "?")),
        "runtime_python": runtime_python,
        "device": device,
        "compute_type": compute_type,
        "cuda_device": cuda_name,
        "cuda_device_count": cuda_count,
        "cpu_threads": cpu_threads,
        "languages": list(languages),
        "features": ["multilingual-asr", "language-id", "segment-timestamps", "translation-free"],
        "load_s": load_s,
        "notes": "Offline local weights; 16 kHz mono audio recommended; CPU uses int8 by default, CUDA uses float32.",
    }


def info():
    return {
        "model_id": _state.get("model_id", "whisper-large-v3-turbo"),
        "device": _state.get("device", "unknown"),
        "compute_type": _state.get("compute_type", "unknown"),
        "languages": list(_state.get("languages") or []),
    }


def transcribe(q):
    model = _state.get("model")
    if model is None:
        raise RuntimeError("faster-whisper large-v3-turbo model is not initialised")
    audio_path = os.path.abspath(str(q.get("audio_path") or ""))
    if not os.path.isfile(audio_path):
        raise FileNotFoundError("audio file not found: %s" % audio_path)

    language = str(q.get("language") or "auto").strip().lower()
    if language in ("", "detect", "auto-detect"):
        language = "auto"
    allowed = _state.get("languages") or []
    if allowed and language not in allowed:
        raise ValueError("language %r is not supported (choose from: %s)" % (language, ", ".join(allowed)))
    use_itn = bool(q.get("use_itn", True))
    context = str(q.get("context") or "").strip()[:2000] or None
    hotwords = str(q.get("hotwords") or "").strip()[:500] or None

    duration_s, src_sr, channels = _audio_meta(audio_path)
    t0 = time.perf_counter()
    audio_16k, decoded_sr = _decode_audio(audio_path)
    if duration_s <= 0.0:
        duration_s = len(audio_16k) / 16000.0
    segments_iter, info = model.transcribe(
        audio_16k,
        language=None if language == "auto" else language,
        task="transcribe",
        beam_size=int(_state.get("beam_size") or 5),
        vad_filter=False,
        condition_on_previous_text=False,
        initial_prompt=context,
        hotwords=hotwords,
    )
    segments = []
    parts = []
    for seg in segments_iter:
        seg_text = str(getattr(seg, "text", "") or "")
        parts.append(seg_text)
        segments.append(
            {
                "start": round(float(getattr(seg, "start", 0.0)), 3),
                "end": round(float(getattr(seg, "end", 0.0)), 3),
                "text": seg_text.strip(),
            }
        )
    elapsed_s = time.perf_counter() - t0
    raw = "".join(parts).strip()
    detected = str(getattr(info, "language", "") or "").lower()
    probability = float(getattr(info, "language_probability", 0.0) or 0.0)
    rtf = elapsed_s / duration_s if duration_s > 0 else 0.0
    return {
        "text": raw,
        "raw_text": raw,
        "language": detected or (language if language != "auto" else ""),
        "requested_language": language,
        "language_probability": round(probability, 4),
        "emotion": "",
        "event": "",
        "itn": use_itn,
        "tags": [],
        "segments": segments,
        "duration_s": round(duration_s, 3),
        "sample_rate": int(src_sr or decoded_sr or 16000),
        "channels": int(channels or 1),
        "elapsed_s": round(elapsed_s, 3),
        "rtf": round(rtf, 4),
        "device": _state.get("device", "unknown"),
        "compute_type": _state.get("compute_type", "unknown"),
        "audio_path": audio_path,
        "audio_bytes": os.path.getsize(audio_path),
    }