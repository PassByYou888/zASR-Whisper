# zASR-Whisper（zASR 系列（7 个 ASR 后端仓）） 可用大模型（ModelScope PassByYou888）

> 仓库：https://github.com/PassByYou888/zASR-Whisper ｜ 更新：2026-12-26 ｜ 适用模型：15 个
>
> 本文件由 Z 系通用大模型库存档同一数据源（zmodels.json）生成。网站存档：https://zpascal.net/models.html ｜ ModelScope 总档案：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive

## 怎么用这份清单

- 本项目需要的大模型全部由 PassByYou888 托管在 ModelScope；下面逐个写明「在本项目中的作用」「原始发源地（上游）」「许可」与「下载命令」。
- 每个模型仓根目录的 ARCHIVE.md 是同一份单模型存档；总档案数据集为 PassByYou888/z-model-library-archive。
- 模型是可选后端 / 候选能力，本项目代码不强制绑定某一个模型；默认与候选口径见各条作用说明。

## 模型快速索引

- `campplus-3dspeaker-16k` — 声纹识别（28.0 MiB）
- `frcrn-ans-cirm-16k` — 语音增强（55.3 MiB）
- `emotion2vec-plus-large` — 语音情感识别（1.81 GiB）
- `zipformer-audio-tagging` — 音频事件识别（65.2 MiB）
- `dolphin-cn-dialect-base` — 语音转文字（426.7 MiB）
- `dolphin-small` — 语音转文字（1.39 GiB）
- `tele-speech-asr1.0-base` — 语音转文字（1.34 GiB）
- `seaco-paraformer-large` — 语音转文字（951.9 MiB）
- `belle-whisper-large-v3-turbo-zh-ct2` — 语音转文字（779.9 MiB）
- `glm-asr-nano-2512` — 语音转文字（4.21 GiB）
- `dolphin-cn-dialect-small` — 语音转文字（1.65 GiB）
- `chinese-wav2vec2-base` — 语音表征（1.77 GiB）
- `speech-eres2netv2-sv-zh-cn-16k` — 声纹识别（68.4 MiB）
- `speech-campplus-speaker-diarization-common` — 说话人日志（310.5 MiB）
- `tele-speech-asr1.0-large-kespeech` — 语音转文字（3.55 GiB）

## 模型清单与在本项目中的作用

### 1. CAM++ 3D-Speaker 16k（中文说话人声纹嵌入）

