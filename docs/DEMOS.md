# Demos

zASR-Whisper ships three demos. They all call the same resident LingoFuse service and the same single model, `whisper-large-v3-turbo`.

- **1700:** Pascal CLI self-test and single-file transcription.
- **1701:** responsive WebUI and mobile web demo through the LingoFuse HTTP Bridge.
- **1702:** audio-file batch transcription through the LingoFuse HTTP Bridge.

All four screenshots at the end of the README come from real local runs on CPU, not mockups. The demo sources use unique four-digit prefixes and the naming ledger is in `demos/pascal/LEDGER.md`.

## Shared preparation

Before any demo:

1. Set `ASR_LAB_ROOT` to the data root containing `envs/whisper`, `models/faster-whisper-large-v3-turbo`, and `out`.
2. Install the worker packages into `envs/whisper` from `requirements/model.txt`.
3. Download and verify the model with `python scripts/download_models.py --check`.
4. Put the four LingoFuse native runtime DLLs in `deploy/` (Windows) or the equivalent shared libraries where LingoFuse expects them (Linux/macOS).
5. Install `flask` from `requirements/service.txt` into the control Python if you will run the WebUI or the file-batch demo.

The service chooses a control Python that can import `lingofuse`. If `ASR_SERVICE_PYTHON` is set, that interpreter is used first. Otherwise the Pascal service manager scans the project virtual environment and working Python installations, tests `import lingofuse`, and picks the first working interpreter. For the source-tree demos, passing `ASR_SERVICE_PYTHON` explicitly is still the clearest option.

## 1700 · Pascal CLI

Source: `demos/pascal/_1700_ZASR_Whisper_CLI/zasr_demo_cli.lpr`.

The executable is built with FPC 3.2.2 in Delphi mode:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build_pascal_demo.ps1 `
  -Fpc "<path-to-fpc.exe>" `
  -ZCoreDir "<path-to-Z.Core.pas-folder>" `
  -LingoFusePascalDir "<path-to-lingofuse-import-folder>"
```

Build output:

- `demos/pascal/Binary/_1700_ZASR_Whisper_CLI.exe`
- the four LingoFuse native DLLs copied from `deploy/`

Run the ten-check self-test:

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
$env:ASR_SERVICE_PYTHON = "<path-to-python-with-lingofuse>"
$env:ASR_DEVICE = "cpu"
.\demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe --auto
```

The ten checks are:

1. `service_ready`
2. `client_connect`
3. `info`
4. `list_models`
5. `list_languages`
6. `transcribe_whisper`
7. `error_unknown_model`
8. `error_missing_audio`
9. `model_ready`
10. `service_stopped`

`--auto` starts a service, attaches, runs every check with `samples/en.mp3`, writes `_1700_ZASR_Whisper_CLI_result.json` and `_1700_ZASR_Whisper_CLI_run.log` in `Binary/`, then stops the service. `--keep-service` leaves the service running. `--transcribe --audio=<file> --language=<code>` transcribes a custom file without running the full check list. `--help` lists all switches, including `--endpoint`, `--language`, `--model`, and `--no-itn`.

Verified CPU result in this release: `RESULT: 10/10 PASS`, exit code 0. The transcribe check returned "The tribal chieftain called for the boy and presented him with 50 pieces of gold." for the 7.18-second `en.mp3` sample in 26.70 seconds (RTF 3.718, device `cpu`, compute type `int8`). The cold first call is slower than the warm self-test because it includes worker startup and model loading. Sanitized evidence is in `source-data/demo/_1700_ZASR_Whisper_CLI_result_cpu.json` and `_1700_ZASR_Whisper_CLI_run_cpu.log`. The screenshot is `demos/screenshots/1700_pascal_cli.jpg`.

## 1701 · Responsive WebUI and mobile web demo

Source: `demos/web/_1701_ZASR_Whisper_WebUI/`.

Files:

- `index.html`: single-page responsive UI with sample buttons, audio upload and drag-and-drop, language dropdown, transcript card, metadata cards, copy, and download.
- `serve_web_demo.py`: standard-library HTTP server on port 8092. Serves the page and proxies `/api/sample` and `/api/transcribe` to the bridge.
- `start_web_demo.ps1` and `start_web_demo.sh`: start the resident service, the LingoFuse HTTP Bridge on port 8082, and the WebUI on port 8092; support `-Stop` / `--stop`.

Start on Windows:

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
$env:ASR_SERVICE_PYTHON = "<path-to-python-with-lingofuse>"
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1
```

