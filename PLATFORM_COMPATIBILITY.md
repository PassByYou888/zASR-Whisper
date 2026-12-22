# Platform Compatibility

## Verified scope

This release was validated on Windows x64 with Python and FPC:

- **Operating system:** Windows x64 (Windows NT 10.x family).
- **Control Python:** Python 3.14.7; standard library plus `vendor/lingofuse` and Flask for the Bridge.
- **Worker Python:** Python 3.12.10 in an isolated virtual environment.
- **Worker packages:** faster-whisper 1.2.1, CTranslate2 4.9.4, NumPy, soundfile, SciPy.
- **Device:** CPU only, CTranslate2 compute type `int8`. The validation machine had no NVIDIA GPU, so `cuda` device initialization and inference were not run.
- **Pascal compiler:** FPC 3.2.2 in Delphi mode. The source is also intended to compile with Lazarus 4.8 and Delphi.
- **LingoFuse runtime:** matching native Windows x64 DLLs from the local LingoFuse build; the Python binding and HTTP Bridge are vendored under MIT.
- **Model:** Whisper large-v3-turbo in faster-whisper format, 5 required files, 1,621,437,328 bytes, verified with `scripts/download_models.py --check`.
- **Service checks:** `asr.info`, `asr.list_models`, `asr.list_languages`, `asr.transcribe`, `asr.ping`, and error paths for unknown model and missing audio.
- **Demo checks:**
  - 1700 Pascal CLI: `RESULT: 10/10 PASS`, exit code 0, `en.mp3` transcribed in 26.70 seconds (RTF 3.718).
  - 1701 WebUI: `/api/health` OK; `/api/sample` OK; desktop 1440x840 and mobile 520x1410 screenshots captured from a live page.
  - 1702 File batch: 3 of 3 English WAV files succeeded; 18.66 seconds of audio took 74.85 seconds of inference.

## Supported CPU path

The CPU path is the reference configuration. It needs no CUDA toolkit and uses standard Python wheels from PyPI. The default compute type is `int8`. Any x86-64 Windows machine with enough RAM can run it; allow 2 to 3 GB of free memory for the loaded model plus working memory.

## CUDA path

The worker code selects CUDA when `device` is `auto` and `ctranslate2.get_cuda_device_count()` is greater than zero, or when `ASR_DEVICE=cuda` is set. CUDA inference requires:

- a CUDA-enabled CTranslate2 runtime;
- NVIDIA cuBLAS and cuDNN libraries matching the CTranslate2 build, discoverable on `PATH` or `LD_LIBRARY_PATH`;
- enough GPU memory for the selected compute type.

The default CUDA compute type is `float32` for wide compatibility. `ASR_COMPUTE_TYPE=float16` or `bfloat16` can be tested on suitable hardware. CUDA behavior was not verified in this release because the validation machine had no NVIDIA GPU; treat the CUDA path as implemented and documented, not verified.

## Linux and macOS status

The Python service, worker, downloader, WebUI proxy, file-batch client, and shell helpers use portable Python and POSIX-compatible shell scripts. Linux and macOS are expected to work with the `bin/python` worker path and matching LingoFuse shared libraries, but runtime verification in this release was performed only on Windows x64. If you deploy on Linux, run the one-shot self-test first and check `scripts/run_selftest.sh` output before publishing a Linux verification claim.

## Pascal and Delphi status

The client units in `clients/pascal/` are plain Object Pascal and avoid platform-specific modules beyond the LingoFuse import layer. They compile with FPC 3.2.2 in Delphi mode. This release verified the FPC build of the Whisper CLI demo on Windows x64. A separate Delphi IDE build was not performed for this repository. No Delphi-only feature or FPC-only language extension was added to the shared units or the CLI source.

## Audio input compatibility

- Decoded and resampled locally: WAV, MP3, FLAC, OGG. MP3 support depends on the libsndfile build bundled with the installed `soundfile` wheel; the validation wheel decoded `en.mp3` and `zh.mp3` correctly.
- Optional decoder fallback: if `soundfile` fails and `torchaudio` is installed, the worker tries `torchaudio.load`. `torchaudio` is not a required dependency.
- Extension check accepts `.wav`, `.mp3`, `.flac`, `.m4a`, `.ogg`, `.opus`, `.aac`, `.wma`, `.webm`; decode success is guaranteed only for the locally decoded formats above. Convert other formats to WAV or MP3 before upload.

## Known limits

- The repository contains one backend and one model: Whisper large-v3-turbo in faster-whisper format.
- Emotion and audio-event fields are returned empty because Whisper does not produce them.
- CPU transcription of large-v3-turbo is slower than real time on the validation machine (RTF roughly 2 to 4 depending on cache state). This is expected for a large multilingual model on CPU.
- Model weights and LingoFuse native binaries are not redistributed in Git. The downloader fetches weights; users supply native runtime libraries from their LingoFuse installation.
- The downloader verifies file presence and minimum size, not cryptographic hashes.
- Long recordings are processed automatically by faster-whisper, but memory and latency grow with duration; segment very long recordings if you need responsive progress.