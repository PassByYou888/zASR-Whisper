# zASR-Whisper

> **Z-series open-source navigation**: this project is part of the Z-series open-source ecosystem. Project entry [zpascal.net/capabilities.html?cat=voice](https://zpascal.net/capabilities.html?cat=voice) · Capability and download overview [zpascal.net](https://zpascal.net/) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Feedback [Issues](https://github.com/PassByYou888/zASR-Whisper/issues)

> Chinese version: [README.md](README.md) | English version: [README_en.md](README_en.md)

**Standalone single-backend speech-to-text (ASR) project: Whisper large-v3-turbo through faster-whisper / CTranslate2, wrapped as a LingoFuse service with a Pascal client and CLI demo, a responsive WebUI and mobile web demo, and an audio-file batch transcription demo.**

zASR-Whisper is the Whisper entry in the zASR series. Each ASR backend is published as its own independent repository, and each repository loads one model backend offline from local weights. The naming rule is strict: `zTTS-<backend>` is used only for text-to-speech and `zASR-<backend>` is used only for speech-to-text.

This repository contains only the `whisper-large-v3-turbo` backend in faster-whisper (CTranslate2) format. It does not bundle other ASR engines, and it does not require PyTorch at runtime. The model is loaded from a local directory; model weights are downloaded separately from the ModelScope mirror `PassByYou888/faster-whisper-large-v3-turbo`.

## Highlights

- **Single-model Python service:** `asr_lf_service.py` exposes LingoFuse App `ASR` on endpoint `ipc:asr` and registers one model, `whisper-large-v3-turbo`. The adapter lives in `src/zasr/workers/whisper.py`.
- **Multilingual recognition:** 100 Whisper languages plus `auto` detection (101 entries from `asr.list_languages`), segment timestamps, language confidence, and punctuated output. Automatic language detection works without a language hint.
- **CPU and CUDA support:** CTranslate2 runs on CPU with `int8` by default and on CUDA with `float32` by default. Choose with `device` in `config/service.json`, or override with `ASR_DEVICE=cpu` or `ASR_DEVICE=cuda`. See `docs/DEPENDENCIES.md` for CUDA library requirements.
- **Standalone model downloader:** `scripts/download_models.py` verifies the five required model files and downloads them from ModelScope first, with standard-library HTTPS fallback. Hugging Face is available as an alternate source.
- **Pascal client and CLI demo (1700):** `clients/pascal/` contains the shared ASR client units; `demos/pascal/_1700_ZASR_Whisper_CLI/zasr_demo_cli.lpr` is a one-backend 10-check self-test that builds with FPC 3.2.2 and Lazarus.
- **Responsive WebUI and mobile web demo (1701):** upload an audio clip or use a built-in sample from a desktop or mobile browser. Requests go through the LingoFuse HTTP Bridge (`POST /ASR/asr.transcribe`), then to the resident `ipc:asr` service.
- **Audio-file batch demo (1702):** transcribe one file or a folder of audio files and write `batch_report.json` and `batch_report.md`.
- **Native context and hotwords:** `asr.transcribe` accepts optional `context` (up to 2000 characters, `prompt` alias, mapped to faster-whisper `initial_prompt`) and `hotwords` (up to 500 characters or a string array, mapped to faster-whisper `hotwords`). The response echoes `requested_context`, `requested_context_chars`, and `requested_hotwords`.
- **Beginner-friendly defaults:** the service finds a working control Python automatically when `ASR_SERVICE_PYTHON` is not set, checks every required model file before reporting ready, and exposes clear error codes for unsupported languages, missing audio, and unknown models.

## Verified results in this release

- **Pascal CLI on Windows x64 CPU:** `RESULT: 10/10 PASS`, exit code 0. The English sample (7.18 seconds) was transcribed as "The tribal chieftain called for the boy and presented him with 50 pieces of gold." in 26.70 seconds (RTF 3.718, device `cpu`, compute type `int8`). Evidence: `source-data/demo/_1700_ZASR_Whisper_CLI_result_cpu.json` and `_1700_ZASR_Whisper_CLI_run_cpu.log`.
- **One-shot service self-test on CPU:** `ok: true`; the same 7.18-second sample transcribed in 14.10 seconds (RTF 1.9637). Evidence: `source-data/demo/selftest_cpu_20261223.json`.
- **WebUI through the HTTP Bridge on CPU:** `/api/health` returned `ok: true`; `/api/sample` transcribed `en.mp3` in 14.571 seconds (RTF 2.0293). Evidence: `source-data/demo/webui_cpu_20261223.json` and the screenshots at the end of this README.
- **File-batch demo on CPU:** 3 of 3 English WAV files succeeded; 18.66 seconds of audio took 74.85 seconds of inference (RTF 3.781 to 4.436). Evidence: `source-data/demo/batch_cpu_20261223.json`, `.md`, and `.log`.
- **Model verification:** `scripts/download_models.py --check` reports `ok: true`, 5 of 5 required files present, total 1,621,437,328 bytes.
- **GPU status:** the CUDA code path is implemented and documented, but it was not verified in this release because the validation machine had no NVIDIA GPU. CPU behavior is fully verified.

## CPU and GPU

- **CPU:** works out of the box with the packages in `requirements/model.txt`. The default compute type is `int8`. For the 7.18-second English sample on the validation CPU, steady-state transcription took 14 to 15 seconds (RTF about 2.0); a cold first call in the Pascal CLI run took 26.7 seconds (RTF 3.718). Large-v3-turbo is accurate but heavy on CPU; use short clips for interactive use or run on a GPU for longer audio.
- **GPU:** install a CUDA-enabled CTranslate2 build and make NVIDIA cuBLAS and cuDNN libraries available on `PATH` (CUDA 12 with cuDNN 9 is the combination supported by current faster-whisper releases). Then set `ASR_DEVICE=cuda`, or set `"device": "cuda"` in `config/service.json`. The default CUDA compute type is `float32` for wide GPU compatibility. Override with `ASR_COMPUTE_TYPE=float16` or another CTranslate2 type on hardware that supports it.
- **How to choose:** leave `device` at `auto`. It uses CUDA when `ctranslate2.get_cuda_device_count()` reports at least one visible CUDA device and otherwise uses CPU. If `ASR_DEVICE=cuda` is forced on a machine without CUDA, the worker stops with a clear error instead of silently falling back.

## Python dependencies

The project separates the light control process from the heavy worker environment. The control process and the worker use different Python installations by design.

1. **Control service and tools:** `asr_lf_service.py`, `src/zasr/`, the WebUI proxy, and the file-batch client use only the Python standard library plus the vendored `vendor/lingofuse` Python binding. Python 3.10 or newer is recommended; this release used Python 3.14.7 for the control process. No third-party packages are required for these components.
2. **Worker environment:** `src/zasr/workers/whisper.py` runs in a separate virtual environment at `<data-root>/envs/whisper`. Install `requirements/model.txt`: `faster-whisper>=1.2.0`, `ctranslate2>=4.0.0`, `numpy>=1.24`, `soundfile>=0.12.1`, and `scipy>=1.10.0`. This release used Python 3.12.10, faster-whisper 1.2.1, and CTranslate2 4.9.4. PyTorch is not required.
3. **HTTP Bridge and WebUI server:** the WebUI proxy uses only the standard library. `vendor/lingofuse/bridge.py` needs Flask, and the optional ModelScope SDK download path needs `modelscope`. Install `requirements/service.txt` into the control Python when you want the WebUI or SDK-assisted downloads: `flask>=3.0`, `requests>=2.31.0`, and optional `modelscope>=1.20.0`.

### Install the worker on Windows

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install --upgrade pip
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
```

### Install the worker on Linux or macOS

```bash
export ASR_LAB_ROOT="<path-to-data-root>"
python3 -m venv "$ASR_LAB_ROOT/envs/whisper"
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install --upgrade pip
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install -r requirements/model.txt
```

The service resolves the worker interpreter from `config/service.json` (`${ASR_LAB_ROOT}/envs/whisper/Scripts/python.exe`) and falls back to the Linux path `${ASR_LAB_ROOT}/envs/whisper/bin/python` when the Windows path does not exist. Full dependency notes and troubleshooting are in `docs/DEPENDENCIES.md`.

## Model download and verification

- **Default ModelScope repository:** https://www.modelscope.cn/models/PassByYou888/faster-whisper-large-v3-turbo
- **Alternate Hugging Face repository:** https://huggingface.co/pengzhendong/faster-whisper-large-v3-turbo
- **Upstream model:** OpenAI Whisper large-v3-turbo, converted to faster-whisper format by `pengzhendong/faster-whisper-large-v3-turbo`. Model license: MIT.
- **Required files:** `model.bin` (1,617,884,929 bytes), `config.json` (3,300 bytes), `tokenizer.json` (2,480,645 bytes), `vocabulary.json` (1,068,114 bytes), and `preprocessor_config.json` (340 bytes). Total required size: 1,621,437,328 bytes. Optional files: `configuration.json` and `README.md`.
- **Download location:** `<data-root>/models/faster-whisper-large-v3-turbo/`. Weights are never committed to Git.

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python scripts\download_models.py                 # ModelScope first, HTTPS fallback
python scripts\download_models.py --check         # verify local files only
python scripts\download_models.py --source huggingface
python scripts\download_models.py --target "<model-dir>" --check
```

Expected verification output: `ok: true`, all five required files marked `ok: true`, `total_bytes` equal to 1621437328. The downloader skips complete files, resumes through a `.part` file, and verifies presence plus a minimum size for `model.bin` (1,500,000,000 bytes). It does not verify a cryptographic hash. See `docs/MODELS.md`.

## Quick start (Windows x64)

### 1. Prepare the data root and convert weights

```powershell
cd <repository>
$env:ASR_LAB_ROOT = (Join-Path (Get-Location) 'data')
python scripts\download_models.py --check
```

If the check fails, run `python scripts\download_models.py` without `--check`. The data root holds three subfolders: `envs\whisper` (worker interpreter), `models\faster-whisper-large-v3-turbo` (weights), and `out` (service scratch output).

### 2. Install the worker and bridge dependencies

```powershell
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
python -m pip install -r requirements\service.txt
```

### 3. Run the one-shot self-test

```powershell
$env:ASR_DEVICE = 'cpu'
python -X utf8 asr_lf_service.py --selftest --audio samples\en.mp3 --language en
```

Or use the helper:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_selftest.ps1 -LabRoot $env:ASR_LAB_ROOT -Audio samples\en.mp3 -Language en -Device cpu
```

A successful run prints JSON with `"ok": true` and the transcript. The first call loads the model (about 7 to 10 seconds on a typical CPU), so allow up to 240 seconds on slower machines.

### 4. Start the resident service

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -LabRoot $env:ASR_LAB_ROOT
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -Stop
```

If the LingoFuse native DLLs are not in `deploy\`, run `scripts\fetch_runtime.ps1 -Source "<lingofuse>\Binary"` first. Native DLLs and executables are not stored in Git.

### 5. Build and run the Pascal CLI demo

```powershell
Pascal Make alternative: `pmmake demos\pascal\pmmake.pms --build --mode=Release` generates/corrects the `.lpi` project and builds via lazbuild (Z core units must be on the global FPC path; the executable name follows the `.lpr` base name).

powershell -ExecutionPolicy Bypass -File scripts\build_pascal_demo.ps1 `
  -Fpc "<path-to-fpc.exe>" `
  -ZCoreDir "<path-to-Z.Core.pas-folder>" `
  -LingoFusePascalDir "<path-to-lingofuse-import-folder>"
.\demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe --auto
```

The build copies the four LingoFuse runtime DLLs from `deploy\` beside the executable. `--auto` starts the service, runs ten checks, and stops the service. Add `--keep-service` to leave a resident service running. Use `--transcribe --audio=<path> --language=<code>` for a single custom transcription. Run `--help` or see `docs/DEMOS.md` for all options.

### 6. Run the WebUI and mobile web demo

```powershell
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1
# local: http://127.0.0.1:8092/     phone on the same LAN: http://<host-ip>:8092/
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1 -Stop
```

The script starts three components: `asr_lf_service.py` on `ipc:asr`, the LingoFuse HTTP Bridge on `127.0.0.1:8082`, and the WebUI proxy on port 8092. Opening `/?demo=en` runs the built-in English sample automatically.

### 7. Run the audio-file batch demo

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py --input samples --out-dir out_batch --language auto
```

The batch demo needs the HTTP Bridge at `127.0.0.1:8082` (started by the WebUI script) or a custom `--bridge` URL. It accepts one audio file or a folder and writes a JSON report and a Markdown report.

## Quick start (Linux / macOS)

The Python service, worker, downloader, WebUI proxy, and batch client are portable. Shell helpers are included:

```bash
export ASR_LAB_ROOT="$HOME/asr-lab"
python3 scripts/download_models.py
# Create the worker environment at $ASR_LAB_ROOT/envs/whisper first.
# Copy liblingofuse.so and its dependent libraries into deploy/ first.
bash scripts/run_selftest.sh --audio samples/en.mp3 --language auto
bash scripts/start_service.sh
bash demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh
bash demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh --stop
```

Linux and macOS runtime behavior was not verified in this release. See `PLATFORM_COMPATIBILITY.md` for the exact tested scope.

## Architecture

```mermaid
flowchart LR
  P["Pascal CLI 1700"] -->|"LingoFuse ipc:asr (App ASR)"| S["asr_lf_service.py (Python control process)"]
  W["WebUI 1701 (desktop / mobile browser)"] --> H["serve_web_demo.py :8092"]
  F["File Batch 1702 (transcribe_files.py)"] -->|"POST /ASR/asr.transcribe"| B["LingoFuse HTTP Bridge :8082"]
  H -->|"POST /ASR/asr.transcribe"| B
  B --> S
  S --> C["worker whisper.py (envs/whisper + faster-whisper + CTranslate2, CPU int8 default / CUDA float32)"]
  C --> D["models/faster-whisper-large-v3-turbo (model.bin, config.json, tokenizer.json, vocabulary.json, preprocessor_config.json)"]
  C --> O["UTF-8 JSON transcript, language, confidence, segments, timing, RTF"]
```

## Repository layout

- `asr_lf_service.py`: service entry point (`--info`, `--models`, `--selftest --audio`, resident service).
- `src/zasr/`: service config, protocol, worker manager, LingoFuse transport, and the single worker `workers/whisper.py`.
- `config/service.json`: service config for `whisper-large-v3-turbo`; `device` is `auto`, `compute_type` is `auto`, `beam_size` is 5, and the language list contains 100 Whisper languages plus `auto`.
- `download_models.py`, `scripts/download_models.py`: model downloader and verifier.
- `requirements/model.txt`: worker dependencies. `requirements/service.txt`: HTTP Bridge and optional downloader helpers.
- `vendor/lingofuse/`: vendored LingoFuse Python binding and HTTP Bridge (MIT).
- `clients/pascal/`: Pascal client units (`ASR.Types.pas`, `ASR.Json.pas`, `ASR.Protocol.pas`, `ASR.Client.pas`, `ASR.Service.Manager.pas`, plus LingoFuse bindings).
- `demos/pascal/_1700_ZASR_Whisper_CLI/`: Pascal CLI demo source; build output goes to `demos/pascal/Binary/` and is ignored by Git.
- `demos/web/_1701_ZASR_Whisper_WebUI/`: responsive WebUI and mobile web demo (`index.html`, `serve_web_demo.py`, Windows and Unix launch scripts).
- `demos/file_batch/_1702_ZASR_Whisper_FileReader/`: audio-file batch transcription demo (`transcribe_files.py`).
- `demos/screenshots/`: real-run JPG screenshots embedded at the end of this README.
- `samples/`: built-in English (`en.mp3`) and Chinese (`zh.mp3`) audio samples.
- `source-data/demo/`: sanitized real-run evidence for CPU checks, WebUI, batch reports, and model verification.
- `scripts/`: model download, runtime fetch, service start, self-test, Pascal build, and Unix shell helpers.
- `docs/`: dependency, model, demo, build/run, and API documentation.
- `LICENSES/`, `THIRD_PARTY_NOTICES.md`, `LICENSE`: licenses and third-party notices.

## Service behavior and limits

- **LingoFuse API:** `asr.info`, `asr.health`, `asr.list_models`, `asr.list_languages`, `asr.transcribe`, `asr.ping`, `asr.bye`, and `asr.shutdown`. Full request and response fields are in `docs/API.md`.
- **Accepted audio:** WAV, MP3, FLAC, and OGG are decoded locally by `soundfile`; `scipy` resamples to 16 kHz mono. An optional `torchaudio` installation can decode some additional formats. AAC, M4A, WMA, and WebM are accepted by the control service's extension check but are not guaranteed to decode unless a suitable backend is installed. WAV at 16 kHz mono is the safest input.
- **Audio size:** the service accepts files up to 256 MB; the WebUI upload proxy accepts up to 128 MB.
- **Long audio:** faster-whisper processes long recordings automatically in 30-second windows, but CPU transcription time grows linearly. Use a GPU or split long recordings into shorter files for interactive demos.
- **ITN flag:** `use_itn` is accepted for API compatibility with other zASR backends. Whisper writes punctuated text directly, so the flag does not change decoding; it is echoed in the response.
- **Context and hotwords pass-through:** `context` (or `prompt`) becomes `initial_prompt`; `hotwords` becomes `hotwords`. Both are optional and empty by default.
- **Emotion and event fields:** returned as empty strings because Whisper does not produce emotion or audio-event tags. The WebUI shows compute type and language confidence instead.
- **Network:** transcription is fully offline after weights are installed. The downloader and WebUI server use localhost only unless the user opens the WebUI to the LAN for a phone demo.

## Documentation

- `docs/DEPENDENCIES.md`: Python versions, package lists, CPU and CUDA setup, and troubleshooting.
- `docs/MODELS.md`: model repository, files, sizes, download, verification, and license.
- `docs/DEMOS.md`: startup and verification for demos 1700, 1701, and 1702.
- `docs/BUILD_AND_RUN.md`: building from scratch, starting the service, and compiling the Pascal demo.
- `docs/API.md`: LingoFuse API, error codes, and HTTP Bridge/WebUI routes.
- `PLATFORM_COMPATIBILITY.md`: verified platform and compiler scope.
- `demos/pascal/LEDGER.md`: demo numbering and ownership ledger.

## License

- Original code and documentation in this repository: Apache-2.0, see `LICENSE`.
- Third-party source, model weights, and dependency licenses: see `THIRD_PARTY_NOTICES.md` and `LICENSES/`.
- Model weights: MIT; faster-whisper: MIT; OpenAI Whisper: MIT; CTranslate2: MIT; LingoFuse: MIT; Flask: BSD-3-Clause.

## Demo screenshots

### 1700 · Pascal CLI (`10/10 PASS`, CPU)

![Pascal CLI 10/10 PASS](demos/screenshots/1700_pascal_cli.jpg)

### 1701 · WebUI desktop (LingoFuse HTTP Bridge -> ipc:asr)

![WebUI desktop](demos/screenshots/1701_webui_desktop.jpg)

### 1701 · WebUI narrow / mobile layout

![WebUI mobile](demos/screenshots/1701_webui_mobile.jpg)

### 1702 · Audio-file batch transcription demo

![File batch demo](demos/screenshots/1702_file_batch.jpg)

## Licensing and legal risk self-assessment checklist

> This checklist is an engineering self-assessment. It is not legal advice and does not warrant clean title; read the root `LICENSE`, `THIRD_PARTY_NOTICES.md` and `LICENSES/` before use or distribution.

- **Root license**: Apache-2.0 (see the root `LICENSE`); third-party components retain their own licenses.
- **Source redistribution**: keep the root `LICENSE`, copyright notices, source-file headers and third-party license notices; when modifying third-party files, keep the original notices and state the changes.
- **Binary and model distribution**: ship this repository's license and third-party notices with the package; if Release assets contain third-party libraries or models, attach their full license texts and attribution as required upstream.
- **Commercial / closed-source distribution**: check the attribution, source-code availability, patent and redistribution obligations of the root license and every third-party license.
- **Patents and standards**: where codecs, algorithms, models or industry standards are involved, the repository license grants no patent license; perform your own FTO / patent assessment before commercial distribution.
- **No warranty**: the software is provided "as is", without warranties of merchantability, fitness for a particular purpose or non-infringement; use at your own risk.
- **Conclusion**: if you cannot accept any residual risk above, replace the relevant components, obtain a license, or stop using or distributing the project.

<!-- ZMODELS:START -->
## Available Models (ModelScope PassByYou888)

The local models used by this project are hosted by [PassByYou888](https://www.modelscope.cn/organization/PassByYou888) on ModelScope (15 applicable models). See [MODELS.md](MODELS.md) for each model's role in this project, upstream origin, license and download command. Web archive: [zpascal.net/models.html](https://zpascal.net/models.html).

Applicable models: `campplus-3dspeaker-16k`, `frcrn-ans-cirm-16k`, `emotion2vec-plus-large`, `zipformer-audio-tagging`, `dolphin-cn-dialect-base`, `dolphin-small`, `tele-speech-asr1.0-base`, `seaco-paraformer-large`, `belle-whisper-large-v3-turbo-zh-ct2`, `glm-asr-nano-2512`, `dolphin-cn-dialect-small`, `chinese-wav2vec2-base`, `speech-eres2netv2-sv-zh-cn-16k`, `speech-campplus-speaker-diarization-common`, `tele-speech-asr1.0-large-kespeech`
<!-- ZMODELS:END -->