Then open:

- On the same PC: `http://127.0.0.1:8092/`
- On a phone connected to the same LAN: `http://<host-lan-ip>:8092/`
- Auto-run the English sample: `http://127.0.0.1:8092/?demo=en`
- Auto-run the Chinese sample: `http://127.0.0.1:8092/?demo=zh`

Stop the stack:

```powershell
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1 -Stop
```

Direct API check:

```powershell
Invoke-RestMethod http://127.0.0.1:8092/api/health
$body = '{"name":"en.mp3","language":"en","use_itn":true}'
Invoke-RestMethod -Uri http://127.0.0.1:8092/api/sample -Method Post -ContentType 'application/json' -Body $body
```

The UI displays the transcript, detected language, language confidence, device, compute type, audio length, processing time, RTF, and a model badge. Because this backend does not emit emotion or event tags, those two WebUI cards from the shared zASR template were replaced by compute type and language confidence.

Verified CPU result in this release: `/api/health` returned `ok: true` with bridge HTTP 200. `/api/sample` with `en.mp3` returned "The tribal chieftain called for the boy and presented him with 50 pieces of gold." in 14.571 seconds (RTF 2.0293). The browser screenshots show a warm run of 12.9 to 13.1 seconds with RTF 1.796 to 1.819. Sanitized API evidence is in `source-data/demo/webui_cpu_20261223.json`. Screenshots are `demos/screenshots/1701_webui_desktop.jpg` and `1701_webui_mobile.jpg`.

The WebUI binds to `0.0.0.0` by default so a phone can connect. To limit it to the local PC, pass `--host 127.0.0.1` directly to `serve_web_demo.py`. Uploaded audio stays in `<data-root>/out/uploads` and is never sent to an external server.

## 1702 · Audio-file batch demo

Source: `demos/file_batch/_1702_ZASR_Whisper_FileReader/transcribe_files.py`.

This demo needs the LingoFuse HTTP Bridge. Start the WebUI stack first or start the bridge manually; the default bridge URL is `http://127.0.0.1:8082`.

Transcribe one file:

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py --input samples\en.mp3 --out-dir out_batch --language en
```

Transcribe a folder:

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py --input samples --out-dir out_batch --language auto
```

Useful options:

- `--input`: one file or a directory.
- `--out-dir`: destination for per-file `.txt` outputs, `batch_report.json`, and `batch_report.md`.
- `--language`: `auto` or a Whisper language code.
- `--model`: model id, default `whisper-large-v3-turbo`.
- `--bridge`: bridge base URL, default `http://127.0.0.1:8082`.
- `--timeout`: per-file request timeout; the default is sized for CPU first-call model loading.

The console output prints one line per file with duration, inference time, RTF, and `[language/device/compute_type]`, followed by the transcript and a summary. The JSON and Markdown reports include the same fields and are useful as beginner-friendly evidence.

Verified CPU result in this release: 3 of 3 English WAV files succeeded. Total audio duration was 18.66 seconds and total inference time was 74.85 seconds (RTF 3.781 to 4.436); wall time was 75.33 seconds. The three transcripts were:

- `01_moon.wav`: "The surface of the moon is made of rocks and dust. The outer layer of the moon is called the crust."
- `02_atoms.wav`: "Everything in the universe is made of matter. All matter is made of tiny particles called atoms."
- `03_lions.wav`: "Lions are the most social cats living in large groups called prides."

Sanitized evidence is in `source-data/demo/batch_cpu_20261223.json`, `batch_cpu_20261223.md`, and `batch_cpu_20261223.log`. The screenshot is `demos/screenshots/1702_file_batch.jpg`. The three input WAV clips were local evaluation clips and are not redistributed; the repository ships `samples/en.mp3` and `samples/zh.mp3` for repeatable single-file demos.

## Reproducing the screenshots

The screenshots were produced from the real runs described above:

- 1700: styled terminal capture of `_1700_ZASR_Whisper_CLI_run.log` after the 10/10 CPU run.
- 1701 desktop and mobile: headless browser captures of `http://127.0.0.1:8092/?demo=en` at 1440x840 and 520x1410 after the page displayed a real transcript from the resident CPU service.
- 1702: styled terminal capture of the real three-file batch run.

All screenshots were saved as JPEG quality 50 and reviewed visually. Machine-specific paths, drive letters, host names, and Python install paths were removed before capture and from `source-data/demo/`.