# API Reference

zASR-Whisper exposes a LingoFuse service on App `ASR` and endpoint `ipc:asr`. The Pascal CLI talks to the service directly through LingoFuse. The WebUI and the file-batch demo talk to the same service through the LingoFuse HTTP Bridge.

## Wire format

Requests and responses are UTF-8 JSON. The protocol version is 1.

Request envelope:

```json
{"v": 1, "seq": 7, "data": {"model": "whisper-large-v3-turbo", "audio_path": "samples/en.mp3", "language": "en", "use_itn": true}}
```

Success envelope:

```json
{"ok": true, "v": 1, "api": "asr.transcribe", "data": {}, "meta": {"elapsed_ms": 14100.2, "uid": "", "ts": 1797940000, "api": "asr.transcribe"}}
```

Error envelope:

```json
{"ok": false, "v": 1, "api": "asr.transcribe", "error": {"code": "AUDIO_NOT_FOUND", "message": "audio file does not exist: missing.wav"}, "meta": {}}
```

The three fields in `meta` are elapsed milliseconds for this call, caller uid when available, and a Unix timestamp. `data` is omitted or empty on errors. The service also accepts a bare JSON object as `data` when no envelope is used.

## API methods

### `asr.info`

Returns a `TASRServiceInfo`-shaped object describing the service.

Important fields:

- `name`: `zASR-Whisper`
- `version`: `1.0.0`
- `app`: `ASR`
- `endpoint`: `ipc:asr`
- `default_model`: `whisper-large-v3-turbo`
- `models_total`, `models_ready`, `transcribe_count`, `fail_count`
- `models`: per-model status list

Example:

```json
{"ok": true, "v": 1, "api": "asr.info", "data": {"name": "zASR-Whisper", "version": "1.0.0", "app": "ASR", "endpoint": "ipc:asr", "default_model": "whisper-large-v3-turbo", "models_total": 1, "models_ready": 0, "transcribe_count": 0, "fail_count": 0, "models": []}}
```

### `asr.health`

Returns a compact status object with `ok`, `name`, `app`, `endpoint`, `default_model`, `models_total`, `models_ready`, `transcribe_count`, and `fail_count`.

### `asr.list_models`

Returns `{"models": [status...], "default": "whisper-large-v3-turbo"}`. Each model status includes `id`, `title`, `status` (`stopped`, `starting`, `ready`, `error`), `enabled`, `model_dir`, `missing_files`, `python_ok`, and `model_ok`. The service lists one model.

### `asr.list_languages`

Optional parameter: `model` (defaults to `whisper-large-v3-turbo`; aliases are accepted).

Returns `{"model": "whisper-large-v3-turbo", "languages": [...], "default": "auto"}`. The list has 101 entries: `auto` plus 100 Whisper language codes. `zh`, `en`, `yue`, `ja`, `ko`, `fr`, `de`, `es`, `ru`, and `ar` are among them.

### `asr.transcribe`

Parameters:

- `audio_path` (required): absolute or relative path to a local audio file. Relative paths resolve against the service working directory. `input` is accepted as an alias.
- `language` (optional, default `auto`): `auto` for language detection, or one of the 100 supported codes.
- `use_itn` (optional, default `true`): accepted for compatibility with other zASR backends. Whisper writes punctuated text directly, so the flag does not change decoding and is echoed in the response as `itn` and `requested_itn`.
- `context` (optional, default empty): up to 2000 characters of in-context text passed to faster-whisper as `initial_prompt`. `prompt` is accepted as an alias.
- `hotwords` (optional, default empty): up to 500 characters of hotwords passed to faster-whisper as `hotwords`. A JSON array of strings is also accepted; items are joined with the Chinese enumeration comma.
- `model` (optional, default `whisper-large-v3-turbo`): model id or alias. `engine` is accepted as an alias for `model`.

Response `data` fields:

- `text`, `raw_text`: recognized text. Both contain the same UTF-8 string for this backend.
- `language`: detected language code, or the requested code when detection is skipped.
- `requested_language`: the value sent by the caller, normalized to `auto` or a language code.
- `language_probability`: detection confidence from 0.0 to 1.0 (for example `1.0` for `en.mp3`).
- `emotion`, `event`: empty strings; Whisper does not emit emotion or audio-event tags.
- `itn`, `requested_itn`: echoed `use_itn` values.
- `requested_context`: boolean, `true` when a non-empty `context` or `hotwords` reached the service.
- `requested_context_chars`: length of the normalized `context` string after trimming and truncation.
- `requested_hotwords`: boolean, `true` when non-empty `hotwords` reached the service.
- `tags`: empty array.
- `segments`: array of `{start, end, text}` objects in seconds.
- `duration_s`: audio duration in seconds.
- `sample_rate`: source sample rate in Hz.
- `channels`: source channel count.
- `elapsed_s`: decode plus inference time in seconds (model load is excluded from the warm call; the first call includes worker startup before inference timing).
- `rtf`: real-time factor, `elapsed_s / duration_s`.
- `device`: `cpu` or `cuda`.
- `compute_type`: CTranslate2 compute type, for example `int8` on CPU or `float32` on CUDA.
- `audio_path`, `audio_bytes`, `audio_format`.
- `model`, `model_id`: `whisper-large-v3-turbo`.
- `wall_ms`: end-to-end time measured by the service, including worker scheduling.

Example response data from `samples/en.mp3`:

