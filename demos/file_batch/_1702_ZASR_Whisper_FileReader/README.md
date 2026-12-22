# 1702 — zASR-Whisper Audio-File Batch Demo

`transcribe_files.py` scans one audio file or a folder of audio files, sends each file to the LingoFuse HTTP Bridge (`POST /ASR/asr.transcribe`), and writes JSON and Markdown reports.

## Requirements

- A running ASR service (`ipc:asr`) with the model downloaded and worker environment ready.
- A running LingoFuse HTTP Bridge on `http://127.0.0.1:8082` (default).
- Python 3.10+ standard library only.

Start the service and bridge using the WebUI launcher (it starts both plus the web page) or manually:

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1
python -X utf8 vendor\lingofuse\bridge.py --endpoint ipc:asr --app ASR --port 8082 --timeout 300000 --no-precheck
```

## Run

Single file:

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py `
  --input samples\en.mp3 --language en --out-dir out\batch_one
```

Directory:

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py `
  --input samples --language auto --out-dir out\batch_samples
```

Recursive directory with custom extensions and bridge URL:

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py `
  --input <audio-folder> --recursive --extensions wav,mp3 `
  --bridge http://127.0.0.1:8082 --out-dir out\batch_folder
```

## Options

- `--input`: audio file or folder (required).
- `--recursive`: include sub-folders.
- `--extensions`: comma-separated extensions; default is the service whitelist (wav, mp3, flac, m4a, ogg, opus, aac, wma, webm).
- `--language`: `auto`, `en`, `zh`, `yue`, `ja`, `ko`, `fr`, `de`, `es`, `ru`, `ar`, or any Whisper language code (default `auto`).
- `--no-itn`: set the `use_itn` compatibility flag to false; Whisper output is unaffected.
- `--model`: model id or alias (default `whisper-large-v3-turbo`).
- `--bridge`: bridge base URL (default `http://127.0.0.1:8082`).
- `--out-dir`: report directory; default `<repo>/out/batch_<timestamp>`.
- `--timeout`: per-file HTTP timeout in seconds (default 330).

## Output files

- `batch_report.json`: summary fields (`demo`, `generated_at`, `input`, `model`, `language`, `use_itn`, `bridge`, `total`, `ok_count`, `fail_count`, `total_audio_s`, `total_elapsed_s`, `wall_s`) and an `items` array. Each item contains `index`, `file`, `path`, `ok`, transcript fields (`text`, `raw_text`, `language`, `language_probability`, `device`, `compute_type`, `model`), timing (`duration_s`, `elapsed_s`, `rtf`, `wall_ms`), `audio_bytes`, and error fields when a file fails.
- `batch_report.md`: readable summary plus one section per file.
- Console output: header, per-file status line, transcript line, and summary.

## Verified result

Input: three English audio files (`01_moon.wav`, `02_atoms.wav`, `03_lions.wav`).

Console summary:

```text
Summary: 3/3 succeeded | audio 18.66s | inference 74.85s | wall 75.33s
```

Per-file inference times were 25.02 s (5.64 s audio, RTF 4.436), 24.87 s (6.42 s audio, RTF 3.873), and 24.96 s (6.60 s audio, RTF 3.781), all on CPU with compute type `int8`. Evidence: `source-data/demo/batch_cpu_20261223.json`, `batch_cpu_20261223.md`, `batch_cpu_20261223.log`, and screenshot `demos/screenshots/1702_file_batch.jpg`.

## Notes and troubleshooting

- Files are processed sequentially. The service keeps the worker resident after the first call, so subsequent files avoid model load time.
- If the bridge is unreachable, the script records each file as failed in the report and exits with a non-zero code; start the service and bridge first.
- For large libraries, run in batches and keep individual clips around 30 seconds or less for best faster-whisper-large-v3-turbo accuracy.
- Report paths reflect the machine that ran the batch. Sanitize absolute paths before sharing reports publicly; the evidence in `source-data/demo/` has already been sanitized.
- On Windows PowerShell, prefix Python with `-X utf8` if your console encoding causes garbled output.