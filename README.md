# zASR-Whisper

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。项目入口 [zpascal.net/capabilities.html?cat=voice](https://zpascal.net/capabilities.html?cat=voice) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 问题反馈 [Issues](https://github.com/PassByYou888/zASR-Whisper/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

**单后端独立语音识别（ASR）项目：通过 faster-whisper / CTranslate2 运行 Whisper large-v3-turbo，封装为 LingoFuse 服务，并附带 Pascal 客户端与 CLI 演示、自适应 WebUI 与移动端网页演示、音频文件批量转写演示。**

zASR-Whisper 是 zASR 系列中的 Whisper 成员。每个 ASR 后端都独立发布为一个仓库，每个仓库只从本地权重离线加载一个模型后端。命名规则严格：`zTTS-<backend>` 只用于语音合成，`zASR-<backend>` 只用于语音识别。

本仓库只包含 faster-whisper（CTranslate2）格式的 `whisper-large-v3-turbo` 后端。它不捆绑其他 ASR 引擎，运行时也不需要 PyTorch。模型从本地目录加载，权重另行从 ModelScope 镜像 `PassByYou888/faster-whisper-large-v3-turbo` 下载。

## 亮点

- **单模型 Python 服务**：`asr_lf_service.py` 在端点 `ipc:asr` 上暴露 LingoFuse App `ASR`，只注册一个模型 `whisper-large-v3-turbo`。适配器在 `src/zasr/workers/whisper.py`。
- **多语言识别**：100 种 Whisper 语言加 `auto` 自动检测（`asr.list_languages` 共 101 项），支持分段时间戳、语言置信度与带标点的输出。不给语言提示也能自动检测语言。
- **CPU 与 CUDA 支持**：CTranslate2 在 CPU 上默认用 `int8`，在 CUDA 上默认用 `float32`。用 `config/service.json` 中的 `device` 选择，或用 `ASR_DEVICE=cpu` / `ASR_DEVICE=cuda` 覆盖。CUDA 库要求见 `docs/DEPENDENCIES.md`。
- **独立模型下载器**：`scripts/download_models.py` 校验 5 个必需模型文件，优先从 ModelScope 下载，失败时回退到标准库 HTTPS 下载。Hugging Face 作为备用源。
- **Pascal 客户端与 CLI 演示（1700）**：`clients/pascal/` 包含共享的 ASR 客户端单元；`demos/pascal/_1700_ZASR_Whisper_CLI/zasr_demo_cli.lpr` 是单后端 10 项自检，可用 FPC 3.2.2 与 Lazarus 构建。
- **自适应 WebUI 与移动端网页演示（1701）**：在桌面或手机浏览器上传音频片段或使用内置样例。请求经 LingoFuse HTTP Bridge（`POST /ASR/asr.transcribe`）转发到常驻的 `ipc:asr` 服务。
- **音频文件批量演示（1702）**：转写单个文件或整个文件夹，写出 `batch_report.json` 与 `batch_report.md`。
- **原生上下文与热词**：`asr.transcribe` 接受可选的 `context`（最多 2000 字符，别名 `prompt`，映射到 faster-whisper 的 `initial_prompt`）与 `hotwords`（最多 500 字符或字符串数组，映射到 faster-whisper 的 `hotwords`）。响应会回显 `requested_context`、`requested_context_chars` 与 `requested_hotwords`。
- **对新手友好的默认值**：未设置 `ASR_SERVICE_PYTHON` 时服务会自动寻找可用的控制 Python；报告就绪前会检查每个必需的模型文件；对不支持的语言、缺失音频和未知模型给出清晰的错误码。

## 本次发布已验证的结果

- **Windows x64 CPU 上的 Pascal CLI**：`RESULT: 10/10 PASS`，退出码 0。英文样例（7.18 秒）在 26.70 秒内转写为 "The tribal chieftain called for the boy and presented him with 50 pieces of gold."（RTF 3.718，设备 `cpu`，计算类型 `int8`）。证据：`source-data/demo/_1700_ZASR_Whisper_CLI_result_cpu.json` 与 `_1700_ZASR_Whisper_CLI_run_cpu.log`。
- **CPU 上的单次服务自检**：`ok: true`；同一段 7.18 秒样例在 14.10 秒内转写完成（RTF 1.9637）。证据：`source-data/demo/selftest_cpu_20261223.json`。
- **CPU 上经 HTTP Bridge 的 WebUI**：`/api/health` 返回 `ok: true`；`/api/sample` 在 14.571 秒内转写了 `en.mp3`（RTF 2.0293）。证据：`source-data/demo/webui_cpu_20261223.json` 以及本 README 末尾的截图。
- **CPU 上的文件批量演示**：3 个英文 WAV 文件全部成功（3/3）；18.66 秒音频用 74.85 秒推理（RTF 3.781 至 4.436）。证据：`source-data/demo/batch_cpu_20261223.json`、`.md` 与 `.log`。
- **模型校验**：`scripts/download_models.py --check` 报告 `ok: true`，5 个必需文件全部存在，共 1,621,437,328 字节。
- **GPU 状态**：CUDA 代码路径已实现并有文档，但本次发布未验证，因为验证机器没有 NVIDIA GPU。CPU 行为已完整验证。

## CPU 与 GPU

- **CPU**：装好 `requirements/model.txt` 中的包即可开箱使用。默认计算类型为 `int8`。对于 7.18 秒英文样例，在验证用 CPU 上稳态转写耗时 14 到 15 秒（RTF 约 2.0）；Pascal CLI 运行中首次冷调用耗时 26.7 秒（RTF 3.718）。large-v3-turbo 准确但 CPU 负担重；交互使用请用短音频，较长音频建议在 GPU 上运行。
- **GPU**：安装启用 CUDA 的 CTranslate2 构建，并让 NVIDIA cuBLAS 与 cuDNN 库位于 `PATH` 上（CUDA 12 + cuDNN 9 是当前 faster-whisper 发行版支持的组合）。然后设置 `ASR_DEVICE=cuda`，或在 `config/service.json` 中设 `"device": "cuda"`。CUDA 默认计算类型为 `float32`，以兼容更多 GPU；在支持的硬件上可用 `ASR_COMPUTE_TYPE=float16` 或其他 CTranslate2 类型覆盖。
- **如何选择**：把 `device` 保持为 `auto`。当 `ctranslate2.get_cuda_device_count()` 报告至少一个可见 CUDA 设备时使用 CUDA，否则使用 CPU。若在没有 CUDA 的机器上强制 `ASR_DEVICE=cuda`，worker 会报出明确错误而不会静默回退。

## Python 依赖

本项目把轻量的控制进程与重量级的 worker 环境分开。控制进程与 worker 按设计使用不同的 Python 安装。

1. **控制服务与工具**：`asr_lf_service.py`、`src/zasr/`、WebUI 代理与文件批量客户端只用 Python 标准库加随仓的 `vendor/lingofuse` Python 绑定。建议 Python 3.10 或更高；本次发布控制进程用的是 Python 3.14.7。这些组件不需要第三方包。
2. **Worker 环境**：`src/zasr/workers/whisper.py` 运行在独立虚拟环境 `<data-root>/envs/whisper` 中。安装 `requirements/model.txt`：`faster-whisper>=1.2.0`、`ctranslate2>=4.0.0`、`numpy>=1.24`、`soundfile>=0.12.1`、`scipy>=1.10.0`。本次发布使用 Python 3.12.10、faster-whisper 1.2.1、CTranslate2 4.9.4。不需要 PyTorch。
3. **HTTP Bridge 与 WebUI 服务器**：WebUI 代理只用标准库。`vendor/lingofuse/bridge.py` 需要 Flask，可选的 ModelScope SDK 下载路径需要 `modelscope`。需要 WebUI 或 SDK 辅助下载时，把 `requirements/service.txt` 安装到控制 Python：`flask>=3.0`、`requests>=2.31.0`，以及可选的 `modelscope>=1.20.0`。

### 在 Windows 上安装 worker

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install --upgrade pip
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
```

### 在 Linux 或 macOS 上安装 worker

```bash
export ASR_LAB_ROOT="<path-to-data-root>"
python3 -m venv "$ASR_LAB_ROOT/envs/whisper"
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install --upgrade pip
"$ASR_LAB_ROOT/envs/whisper/bin/python" -m pip install -r requirements/model.txt
```

服务从 `config/service.json` 解析 worker 解释器（`${ASR_LAB_ROOT}/envs/whisper/Scripts/python.exe`），Windows 路径不存在时回退到 Linux 路径 `${ASR_LAB_ROOT}/envs/whisper/bin/python`。完整依赖说明与故障排查见 `docs/DEPENDENCIES.md`。

## 模型下载与校验

- **默认 ModelScope 仓库**：https://www.modelscope.cn/models/PassByYou888/faster-whisper-large-v3-turbo
- **备用 Hugging Face 仓库**：https://huggingface.co/pengzhendong/faster-whisper-large-v3-turbo
- **上游模型**：OpenAI Whisper large-v3-turbo，由 `pengzhendong/faster-whisper-large-v3-turbo` 转换为 faster-whisper 格式。模型许可：MIT。
- **必需文件**：`model.bin`（1,617,884,929 字节）、`config.json`（3,300 字节）、`tokenizer.json`（2,480,645 字节）、`vocabulary.json`（1,068,114 字节）、`preprocessor_config.json`（340 字节）。必需文件总计 1,621,437,328 字节。可选文件：`configuration.json` 与 `README.md`。
- **下载位置**：`<data-root>/models/faster-whisper-large-v3-turbo/`。权重绝不提交到 Git。

```powershell
$env:ASR_LAB_ROOT = "<path-to-data-root>"
python scripts\download_models.py                 # 优先 ModelScope，失败回退 HTTPS
python scripts\download_models.py --check         # 仅校验本地文件
python scripts\download_models.py --source huggingface
python scripts\download_models.py --target "<model-dir>" --check
```

预期校验输出：`ok: true`，5 个必需文件均为 `ok: true`，`total_bytes` 等于 1621437328。下载器会跳过已完整的文件，通过 `.part` 文件续传，并只校验文件存在与 `model.bin` 的最小大小（1,500,000,000 字节），不校验密码学哈希。见 `docs/MODELS.md`。

## 快速开始（Windows x64）

### 1. 准备数据根目录并转换权重

```powershell
cd <repository>
$env:ASR_LAB_ROOT = (Join-Path (Get-Location) 'data')
python scripts\download_models.py --check
```

如果校验失败，去掉 `--check` 运行 `python scripts\download_models.py`。数据根目录包含三个子文件夹：`envs\whisper`（worker 解释器）、`models\faster-whisper-large-v3-turbo`（权重）与 `out`（服务临时输出）。

### 2. 安装 worker 与 bridge 依赖

```powershell
python -m venv "$env:ASR_LAB_ROOT\envs\whisper"
& "$env:ASR_LAB_ROOT\envs\whisper\Scripts\python.exe" -m pip install -r requirements\model.txt
python -m pip install -r requirements\service.txt
```

### 3. 运行单次自检

```powershell
$env:ASR_DEVICE = 'cpu'
python -X utf8 asr_lf_service.py --selftest --audio samples\en.mp3 --language en
```

或者使用辅助脚本：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\run_selftest.ps1 -LabRoot $env:ASR_LAB_ROOT -Audio samples\en.mp3 -Language en -Device cpu
```

运行成功会打印带 `"ok": true` 与转写文本的 JSON。首次调用要加载模型（典型 CPU 上约 7 到 10 秒），较慢的机器请预留最多 240 秒。

### 4. 启动常驻服务

```powershell
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -LabRoot $env:ASR_LAB_ROOT
powershell -ExecutionPolicy Bypass -File scripts\start_service.ps1 -Stop
```

如果 LingoFuse 原生 DLL 不在 `deploy\` 中，先运行 `scripts\fetch_runtime.ps1 -Source "<lingofuse>\Binary"`。原生 DLL 与可执行文件不存入 Git。

### 5. 构建并运行 Pascal CLI 演示

```powershell
Pascal Make 替代方案：`pmmake demos\pascal\pmmake.pms --build --mode=Release` 会生成/校正 `.lpi` 工程并通过 lazbuild 构建（Z 核心单元须位于全局 FPC 路径上；可执行文件名沿用 `.lpr` 基名）。

powershell -ExecutionPolicy Bypass -File scripts\build_pascal_demo.ps1 `
  -Fpc "<path-to-fpc.exe>" `
  -ZCoreDir "<path-to-Z.Core.pas-folder>" `
  -LingoFusePascalDir "<path-to-lingofuse-import-folder>"
.\demos\pascal\Binary\_1700_ZASR_Whisper_CLI.exe --auto
```

构建会把 `deploy\` 中的 4 个 LingoFuse 运行时 DLL 复制到可执行文件旁边。`--auto` 会启动服务、执行 10 项检查并停止服务。加 `--keep-service` 可保留常驻服务。用 `--transcribe --audio=<path> --language=<code>` 做单次自定义转写。运行 `--help` 或查看 `docs/DEMOS.md` 了解全部选项。

### 6. 运行 WebUI 与移动端网页演示

```powershell
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1
# 本机：http://127.0.0.1:8092/     同一局域网手机：http://<host-ip>:8092/
powershell -ExecutionPolicy Bypass -File demos\web\_1701_ZASR_Whisper_WebUI\start_web_demo.ps1 -Stop
```

脚本启动三个组件：`ipc:asr` 上的 `asr_lf_service.py`、`127.0.0.1:8082` 上的 LingoFuse HTTP Bridge、端口 8092 上的 WebUI 代理。打开 `/?demo=en` 会自动运行内置英文样例。

### 7. 运行音频文件批量演示

```powershell
python -X utf8 demos\file_batch\_1702_ZASR_Whisper_FileReader\transcribe_files.py --input samples --out-dir out_batch --language auto
```

批量演示需要 `127.0.0.1:8082` 上的 HTTP Bridge（由 WebUI 脚本启动），也可用 `--bridge` 指定地址。它接受单个音频文件或文件夹，并写出 JSON 报告与 Markdown 报告。

## 快速开始（Linux / macOS）

Python 服务、worker、下载器、WebUI 代理与批量客户端都是可移植的。随附 shell 辅助脚本：

```bash
export ASR_LAB_ROOT="$HOME/asr-lab"
python3 scripts/download_models.py
# 先在 $ASR_LAB_ROOT/envs/whisper 创建 worker 环境。
# 先把 liblingofuse.so 及其依赖库复制到 deploy/。
bash scripts/run_selftest.sh --audio samples/en.mp3 --language auto
bash scripts/start_service.sh
bash demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh
bash demos/web/_1701_ZASR_Whisper_WebUI/start_web_demo.sh --stop
```

本次发布未验证 Linux 与 macOS 的运行时行为。确切测试范围见 `PLATFORM_COMPATIBILITY.md`。

## 架构

```mermaid
flowchart LR
  P["Pascal CLI 1700"] -->|"LingoFuse ipc:asr (App ASR)"| S["asr_lf_service.py (Python 控制进程)"]
  W["WebUI 1701 (桌面 / 手机浏览器)"] --> H["serve_web_demo.py :8092"]
  F["文件批量 1702 (transcribe_files.py)"] -->|"POST /ASR/asr.transcribe"| B["LingoFuse HTTP Bridge :8082"]
  H -->|"POST /ASR/asr.transcribe"| B
  B --> S
  S --> C["worker whisper.py (envs/whisper + faster-whisper + CTranslate2，默认 CPU int8 / CUDA float32)"]
  C --> D["models/faster-whisper-large-v3-turbo (model.bin, config.json, tokenizer.json, vocabulary.json, preprocessor_config.json)"]
  C --> O["UTF-8 JSON 转写结果、语言、置信度、分段、耗时、RTF"]
```

## 仓库结构

- `asr_lf_service.py`：服务入口（`--info`、`--models`、`--selftest --audio`、常驻服务）。
- `src/zasr/`：服务配置、协议、worker 管理、LingoFuse 传输，以及唯一的 worker `workers/whisper.py`。
- `config/service.json`：`whisper-large-v3-turbo` 的服务配置；`device` 为 `auto`，`compute_type` 为 `auto`，`beam_size` 为 5，语言列表包含 100 种 Whisper 语言加 `auto`。
- `download_models.py`、`scripts/download_models.py`：模型下载器与校验器。
- `requirements/model.txt`：worker 依赖。`requirements/service.txt`：HTTP Bridge 与可选下载辅助。
- `vendor/lingofuse/`：随仓的 LingoFuse Python 绑定与 HTTP Bridge（MIT）。
- `clients/pascal/`：Pascal 客户端单元（`ASR.Types.pas`、`ASR.Json.pas`、`ASR.Protocol.pas`、`ASR.Client.pas`、`ASR.Service.Manager.pas` 及 LingoFuse 绑定）。
- `demos/pascal/_1700_ZASR_Whisper_CLI/`：Pascal CLI 演示源码；构建产物输出到 `demos/pascal/Binary/`，被 Git 忽略。
- `demos/web/_1701_ZASR_Whisper_WebUI/`：自适应 WebUI 与移动端网页演示（`index.html`、`serve_web_demo.py`、Windows 与 Unix 启动脚本）。
- `demos/file_batch/_1702_ZASR_Whisper_FileReader/`：音频文件批量转写演示（`transcribe_files.py`）。
- `demos/screenshots/`：真实运行的 JPG 截图，嵌在本 README 末尾。
- `samples/`：内置英文（`en.mp3`）与中文（`zh.mp3`）音频样例。
- `source-data/demo/`：CPU 检查、WebUI、批量报告与模型校验的脱敏真实运行证据。
- `scripts/`：模型下载、运行时获取、服务启动、自检、Pascal 构建与 Unix shell 辅助脚本。
- `docs/`：依赖、模型、演示、构建/运行与 API 文档。
- `LICENSES/`、`THIRD_PARTY_NOTICES.md`、`LICENSE`：许可与第三方声明。

## 服务行为与限制

- **LingoFuse API**：`asr.info`、`asr.health`、`asr.list_models`、`asr.list_languages`、`asr.transcribe`、`asr.ping`、`asr.bye`、`asr.shutdown`。完整请求与响应字段见 `docs/API.md`。
- **支持的音频**：WAV、MP3、FLAC 与 OGG 由 `soundfile` 在本地解码；`scipy` 重采样为 16 kHz 单声道。可选安装 `torchaudio` 可解码更多格式。AAC、M4A、WMA 与 WebM 会通过控制服务的扩展名检查，但除非安装了合适的后端，不保证能解码。16 kHz 单声道 WAV 是最稳妥的输入。
- **音频大小**：服务接受最大 256 MB 的文件；WebUI 上传代理接受最大 128 MB。
- **长音频**：faster-whisper 会自动按 30 秒窗口处理长录音，但 CPU 转写时间线性增长。交互演示请使用 GPU，或把长录音切成较短文件。
- **ITN 开关**：`use_itn` 为与其他 zASR 后端保持 API 兼容而接受。Whisper 直接输出带标点的文本，因此该开关不改变解码；响应中会回显。
- **上下文与热词透传**：`context`（或 `prompt`）变为 `initial_prompt`；`hotwords` 变为 `hotwords`。两者均为可选，默认空。
- **情感与事件字段**：返回空字符串，因为 Whisper 不产生情感或音频事件标签。WebUI 改为显示计算类型与语言置信度。
- **网络**：安装权重后转写完全离线。下载器与 WebUI 服务器只在 localhost 上监听，除非用户为了手机演示把 WebUI 开放到局域网。

## 文档

- `docs/DEPENDENCIES.md`：Python 版本、包列表、CPU 与 CUDA 配置以及故障排查。
- `docs/MODELS.md`：模型仓库、文件、大小、下载、校验与许可。
- `docs/DEMOS.md`：演示 1700、1701、1702 的启动与验证。
- `docs/BUILD_AND_RUN.md`：从零构建、启动服务与编译 Pascal 演示。
- `docs/API.md`：LingoFuse API、错误码以及 HTTP Bridge / WebUI 路由。
- `PLATFORM_COMPATIBILITY.md`：已验证的平台与编译器范围。
- `demos/pascal/LEDGER.md`：演示编号与归属台账。

## 许可

- 本仓库原创代码与文档：Apache-2.0，见 `LICENSE`。
- 第三方源码、模型权重与依赖许可：见 `THIRD_PARTY_NOTICES.md` 与 `LICENSES/`。
- 模型权重：MIT；faster-whisper：MIT；OpenAI Whisper：MIT；CTranslate2：MIT；LingoFuse：MIT；Flask：BSD-3-Clause。

## 演示截图

### 1700 · Pascal CLI 自检（`10/10 PASS`，CPU）

![Pascal CLI 10/10 全部通过](demos/screenshots/1700_pascal_cli.jpg)

### 1701 · WebUI 桌面端（LingoFuse HTTP Bridge 转发至 ipc:asr）

![WebUI 桌面端](demos/screenshots/1701_webui_desktop.jpg)

### 1701 · WebUI 窄屏 / 移动端布局

![WebUI 移动端](demos/screenshots/1701_webui_mobile.jpg)

### 1702 · 音频文件批量转写演示

![文件批量演示](demos/screenshots/1702_file_batch.jpg)

## 授权与法律风险自评清单

> 本清单为工程自评，不构成法律意见，也不构成权利无瑕疵担保；使用或分发前请阅读根 `LICENSE`、`THIRD_PARTY_NOTICES.md` 与 `LICENSES/`。

- **根许可**：Apache-2.0（见根目录 `LICENSE`）；第三方组件保留其原许可。
- **源码再分发**：保留根 `LICENSE`、版权声明、源文件头归属与第三方许可提示；修改第三方文件须保留原声明并注明修改。
- **二进制与模型分发**：随包附带本仓库的许可与第三方声明；若 Release 附件包含第三方库/模型，按上游要求附带其许可全文与归属。
- **商业/闭源分发**：逐项核对根许可与每个第三方许可的署名、源码提供、专利与再分发义务。
- **专利与标准**：如涉及编解码、算法、模型或行业标准，仓库许可不授予专利许可，商业分发前自行做 FTO/专利评估。
- **无担保**：软件按“现状”提供，不附带适销性、特定用途适用性或不侵权担保，使用风险自担。
- **结论**：如不能接受上述任一残余风险，请先替换相关组件、取得授权或停止使用/分发。

<!-- ZMODELS:START -->
## 可用大模型（ModelScope PassByYou888）

本项目的本地大模型由 [PassByYou888](https://www.modelscope.cn/organization/PassByYou888) 托管在 ModelScope，共 15 个适用模型；每个模型在本项目中的作用、原始发源地（上游）、许可与下载命令见 [MODELS.md](MODELS.md)，网站存档见 [zpascal.net/models.html](https://zpascal.net/models.html)。

适用模型：`campplus-3dspeaker-16k`、`frcrn-ans-cirm-16k`、`emotion2vec-plus-large`、`zipformer-audio-tagging`、`dolphin-cn-dialect-base`、`dolphin-small`、`tele-speech-asr1.0-base`、`seaco-paraformer-large`、`belle-whisper-large-v3-turbo-zh-ct2`、`glm-asr-nano-2512`、`dolphin-cn-dialect-small`、`chinese-wav2vec2-base`、`speech-eres2netv2-sv-zh-cn-16k`、`speech-campplus-speaker-diarization-common`、`tele-speech-asr1.0-large-kespeech`
<!-- ZMODELS:END -->
