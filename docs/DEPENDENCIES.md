# Dependencies

zASR-Whisper uses three isolated Python roles plus native LingoFuse libraries. Keep the worker environment separate from the control environment; the worker carries the machine-learning packages and the control side stays light.

## Python roles

- **Control process** (`asr_lf_service.py`, `src/zasr/`): Python 3.10 or newer, standard library plus the vendored `vendor/lingofuse` binding. Tested with Python 3.14.7 on Windows x64. No third-party packages are required to run the service or `--selftest`.
- **Worker process** (`src/zasr/workers/whisper.py`): runs in `<data-root>/envs/whisper` with Python 3.12 recommended. Tested with Python 3.12.10, faster-whisper 1.2.1, CTranslate2 4.9.4, NumPy, soundfile, and SciPy. PyTorch is not required.
- **Bridge and WebUI sidecars**: `vendor/lingofuse/bridge.py` requires Flask; the WebUI proxy uses only the standard library. The optional ModelScope SDK download path uses `requests` and `modelscope`. Install `requirements/service.txt` into the control Python for these helpers.

The service finds the worker interpreter from the `python` field in `config/service.json`:

```text
${ASR_LAB_ROOT}/envs/whisper/Scripts/python.exe
```

If that file does not exist, it falls back to `${ASR_LAB_ROOT}/envs/whisper/bin/python` for Linux and macOS.

## Worker packages

`requirements/model.txt` contains:

- `faster-whisper>=1.2.0`: Whisper inference pipeline and tokenizer wrapper.
- `ctranslate2>=4.0.0`: optimized inference engine used by faster-whisper.
- `numpy>=1.24`: audio arrays and decoding.
- `soundfile>=0.12.1`: local WAV, MP3, FLAC, and OGG decoding through libsndfile.
- `scipy>=1.10.0`: polyphase resampling to 16 kHz.

The worker does not import PyAV. Audio is decoded with `soundfile` and resampled with `scipy.signal.resample_poly`, then passed to faster-whisper as a float32 NumPy array. This avoids a PyAV version dependency. If `soundfile` cannot decode a file, the worker tries `torchaudio` only when it is already installed; it is not listed as a requirement.

## Install the worker

Windows, from the repository root:

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install --upgrade pip
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
```

Linux or macOS:

```bash
export ASR_LAB_ROOT="<path-to-data-root>"
python3 -m venv "$ASR_LAB_ROOT/envs/whisper"
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install --upgrade pip
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install -r requirements/model.txt
```

The worker only needs Python 3.10 or newer to import the code; Python 3.12 was the tested version. The CPU path uses standard PyPI wheels and does not need a CUDA toolkit.

## Install the control helpers

```powershell
python -m pip install -r requirements\service.txt
```

- `flask>=3.0` is required for `vendor/lingofuse/bridge.py`, which powers the WebUI and file-batch demos.
- `requests>=2.31` and `modelscope>=1.20.0` are only for the optional ModelScope SDK download path. The downloader falls back to standard-library HTTPS when `modelscope` is unavailable.

## CPU mode

CPU is the default when no CUDA device is visible. The worker uses `compute_type=int8`, which is the configuration verified in this release. Set it explicitly if needed:

```powershell
$env:ASR_DEVICE = 'cpu'
$env:ASR_COMPUTE_TYPE = 'int8'
```

CPU performance depends strongly on the processor and available threads. In this release, the 7.18-second English sample took about 14 to 15 seconds in a warm worker and about 26.7 seconds in the cold Pascal CLI self-test. Three short English clips (18.66 seconds total) took 74.85 seconds of inference. For a beginner demo on a laptop, expect a short wait per file; for long audio, use a GPU.

You can tune threads with `ASR_CPU_THREADS` (default `0`, which lets CTranslate2 choose). The WebUI and CLI timeouts are generous (`worker_start_timeout_s` 240, `worker_call_timeout_s` 300 in `config/service.json`).

## CUDA mode

The CUDA path is implemented in the worker but was not verified on the release machine because no NVIDIA GPU was available. The steps are:

1. Install a CUDA-enabled CTranslate2 build. Current faster-whisper releases expect CUDA 12 and cuDNN 9; follow the faster-whisper installation notes for the exact cuBLAS and cuDNN packages.
2. Make the CUDA runtime DLLs or shared libraries discoverable on `PATH` or `LD_LIBRARY_PATH` (Windows: the cuBLAS and cuDNN `bin` directories).
3. Confirm that `ctranslate2.get_cuda_device_count()` is greater than zero in the worker Python.
4. Run with `ASR_DEVICE=cuda`, or set `"device": "cuda"` in `config/service.json`.

The default CUDA compute type is `float32` for broad GPU compatibility, including older data-center cards. On hardware with strong FP16 throughput, try `ASR_COMPUTE_TYPE=float16` or `bfloat16` and compare quality and speed.

Typical failure messages and what they mean:

- `CUDA device requested but ctranslate2.get_cuda_device_count() is 0`: the worker cannot see a CUDA device or the installed CTranslate2 build is CPU-only.
- `Could not load library cublas64_12.dll` or similar: cuBLAS/cuDNN is missing from `PATH`. Install the CUDA runtime libraries matching the CTranslate2 build.
- CUDA out-of-memory: the default `float32` weights need more VRAM than `int8` or `float16`. Lower the compute type or use a smaller Whisper model; this project ships large-v3-turbo only.

## Audio decoding details

- Decoded locally by `soundfile`: WAV, FLAC, OGG, and MP3 (libsndfile builds bundled with recent `soundfile` wheels support MP3).
- Resampling: any sample rate is converted to 16 kHz mono with `scipy.signal.resample_poly`. Multi-channel audio is averaged to mono.
- Not guaranteed without another decoder: AAC, M4A, WMA, and WebM. The control service accepts these extensions, but the worker reports a clear decode error if `soundfile` cannot read the file and `torchaudio` is not installed. Convert to WAV or MP3 for the most reliable beginner experience.
- Recommended input: 16 kHz or 48 kHz mono WAV/MP3 with a single speaker and low background noise.

## Minimum disk and memory

- Model weights on disk: about 1.51 GiB (1,621,437,328 bytes for the five required files).
- Worker virtual environment: several hundred MB after `pip install`.
- RAM: large-v3-turbo loaded with CTranslate2 `int8` needs roughly 2 to 3 GB of free RAM plus working memory for audio; 4 GB free is a safe minimum for CPU runs.
- GPU VRAM: depends on compute type; `float32` needs several GB. Start with `float32` only if the card has enough VRAM; otherwise try `float16` on supported hardware.

## Troubleshooting

- **`worker_start_timeout_s` exceeded:** the first load can be slow on a busy CPU or a cold network drive. Copy the model to a local SSD, free CPU, or increase `worker_start_timeout_s` in `config/service.json`.
- **Model directory not found:** run `python scripts/download_models.py --check` and confirm `ASR_LAB_ROOT` points to the same data root in the shell and in the service process.
- **`cannot decode audio file`:** convert the input to WAV or MP3, or install an optional decoder such as `torchaudio`.
- **Bridge unreachable:** start the WebUI stack first with `demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.ps1`; the bridge listens on `127.0.0.1:8082`.
- **Slow CPU transcription:** use shorter clips, set `ASR_CPU_THREADS` to a reasonable number for your CPU, or run on a CUDA GPU.