- ModelScope 仓库：[PassByYou888/campplus-3dspeaker-16k](https://www.modelscope.cn/models/PassByYou888/campplus-3dspeaker-16k)
- 在本项目的作用：会议 / 访谈 / 通话的多说话人分离（diarization）与说话人标签“谁在说什么”；VAD 切段后的声纹聚类后处理（配套使用）
- 模型作用（通用）：中文说话人声纹嵌入模型（CAM++，约 7.2M 参数）：16k 单声道音频 → 192 维声纹向量，两段音频余弦相似度即说话人相似度；中文场景声纹确认与说话人聚类。
- 任务类型 / 批次：声纹识别（Speaker Verification） · 第 2 批 · 2 个文件 · 28.0 MiB
- 原始发源地（上游）：iic/speech_campplus_sv_zh-cn_3dspeaker_16k — https://www.modelscope.cn/models/iic/speech_campplus_sv_zh-cn_3dspeaker_16k
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/campplus-3dspeaker-16k --local_dir ./models/campplus-3dspeaker-16k`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/campplus-3dspeaker-16k ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/campplus-3dspeaker-16k.md

### 2. FRCRN 语音降噪 16k（单麦含噪语音增强）

- ModelScope 仓库：[PassByYou888/frcrn-ans-cirm-16k](https://www.modelscope.cn/models/PassByYou888/frcrn-ans-cirm-16k)
- 在本项目的作用：识别前对含噪 16k 录音降噪增强，提升嘈杂环境字准率
- 模型作用（通用）：单麦克风 16k 采样率语音降噪 / 语音增强模型（FRCRN，CIRM 复数掩蔽目标）：输入含噪 wav，输出去噪后 wav；约 58 MB，CPU 可跑，适合放在 ASR 之前做前处理。
- 任务类型 / 批次：语音增强（Speech Enhancement） · 第 3 批 · 2 个文件 · 55.3 MiB
- 原始发源地（上游）：iic/speech_frcrn_ans_cirm_16k（FRCRN 语音降噪-单麦-16k） — https://www.modelscope.cn/models/iic/speech_frcrn_ans_cirm_16k
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/frcrn-ans-cirm-16k --local_dir ./models/frcrn-ans-cirm-16k`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/frcrn-ans-cirm-16k ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/frcrn-ans-cirm-16k.md

### 3. emotion2vec+ large（中文语音情感识别基座）

- ModelScope 仓库：[PassByYou888/emotion2vec-plus-large](https://www.modelscope.cn/models/PassByYou888/emotion2vec-plus-large)
- 在本项目的作用：会议、访谈、客服录音的情绪轨迹分析（与 campplus-3dspeaker-16k 声纹、ASR 串接）
- 模型作用（通用）：通用语音情感识别大模型（emotion2vec+ large，约 300M 参数）：输入一段语音，输出情感类别（愤怒 / 厌恶 / 恐惧 / 开心 / 中立 / 悲伤 / 惊讶 / 其他 / 未知 等 9 类）与置信度，并可导出情感嵌入；同时支持中英文语音。
- 任务类型 / 批次：语音情感识别（Speech Emotion Recognition） · 第 3 批 · 4 个文件 · 1.81 GiB
- 原始发源地（上游）：iic/emotion2vec_plus_large（emotion2vec+ large 语音情感识别基座模型） — https://www.modelscope.cn/models/iic/emotion2vec_plus_large
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/emotion2vec-plus-large --local_dir ./models/emotion2vec-plus-large`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/emotion2vec-plus-large ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/emotion2vec-plus-large.md

### 4. Zipformer Audio Tagging（AudioSet 527 类音频事件识别）

- ModelScope 仓库：[PassByYou888/zipformer-audio-tagging](https://www.modelscope.cn/models/PassByYou888/zipformer-audio-tagging)
- 在本项目的作用：会议 / 访谈环境声事件识别（掌声、笑声、铃声、音乐等），给转写稿与纪要打事件标签
- 模型作用（通用）：基于 Zipformer 的音频事件识别模型（AudioSet 527 类）：输入任意长度音频，输出 Top-K 事件标签及置信度；提供 model.int8.onnx（65 MiB，CPU 快）与 class_labels_indices.csv 标签表。
- 任务类型 / 批次：音频事件识别（Audio Event Tagging） · 第 3 批 · 2 个文件 · 65.2 MiB
- 原始发源地（上游）：k2-fsa/sherpa-onnx-zipformer-audio-tagging-2024-04-09 — https://www.modelscope.cn/models/k2-fsa/sherpa-onnx-zipformer-audio-tagging-2024-04-09
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/zipformer-audio-tagging --local_dir ./models/zipformer-audio-tagging`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/zipformer-audio-tagging ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/zipformer-audio-tagging.md

### 5. Dolphin-CN-Dialect-base 中文方言语音识别

- ModelScope 仓库：[PassByYou888/dolphin-cn-dialect-base](https://www.modelscope.cn/models/PassByYou888/dolphin-cn-dialect-base)
- 在本项目的作用：中文 21 方言 + 热词的离线转写后端（新模型，需自测）
- 模型作用（通用）：Dataocean AI 与清华 2026 年发布（arXiv:2605.08961）的 Dolphin-CN-Dialect 轻量档 base（约 427 MiB）：面向中文 21 种方言与口音，支持热词定制，补 Z 系方言中文 ASR 的空白。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 4 批 · 5 个文件 · 426.7 MiB
- 原始发源地（上游）：DataoceanAI/Dolphin-CN-Dialect-base — https://www.modelscope.cn/models/DataoceanAI/Dolphin-CN-Dialect-base
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/dolphin-cn-dialect-base --local_dir ./models/dolphin-cn-dialect-base`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/dolphin-cn-dialect-base ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/dolphin-cn-dialect-base.md

### 6. Dolphin-small 东方多语 + 中文方言语音识别

- ModelScope 仓库：[PassByYou888/dolphin-small](https://www.modelscope.cn/models/PassByYou888/dolphin-small)
- 在本项目的作用：东方多语与中文方言的统一 ASR 后端候选
- 模型作用（通用）：Dolphin 多语多任务 ASR 的 small 档（arXiv:2503.20212，约 1.42 GiB）：支持东亚 / 南亚 / 东南亚 / 中东 40 种东方语言与 22 种中文方言，带标点与语种 / 地区提示。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 4 批 · 7 个文件 · 1.39 GiB
- 原始发源地（上游）：DataoceanAI/Dolphin-small — https://www.modelscope.cn/models/DataoceanAI/Dolphin-small
- 许可：Apache-2.0（上游 HF 仓 DataoceanAI/Dolphin-small 标注 apache-2.0；ModelScope 许可字段为空，按上游口径填写）（可商用）
- 许可注意：本仓许可按上游 HF 仓 DataoceanAI/Dolphin-small 的 apache-2.0 填写（ModelScope 元数据 License 字段为空）。商用前请再核对 Dataocean AI 官方仓库。
- 下载：`modelscope download --model PassByYou888/dolphin-small --local_dir ./models/dolphin-small`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/dolphin-small ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/dolphin-small.md

### 7. TeleSpeech-ASR1.0-base 方言语音识别

- ModelScope 仓库：[PassByYou888/tele-speech-asr1.0-base](https://www.modelscope.cn/models/PassByYou888/tele-speech-asr1.0-base)
- 在本项目的作用：30 方言的中文语音转写后端候选（fairseq 体系，需自测）
- 模型作用（通用）：中国电信 TeleAI 星辰语音大模型 1.0 的 base 档（约 1.34 GiB）：30 万小时无标注多方言预训练，支持粤语、上海话、四川话、温州话等 30 种方言；本仓只取 base.pt 轻量档，未收 large 与 kespeech 档。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 4 批 · 3 个文件 · 1.34 GiB
- 原始发源地（上游）：TeleAI/TeleSpeech-ASR1.0 — https://www.modelscope.cn/models/TeleAI/TeleSpeech-ASR1.0
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/tele-speech-asr1.0-base --local_dir ./models/tele-speech-asr1.0-base`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/tele-speech-asr1.0-base ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/tele-speech-asr1.0-base.md

### 8. Seaco-Paraformer-large 中文热词语音识别

- ModelScope 仓库：[PassByYou888/seaco-paraformer-large](https://www.modelscope.cn/models/PassByYou888/seaco-paraformer-large)
- 在本项目的作用：热词定制普通话转写后端（术语 / 人名 / 专有名词密集场景）
- 模型作用（通用）：FunASR Seaco-Paraformer-large（约 944 MiB）：5 万小时工业级普通话数据训练，支持热词定制（人名、术语、专有名词）与上下文偏置；补 zASR 已有 Paraformer-GGUF 之外的官方 PyTorch 大档热词 ASR。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 4 批 · 6 个文件 · 951.9 MiB
- 原始发源地（上游）：iic/speech_seaco_paraformer_large_asr_nat-zh-cn-16k-common-vocab8404-pytorch — https://www.modelscope.cn/models/iic/speech_seaco_paraformer_large_asr_nat-zh-cn-16k-common-vocab8404-pytorch
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/seaco-paraformer-large --local_dir ./models/seaco-paraformer-large`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/seaco-paraformer-large ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/seaco-paraformer-large.md

### 9. Belle-Whisper-large-v3-turbo-zh CT2 int8 中文语音识别

- ModelScope 仓库：[PassByYou888/belle-whisper-large-v3-turbo-zh-ct2](https://www.modelscope.cn/models/PassByYou888/belle-whisper-large-v3-turbo-zh-ct2)
- 在本项目的作用：中文优先的 Whisper 系转写后端（faster-whisper 兼容）
- 模型作用（通用）：BELLE-2 中文增强 Whisper-large-v3-turbo（公开评测中文 CER 显著优于原始 turbo）的 faster-whisper CTranslate2 int8 版本（约 780 MiB）：CPU 即可跑，补 Z 系“专攻中文识别的 Whisper 权重”。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 4 批 · 5 个文件 · 779.9 MiB
- 原始发源地（上游）：wolfofbackstreet/faster-whisper-belle-whisper-large-v3-turbo-zh-ct2-int8（基座 BELLE-2/Belle-whisper-large-v3-turbo-zh） — https://huggingface.co/wolfofbackstreet/faster-whisper-belle-whisper-large-v3-turbo-zh-ct2-int8
- 许可：Apache-2.0（基座 BELLE-whisper-large-v3-turbo-zh 为 Apache-2.0，转换仓同标注）（可商用）
- 下载：`modelscope download --model PassByYou888/belle-whisper-large-v3-turbo-zh-ct2 --local_dir ./models/belle-whisper-large-v3-turbo-zh-ct2`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/belle-whisper-large-v3-turbo-zh-ct2 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/belle-whisper-large-v3-turbo-zh-ct2.md

### 10. GLM-ASR-Nano-2512 中英粤方言语音识别

- ModelScope 仓库：[PassByYou888/glm-asr-nano-2512](https://www.modelscope.cn/models/PassByYou888/glm-asr-nano-2512)
- 在本项目的作用：高精度中英粤与低音量语音转写后端（新模型，需自测）
- 模型作用（通用）：智谱开源的 1.5B 语音识别模型（约 4.21 GiB）：中英双语，重点优化粤语等方言与低音量/耳语场景；中文基准表现强，补 zASR 高精度中文 ASR 大档。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 5 批 · 7 个文件 · 4.21 GiB
- 原始发源地（上游）：ZhipuAI/GLM-ASR-Nano-2512（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/ZhipuAI/GLM-ASR-Nano-2512
- 许可：MIT（可商用）
- 下载：`modelscope download --model PassByYou888/glm-asr-nano-2512 --local_dir ./models/glm-asr-nano-2512`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/glm-asr-nano-2512 ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/glm-asr-nano-2512.md

### 11. Dolphin-CN-Dialect-small 中文 22 方言轻量识别

- ModelScope 仓库：[PassByYou888/dolphin-cn-dialect-small](https://www.modelscope.cn/models/PassByYou888/dolphin-cn-dialect-small)
- 在本项目的作用：中文 22 方言端侧轻量 ASR 后端候选
- 模型作用（通用）：Dataocean AI 与清华 Dolphin-CN-Dialect 轻量档（约 1.65 GiB）：普通话 + 22 种中文方言，支持流式/非流式、热词偏置与多语继承，补方言 ASR 端侧轻量档（base 档已在库）。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 5 批 · 4 个文件 · 1.65 GiB
- 原始发源地（上游）：DataoceanAI/Dolphin-CN-Dialect-small（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/DataoceanAI/Dolphin-CN-Dialect-small
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/dolphin-cn-dialect-small --local_dir ./models/dolphin-cn-dialect-small`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/dolphin-cn-dialect-small ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/dolphin-cn-dialect-small.md

### 12. Chinese-Wav2Vec2-Base 中文语音表征

- ModelScope 仓库：[PassByYou888/chinese-wav2vec2-base](https://www.modelscope.cn/models/PassByYou888/chinese-wav2vec2-base)
- 在本项目的作用：中文语音表征/微调底座候选（非开箱 ASR）
- 模型作用（通用）：腾讯游戏多媒体开源的中文自监督语音表征模型（约 1.77 GiB）：在 10k 小时 WenetSpeech L 上预训练，含 HuggingFace 与 Fairseq 两种权重；需微调后用于 ASR/说话人任务，补中文语音基础底座空白。
- 任务类型 / 批次：语音表征（Speech Representation） · 第 5 批 · 5 个文件 · 1.77 GiB
- 原始发源地（上游）：TencentGameMate/chinese-wav2vec2-base（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/TencentGameMate/chinese-wav2vec2-base
- 许可：MIT（可商用）
- 下载：`modelscope download --model PassByYou888/chinese-wav2vec2-base --local_dir ./models/chinese-wav2vec2-base`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/chinese-wav2vec2-base ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/chinese-wav2vec2-base.md

### 13. ERes2NetV2 中文说话人确认 16k

- ModelScope 仓库：[PassByYou888/speech-eres2netv2-sv-zh-cn-16k](https://www.modelscope.cn/models/PassByYou888/speech-eres2netv2-sv-zh-cn-16k)
- 在本项目的作用：短时说话人声纹确认与聚类后端
- 模型作用（通用）：阿里达摩院 3D-Speaker ERes2NetV2 中文通用说话人确认模型（约 68.4 MiB）：增强短时说话人识别，输入 16k 音频输出说话人嵌入；与 CAM++ 3D-Speaker 互补，用于声纹核验与聚类。
- 任务类型 / 批次：声纹识别（Speaker Verification） · 第 5 批 · 1 个文件 · 68.4 MiB
- 原始发源地（上游）：iic/speech_eres2netv2_sv_zh-cn_16k-common（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/iic/speech_eres2netv2_sv_zh-cn_16k-common
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/speech-eres2netv2-sv-zh-cn-16k --local_dir ./models/speech-eres2netv2-sv-zh-cn-16k`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/speech-eres2netv2-sv-zh-cn-16k ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/speech-eres2netv2-sv-zh-cn-16k.md

### 14. CAM++ 说话人日志（多人对话角色区分）

- ModelScope 仓库：[PassByYou888/speech-campplus-speaker-diarization-common](https://www.modelscope.cn/models/PassByYou888/speech-campplus-speaker-diarization-common)
- 在本项目的作用：会议/访谈/通话多说话人分离与“谁在说什么”后处理
- 模型作用（通用）：阿里达摩院 CAM++ 说话人日志系统（约 325 MiB）：VAD + 分段 + CAM++ 声纹 + 聚类，自动识别对话人数并输出说话人时间段；附 ONNX 人脸/主动说话人检测组件，适合会议、客服、采访等多说话人场景。
- 任务类型 / 批次：说话人日志（Speaker Diarization） · 第 5 批 · 5 个文件 · 310.5 MiB
- 原始发源地（上游）：iic/speech_campplus_speaker-diarization_common（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/iic/speech_campplus_speaker-diarization_common
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/speech-campplus-speaker-diarization-common --local_dir ./models/speech-campplus-speaker-diarization-common`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/speech-campplus-speaker-diarization-common ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/speech-campplus-speaker-diarization-common.md

### 15. TeleSpeech-ASR1.0-Large-KeSpeech 中文方言微调

- ModelScope 仓库：[PassByYou888/tele-speech-asr1.0-large-kespeech](https://www.modelscope.cn/models/PassByYou888/tele-speech-asr1.0-large-kespeech)
- 在本项目的作用：KeSpeech 8 种中文方言高精度转写后端（fairseq 体系，需自测）
- 模型作用（通用）：中国电信 TeleAI 星辰语音 1.0 的 large 档 KeSpeech 微调模型（约 3.55 GiB）：在 0.3B 预训练底座上用 KeSpeech 8 种中文方言有监督微调，可直接做方言 ASR；base 档已在库，本仓补 large 微调档。
- 任务类型 / 批次：语音转文字（Speech-to-Text (ASR)） · 第 5 批 · 2 个文件 · 3.55 GiB
- 原始发源地（上游）：TeleAI/TeleSpeech-ASR1.0（ModelScope 上游官方 / 镜像仓） — https://www.modelscope.cn/models/TeleAI/TeleSpeech-ASR1.0
- 许可：Apache-2.0（可商用）
- 下载：`modelscope download --model PassByYou888/tele-speech-asr1.0-large-kespeech --local_dir ./models/tele-speech-asr1.0-large-kespeech`
- 单模型存档：https://www.modelscope.cn/models/PassByYou888/tele-speech-asr1.0-large-kespeech ｜ 模型仓 ARCHIVE.md ｜ 总档案 models/tele-speech-asr1.0-large-kespeech.md

## 相关链接

- 网站存档（可搜索、按任务与项目筛选）：https://zpascal.net/models.html
- ModelScope 总档案（数据集）：https://www.modelscope.cn/datasets/PassByYou888/z-model-library-archive
- ModelScope 组织主页：https://www.modelscope.cn/organization/PassByYou888