```json
{
  "text": "The tribal chieftain called for the boy and presented him with 50 pieces of gold.",
  "raw_text": "The tribal chieftain called for the boy and presented him with 50 pieces of gold.",
  "language": "en",
  "requested_language": "en",
  "language_probability": 1.0,
  "emotion": "",
  "event": "",
  "itn": true,
  "tags": [],
  "segments": [{"start": 0.0, "end": 7.0, "text": "The tribal chieftain called for the boy and presented him with 50 pieces of gold."}],
  "duration_s": 7.18,
  "sample_rate": 48000,
  "channels": 1,
  "elapsed_s": 14.1,
  "rtf": 1.9637,
  "device": "cpu",
  "compute_type": "int8",
  "audio_bytes": 57441,
  "audio_format": "mp3",
  "model": "whisper-large-v3-turbo",
  "model_id": "whisper-large-v3-turbo",
  "requested_itn": true,
  "wall_ms": 20534.7
}
```

Notes:

- `audio_path` is an absolute local path in the raw JSON response. The WebUI adds `audio_name` and uses the basename in its display; sanitized evidence replaces the path with `samples/en.mp3`.
- The service checks extension, existence, non-empty size, and the 256 MB limit before starting a worker.
- Allowed extensions: `.wav`, `.mp3`, `.flac`, `.m4a`, `.ogg`, `.opus`, `.aac`, `.wma`, `.webm`. Decoding support is documented in `docs/DEPENDENCIES.md`; WAV, MP3, FLAC, and OGG are the tested local formats.

### `asr.ping`

Returns `{"pong": true, "uptime_s": <seconds>}`. Used by health checks.

### `asr.bye`

Releases the caller. The service tracks connected callers and can stay resident after a client disconnects.

### `asr.shutdown`

Stops the service and its worker process. Optional `reason` is recorded in the service log.

## Error codes

- `BAD_REQUEST`: invalid request JSON or parameter type.
- `UNKNOWN_API`: API name is not registered.
- `UNKNOWN_MODEL`: model id or alias is unknown. The message lists known ids.
- `MODEL_DISABLED`: model is disabled in `config/service.json`.
- `MODEL_NOT_READY`: worker has not finished loading the model.
- `MODEL_MISSING`: model directory or required files are missing.
- `MODEL_INCOMPLETE`: one or more required model files are absent or too small.
- `MODEL_LOAD_FAILED`: faster-whisper could not load the weights, including out-of-memory.
- `AUDIO_REQUIRED`: `audio_path` was not provided.
- `AUDIO_NOT_FOUND`: file does not exist.
- `AUDIO_EMPTY`: file size is zero.
- `AUDIO_TOO_LARGE`: file exceeds the 256 MB service limit.
- `AUDIO_UNSUPPORTED`: extension is not in the allowed list.
- `LANGUAGE_UNSUPPORTED`: language code is not in the model's 101-entry list.
- `INFERENCE_FAILED`: decoding or model inference failed.
- `INTERNAL`: unexpected service error.

Every error response uses `{"ok": false, "error": {"code": "...", "message": "..."}}` and keeps the same `v`, `api`, and `meta` fields as success responses.

## LingoFuse HTTP Bridge

`vendor/lingofuse/bridge.py` listens on `http://127.0.0.1:8082` by default. It maps HTTP POST requests to LingoFuse methods by path:

```text
POST http://127.0.0.1:8082/ASR/asr.transcribe
Content-Type: application/json

{"audio_path": "...", "language": "auto", "use_itn": true, "model": "whisper-large-v3-turbo", "context": "optional domain terms or reference text", "hotwords": "optional hotwords"}
```

The bridge accepts a JSON `data` object in the POST body, forwards it to App `ASR` on `ipc:asr`, and returns the service JSON envelope. A successful call returns HTTP 200 with `"ok": true`; model, audio, or inference errors are returned in a JSON error envelope. The WebUI and file-batch demo both use this route.

## WebUI routes

`serve_web_demo.py` listens on port 8092 and provides:

- `GET /` or `GET /index.html`: serves the responsive single-page WebUI. Query parameter `?demo=en` or `?demo=zh` runs a built-in sample automatically.
- `GET /api/health`: calls the bridge `asr.ping` and returns `ok`, bridge URL, HTTP status, bridge response, and upload output directory.
- `POST /api/sample`: JSON body `{"name": "en.mp3" | "zh.mp3", "language": "auto", "use_itn": true, "model": "whisper-large-v3-turbo"}`. Transcribes a bundled sample and returns `{"ok": true, "data": {...}}` with `audio_name` added.
- `POST /api/transcribe`: raw audio bytes in the request body, optional query parameters `language`, `use_itn`, `model`, and header `X-Filename`. Limited to 128 MB. Saves to `<out_dir>/uploads` with a sanitized timestamped name and forwards the absolute path to the service.

The WebUI server binds to `0.0.0.0` by default so a phone on the same network can connect; pass `--host 127.0.0.1` to restrict access to the local machine. It uses only the Python standard library. Uploaded audio stays on the local machine.

## Pascal client

`clients/pascal/` exposes the typed client used by the CLI demo:

- `ASR.Types.pas`: records for service info, model list, language list, and transcripts.
- `ASR.Protocol.pas`: JSON envelope and error parsing.
- `ASR.Client.pas`: LingoFuse client calls for all eight APIs.
- `ASR.Service.Manager.pas`: starts and stops the Python service, finds the service script and control Python, and waits for readiness.
- `ASR.Json.pas`: small JSON helpers.
- LingoFuse binding units: `lingofuse_import.pas` and `lingofuse_helper.pas`.

The CLI calls `ASRClient.Info`, `ListModels`, `ListLanguages`, `Transcribe`, and the manager's `StartService` and `StopService`. See `docs/BUILD_AND_RUN.md` for compiler flags.