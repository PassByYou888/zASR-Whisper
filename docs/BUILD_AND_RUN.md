# Build and Run

> **Z core units are bundled**: the complete Z core Pascal source copy ships in `demos\pascal\zcore`; `-ZCoreDir` / `Z_CORE_DIR` defaults to that folder, so no external Z core path is required.


This guide covers a clean setup on Windows x64, the commands for starting and stopping the service, and the FPC build for the Pascal demo. Linux and macOS commands are included where they are portable; runtime verification in this release was done on Windows x64.

## Requirements

- Windows x64 for the verified path. Linux and macOS should work with the shell helpers but were not tested in this release.
- Python 3.10 or newer for the control process; Python 3.12 was used for the worker environment. The release used Python 3.14.7 as control Python and Python 3.12.10 as worker Python.
- FPC 3.2.2 and Lazarus 4.8 for building the Pascal client and CLI demo.
- LingoFuse native runtime libraries (four DLLs on Windows) placed in `deploy/`.
- About 1.6 GB free space for model weights plus space for the worker environment.
- CPU mode needs no NVIDIA software. CUDA mode needs a CUDA-enabled CTranslate2 build plus cuBLAS and cuDNN.

## Step 1: Get the repository and choose a data root

```powershell
cd <repository>
$env:ASR_LAB_ROOT = (Join-Path (Get-Location) 'data')
```

`ASR_LAB_ROOT` is the single switch for the data root. It contains:

- `envs\whisper`: worker virtual environment.
- `models\faster-whisper-large-v3-turbo`: model weights.
- `out`: uploaded audio and runtime output.

If `ASR_LAB_ROOT` is not set, the service uses `<repository>/data`. Keep the same value in every terminal that starts the service, bridge, WebUI, or batch client.

## Step 2: Download and verify the model

```powershell
python scripts\download_models.py
python scripts\download_models.py --check
```

The check must print `"ok": true` and `"total_bytes": 1621437328`. If it fails, rerun the download without `--check`. For Hugging Face instead of ModelScope:

```powershell
python scripts\download_models.py --source huggingface
```

Model weights are never stored in Git. See `docs/MODELS.md` for the file list and verification details.

## Step 3: Install the worker environment

```powershell
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install --upgrade pip
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
```

Linux or macOS:

```bash
python3 -m venv "$ASR_LAB_ROOT/envs/whisper"
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install --upgrade pip
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install -r requirements/model.txt
```

Confirm the worker imports faster-whisper and reports its device count:

```powershell
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -c "import faster_whisper, ctranslate2; print(faster_whisper.__version__, ctranslate2.__version__, ctranslate2.get_cuda_device_count())"
```

Expected on a CPU-only machine: versions followed by `0`.

## Step 4: Install the control helper packages

The resident service and the one-shot self-test need only the standard library plus `vendor/lingofuse`. Install Flask for the HTTP Bridge used by the WebUI and batch demos, and optional ModelScope support for SDK-assisted downloads:

```powershell
python -m pip install -r requirements\service.txt
```

If you want to keep the control Python minimal, install only `flask>=3.0`; the downloader automatically falls back to standard-library HTTPS when `modelscope` is missing.

## Step 5: Run the one-shot self-test

```powershell
$env:ASR_DEVICE = 'cpu'
python -X utf8 asr_lf_service.py --selftest --audio samples\en.mp3 --language en
```

Or use the helper script:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_selftest.ps1 `
  -Python "<path-to-control-python>" `
  -LabRoot $env:ASR_LAB_ROOT `
  -Audio samples\en.mp3 `
  -Language en `
  -Device cpu
```

The output is a JSON object with `"ok": true`, the transcript, `language`, `language_probability`, `segments`, `duration_s`, `elapsed_s`, `rtf`, `device`, and `compute_type`. On the validation CPU this took about 21 seconds wall time for a cold process.

Useful inspection commands:

```powershell
python -X utf8 asr_lf_service.py --info
python -X utf8 asr_lf_service.py --models
python -X utf8 asr_lf_service.py --help
```

`--info` prints the service metadata without starting workers. `--models` prints the single registered model with readiness details.

## Step 6: Start and stop the resident service

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -LabRoot $env:ASR_LAB_ROOT
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -Stop
```

The helper starts `asr_lf_service.py --endpoint ipc:asr` in the background, redirects stdout and stderr to `logs/`, and prints the process id. If the service is already running from this repository, it reports the existing pid instead of starting a second process.

Foreground Linux/macOS:

```bash
export ASR_LAB_ROOT="<path-to-data-root>"
bash scripts/start_service.sh --foreground
```

Background Linux/macOS:

```bash
bash scripts/start_service.sh
bash scripts/start_service.sh --stop
```

The service logs calls and worker lifecycle messages under `logs/`. A worker log is written per model id, for example `logs/worker_whisper-large-v3-turbo.log`. Move or clear `logs/` before publishing evidence so machine paths do not enter a public repository.

### Service tuning fields

`config/service.json` controls the single model:

- `adapter`: `whisper`; selects `src/zasr/workers/whisper.py`.
- `python`: worker interpreter path, with `${ASR_LAB_ROOT}` expanded.
- `model_dir`: model directory, with `${ASR_LAB_ROOT}` expanded.
- `required_files`: the five required model files checked before starting.
- `device`: `auto`, `cpu`, or `cuda`.
- `compute_type`: `auto` (CPU `int8`, CUDA `float32`) or an explicit CTranslate2 type.
- `cpu_threads`: `0` lets CTranslate2 choose; set a positive integer to limit threads.
- `beam_size`: decoding beam size, default 5.
- `languages`: 101 entries (`auto` plus 100 Whisper codes).
- `worker_start_timeout_s`: default 240 seconds to allow a slow first model load.
- `worker_call_timeout_s`: default 300 seconds per transcription call.

Environment overrides:

- `ASR_LAB_ROOT`: data root.
- `ASR_SERVICE_PYTHON`: optional control Python override. When absent, the Pascal service manager auto-discovers a Python that can import `lingofuse`.
- `ASR_DEVICE`: `cpu` or `cuda`; overrides `config/service.json`.
- `ASR_COMPUTE_TYPE`: overrides the compute type.
- `ASR_CPU_THREADS`: overrides `cpu_threads`.

## Step 7: Build the Pascal client and CLI demo

The client units are in `clients/pascal/`. The CLI source is `demos/pascal/_1700_ZASR_Whisper_CLI/zasr_demo_cli.lpr`.

### Build with the helper script

```powershell
Pascal Make alternative: `pmmake demos\pascal\pmmake.pms --build --mode=Release` generates/corrects the `.lpi` project and builds via lazbuild (Z core units must be on the global FPC path; the executable name follows the `.lpr` base name).

