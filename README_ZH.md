# Freefall 汉化版（简体中文）

> **说明**：本项目是开源项目 [walidboulanouar/freefall](https://github.com/walidboulanouar/freefall)（MIT License）的**非官方简体中文汉化分支**，基于上游 `v0.3.1` 构建，仅针对 macOS 客户端界面与中文语音默认体验进行了本地化修改，核心协议与上游完全一致。
>
> - 上游官方仓库：[https://github.com/walidboulanouar/freefall](https://github.com/walidboulanouar/freefall)
> - 英文原版文档：[README.md](README.md)

---

## 本汉化版做了什么

- **macOS 客户端全量简体中文汉化**（共修改 `app/Sources` 与 `Info.plist` 等 47 个文件）：
  - 首次引导流程（数据共享说明、权限授权、模型/账号检测、语音设置、快速体验）
  - 菜单栏弹窗、设置面板（通用、模型、语音、快捷键、安全、隐私、任务记忆、关于）
  - 历史记录与六阶段耗时拆解（识屏 / 传输 / 推理 / 派发 / 响应 / 校验）
  - 悬浮小伙伴状态条、确认弹窗（取消 / 立即执行）与系统权限弹窗文案
  - 对齐 macOS 27.3+ 的简体中文系统权限名称（**系统与 App 保护覆盖** / **录屏与系统录音**）
- **中文语音默认体验优化**：
  - 语音识别默认语言改为 **中文（`zh`）**，并将「中文」置顶到语言列表前列
  - 本地离线语音模型默认推荐由仅支持欧洲语言的 `Parakeet v3` 改为支持中文的 **`Whisper Turbo`**，并在模型列表中明确标注不含中文的模型
- **保持与上游协议 100% 兼容**：
  - 保留所有与 Python 后端通信的英文协议标识符、`UserDefaults` 键名与安全脱敏标记，不影响任何后端逻辑或上游能力

---

## 从源码编译与安装（macOS Apple Silicon）

环境要求：
- macOS 14+（Apple Silicon）
- Xcode Command Line Tools（`xcode-select --install`，无需完整 Xcode）
- Python 3.11+（如需启用**本地免费离线语音 Whisper**，建议使用 **Python 3.12 或 3.13** + [uv](https://docs.astral.sh/uv/)）

### 1. 克隆仓库并安装 Python 后端

```bash
git clone https://github.com/melody240/freefall-zh.git
cd freefall-zh
```

**基础安装（打字控制 / 云端语音）：**

```bash
./scripts/install.sh --no-app
```

**如需内置本地离线中文语音（Whisper Turbo，免 API Key）：**

```bash
uv venv --python 3.13 .venv
uv pip install --python .venv/bin/python -e '.[local-stt]'
```

### 2. 编译并安装 macOS 客户端

推荐使用 `FREEFALL_SIGNING=stable` 进行本地稳定签名，这样后续重新编译时 macOS 隐私权限不会掉：

```bash
FREEFALL_SIGNING=stable ./app/scripts/bundle.sh
rm -rf /Applications/Freefall.app
cp -R app/build/Freefall.app /Applications/Freefall.app
rm -rf app/build/Freefall.app
open /Applications/Freefall.app
```

> 也可以在 `app/scripts/bundle.sh` 之前运行 `make ci-swift-lint` 检查代码规范。

---

## 常见问题

### 1. 明明给了录屏或控制权限，Freefall 还是一直提示未授权？
如果此前安装过上游官方版或其他签名的 Freefall，macOS 隐私列表里的旧记录仍绑定着旧代码签名，只拨开关不会生效。清理旧缓存后重新授权即可：

```bash
tccutil reset All ai.freefall.app
```

然后重新在「系统设置 → 隐私与安全性 → **录屏与系统录音**」和「**系统与 App 保护覆盖**（旧版 macOS 为辅助功能）」中开启 `Freefall.app`，并**完全退出再重新打开**应用。

### 2. 接管模式下发完指令几秒就自己停了？
Freefall 内置**碰鼠标/键盘即停手**的安全防抢控机制：指令发出后模型思考期间（通常 3–8 秒），只要移动触控板/鼠标或按键就会立刻中断任务。建议开启「悬浮小伙伴」观察当前状态（思考中 / 执行中），发完指令后稍等几秒再看它操作。

### 3. 模型与 API 配置
- **ChatGPT 订阅（免 API Key）**：若本机已登录 Codex CLI（`codex login`），Freefall 会自动识别并选用 `ChatGPT 订阅`。
- **OpenAI / Gemini / Anthropic / DeepSeek / OpenRouter / 本地 Ollama**：在「设置 → 模型」中填入对应 API Key（存于系统钥匙串），或在 `~/.config/freefall/config.toml` 配置自定义兼容网关。
- **Live 实时语音对话**：当前需要配置 `GEMINI_API_KEY`（Gemini Live API）。

---

## 开源协议

遵循上游 [MIT License](LICENSE)。Copyright (c) 2026 Freefall contributors.
