# Models

zASR-Whisper contains exactly one speech-recognition backend: Whisper large-v3-turbo in faster-whisper (CTranslate2) format, served by the `whisper-large-v3-turbo` model id.

## Upstream and mirror

- **Model family:** OpenAI Whisper large-v3-turbo.
- **Faster-whisper conversion:** `pengzhendong/faster-whisper-large-v3-turbo` on Hugging Face, used as the alternate download source.
- **Default download mirror:** https://www.modelscope.cn/models/PassByYou888/faster-whisper-large-v3-turbo
- **Inference runtime:** faster-whisper 1.2.x on CTranslate2 4.x. The repository was tested with faster-whisper 1.2.1 and CTranslate2 4.9.4.
- **Model license:** MIT, as declared on the model card; a copy is in `LICENSES/whisper-large-v3-turbo-MIT.txt`.
- **Runtime license:** faster-whisper is MIT; CTranslate2 is MIT. Copies are in `LICENSES/`.

The ModelScope mirror is provided for convenient download access. The repository claims no new copyright over the weights. Model weights are not committed to Git.

## Required files

The worker checks every required file before loading the model. All files must live in one directory, by default `<data-root>/models/faster-whisper-large-v3-turbo/`.

- `model.bin`: 1,617,884,929 bytes. The CTranslate2 weight file and the only large file.
- `config.json`: 3,300 bytes. Model architecture and feature configuration.
- `tokenizer.json`: 2,480,645 bytes. Tokenizer definition used by faster-whisper.
- `vocabulary.json`: 1,068,114 bytes. Tokenizer vocabulary.
- `preprocessor_config.json`: 340 bytes. Audio feature extractor configuration.

Total required size: 1,621,437,328 bytes (about 1.51 GiB, displayed as 1.62 GB in the WebUI).

Optional files downloaded when absent: `configuration.json` (56 bytes) and `README.md` (2,118 bytes). They are not required for inference.

## Directory layout

```text
<data-root>/
  envs/
    whisper/                     worker virtual environment
  models/
    faster-whisper-large-v3-turbo/
      model.bin
      config.json
      tokenizer.json
      vocabulary.json
      preprocessor_config.json
  out/                           service scratch output (created on demand)
```

`ASR_LAB_ROOT` selects `<data-root>`. If it is not set, the service uses `<repository>/data`. You can also set `"model_dir"` in `config/service.json` to an explicit path; relative paths resolve against the repository root and `${ASR_LAB_ROOT}` is expanded.

## Download

The downloader is `scripts/download_models.py`; the root wrapper `download_models.py` delegates to it.

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python scripts\download_models.py
python scripts\download_models.py --source huggingface
python scripts\download_models.py --repo PassByYou888/faster-whisper-large-v3-turbo --revision master
python scripts\download_models.py --target "<model-dir>"
python scripts\download_models.py --force
```

Behavior:

- Default source is ModelScope `PassByYou888/faster-whisper-large-v3-turbo`, revision `master`.
- If the `modelscope` Python package is installed, the downloader tries the ModelScope SDK first. If the SDK is missing or fails, it falls back to standard-library HTTPS requests against the ModelScope resolve URL. No third-party packages are required for the HTTPS path.
- `--source huggingface` uses `pengzhendong/faster-whisper-large-v3-turbo`, revision `main`, over HTTPS.
- Complete files are skipped on re-run. Incomplete HTTPS downloads resume through a `.part` file using HTTP Range requests.
- `--target` overrides the destination directory. `--force` removes and re-downloads the target.
- A missing or incomplete `model.bin` is the only file with an additional minimum-size check (1,500,000,000 bytes). Other required files need a non-empty size.

## Verify

```powershell
python scripts\download_models.py --check
python scripts\download_models.py --target "<model-dir>" --check
```

Expected output is a JSON object with `"ok": true`, `"total_bytes": 1621437328`, all five required files marked `"ok": true`, and empty `"missing"` and `"undersized"` lists. A sanitized real run from this release is stored in `source-data/demo/model_check_20261223.json`.

The check verifies file presence and minimum sizes, not a cryptographic hash. If a file is corrupted but has a plausible size, delete it and rerun the downloader with `--force`.

## How the worker uses the model

`src/zasr/workers/whisper.py` imports `faster_whisper.WhisperModel` and constructs it with the local model directory, the selected device, the resolved compute type, and the CPU thread count. The model is loaded once per worker process and reused for all `asr.transcribe` calls until the service shuts down.

- **CPU default:** `device=cpu`, `compute_type=int8`. This is the tested configuration.
- **CUDA default:** `device=cuda`, `compute_type=float32`. CUDA availability comes from `ctranslate2.get_cuda_device_count()`.
- **Language handling:** `language=auto` passes `None` to faster-whisper for automatic detection; any other value is passed as the language code. Unsupported codes are rejected before inference.
- **Decoding:** `beam_size=5`, `vad_filter=false`, and `condition_on_previous_text=false` for predictable, independent segment decoding.

Model loading is lazy. A new worker process starts on the first request, loads the weights, and stays resident. On the validation CPU, the first call took about 22 to 25 seconds in total (process startup, model load, and transcription), while a warm WebUI call transcribed 7.18 seconds of audio in about 14.6 seconds.

## Offline use

After all five files are present, transcription requires no network access. The service reads only the local model directory. The downloader and the WebUI are the only components that may use a network connection, and the WebUI binds to localhost by default with an optional `--host` argument for phone testing on a local network.

## License summary

- Model weights: MIT.
- faster-whisper: MIT, https://github.com/SYSTRAN/faster-whisper
- CTranslate2: MIT, https://github.com/OpenNMT/CTranslate2
- OpenAI Whisper: MIT, https://github.com/openai/whisper
- zASR-Whisper original code: Apache-2.0, see `LICENSE`.
- Full notices: `THIRD_PARTY_NOTICES.md` and `LICENSES/`.