powershell -ExecutionPolicy Bypass -File scripts\build_pascal_demo.ps1 `
  -Fpc "<path-to-fpc.exe>" `
  -ZCoreDir "<folder containing Z.Core.pas>" `
  -LingoFusePascalDir "<folder containing lingofuse_import.pas>"
```

The script:

1. Resolves the repository root and the demo `.lpr`.
2. Calls FPC in Delphi mode with `-Fu` for `clients\pascal`, the Z core folder, and the LingoFuse Pascal folder.
3. Writes the executable to `demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe`.
4. Copies the four LingoFuse DLLs from `deploy\` beside the executable when present.

If you use Lazarus, the same source can be opened as a console program and compiled with FPC 3.2.2 in Delphi mode. The client units avoid Delphi-only libraries and compile with both Delphi and FPC in the projects where they are used.

### Build directly with FPC

```powershell
$fpc = "<path-to-fpc.exe>"
& $fpc -Mdelphi `
  "-Fu$((Get-Location).Path)\clients\pascal" `
  "-Fu<Z.Core.pas-folder>" `
  "-Fu<lingofuse-import-folder>" `
  "-FUTemp\dcu" `
  "-odemos\pascal\Binary" `
  "-o$((Get-Location).Path)\demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe" `
  "demos\pascal\_1700_ZASR_Whisper_CLI\zasr_demo_cli.lpr"
```

Create `Temp\dcu` first if FPC reports a missing output directory. `deploy\` DLLs and `Temp\` outputs are ignored by Git.

### Run the Pascal CLI

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
$env:ASR_DEVICE = "cpu"
$env:ASR_SERVICE_PYTHON = "<path-to-python-with-lingofuse>"
.\demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe --auto
```

The CLI finds the service script by searching upward from the executable and the current working directory. It supports `--auto`, `--transcribe`, `--audio=<path>`, `--language=<code>`, `--model=<id>`, `--no-itn`, `--endpoint=<endpoint>`, and `--keep-service`. On exit code 0 it writes a result JSON and a run log beside the executable.

The verified run printed `RESULT: 10/10 PASS`. See `docs/DEMOS.md` for the ten checks and `docs/API.md` for the client calls.

## Step 8: Start the WebUI stack

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
$env:ASR_SERVICE_PYTHON = "<path-to-python-with-lingofuse>"
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1
```

The script starts three processes and prints the local URL, the phone LAN URL, and the stop command:

- `asr_lf_service.py` on `ipc:asr`
- `vendor\lingofuse\bridge.py` on `127.0.0.1:8082`
- `serve_web_demo.py` on port 8092 (bound to `0.0.0.0` so a phone can connect)

Open `http://127.0.0.1:8092/?demo=en` to run the English sample automatically. Press `-Stop` with the same script to stop all three processes.

## Step 9: Run the batch demo

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py `
  --input samples `
  --out-dir out_batch `
  --language auto
```

The bridge must be running on `127.0.0.1:8082` unless `--bridge` specifies another URL. Results are written to `out_batch\batch_report.json`, `out_batch\batch_report.md`, and one `.txt` file per input.

## Linux and macOS notes

- Use `bin/python` instead of `Scripts\python.exe` in the worker environment. The service checks both paths.
- Install LingoFuse shared libraries in the loader path or the location expected by `deploy/`.
- Run the shell helpers with `bash`: `scripts/run_selftest.sh`, `scripts/start_service.sh`, and `demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh`.
- FPC build flags are the same; adjust paths and use forward slashes.
- Linux and macOS were not runtime-verified in this release. See `PLATFORM_COMPATIBILITY.md`.

## Common failures

- **Service starts but the first call times out:** first model load on a slow CPU can take tens of seconds; check `logs/worker_whisper-large-v3-turbo.log` and confirm the worker Python has faster-whisper installed.
- **`MODEL_INCOMPLETE`:** run `scripts/download_models.py --check`; the downloader reports the missing or undersized file names.
- **No `lingofuse` module:** install or point `ASR_SERVICE_PYTHON` at the Python that has the LingoFuse binding. The Pascal manager prints which interpreter it selected in the run log.
- **Port already in use:** stop an earlier WebUI stack with `start_web_demo.ps1 -Stop`, or pass different ports to `serve_web_demo.py` and `bridge.py`.
- **FPC cannot find `Z.Core.pas` or `lingofuse_import.pas`:** pass the two folders explicitly with `-ZCoreDir` and `-LingoFusePascalDir` or `-Fu`.