import FreefallClient
import FreefallCore
import SwiftUI

/// Settings: 700 x 520, sidebar + grouped forms.
struct SettingsView: View {
    enum Pane: String, CaseIterable, Identifiable {
        case general = "General", voice = "Voice", models = "Models", safety = "Safety", shortcuts = "Shortcuts", privacy = "Privacy", about = "About"
        var id: String { rawValue }
        var title: String {
            switch self {
            case .general: return "通用"
            case .voice: return "语音"
            case .models: return "模型与密钥"
            case .safety: return "安全"
            case .shortcuts: return "快捷键"
            case .privacy: return "隐私与权限"
            case .about: return "关于"
            }
        }
        var icon: (String, Color) {
            switch self {
            case .general: return ("gearshape.fill", .gray)
            case .voice: return ("mic.fill", P.canopy)
            case .models: return ("cpu", P.sky)
            case .safety: return ("shield.fill", P.hold)
            case .shortcuts: return ("command", .gray)
            case .privacy: return ("lock.fill", P.landed)
            case .about: return ("info", .gray)
            }
        }
    }

    @ObservedObject var state: AppState
    @ViewState var pane: Pane? = .general
    @StateObject var mic = MicrophonePermission()
    @StateObject var appNotes = AppNotesModel()
    @ViewState var reportNote: String?
    @ViewState var noteApp = ""
    @ViewState var noteText = ""
    /// The app whose notes Remove is about to delete (asks first).
    @ViewState var removeNotesApp: String?

    var body: some View {
        NavigationSplitView {
            List(Pane.allCases, selection: $pane) { p in
                Label {
                    Text(p.title).font(T.body)
                } icon: {
                    Image(systemName: p.icon.0).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 5).fill(p.icon.1.opacity(0.85)))
                }
                .tag(p)
            }
            .navigationSplitViewColumnWidth(170)
        } detail: {
            Group {
                switch pane ?? .general {
                case .general: general
                case .models: models
                case .safety: safety
                case .privacy: privacy
                case .shortcuts: shortcuts
                case .voice: voice
                case .about: about
                }
            }
            .formStyle(.grouped)
            .toggleStyle(CanopySwitch())
            .safeAreaInset(edge: .top, spacing: 0) {
                Text((pane ?? .general).title).font(T.title).foregroundStyle(P.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 14)
            }
        }
        .tint(P.canopy)
        .frame(width: 700, height: 520)
    }

    var general: some View {
        Form {
            Section(header: FormHeader("行为")) {
                LabeledContent("运行模式") {
                    ModeSegments(mode: $state.mode, driveAllowed: state.driveConsent).frame(width: 320)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("执行节奏").accessibilityHidden(true)
                        Spacer()
                        Text("稳健").font(T.caption).foregroundStyle(P.ink3)
                        Slider(value: $state.speed, in: 0...1, step: 0.5).frame(width: 150)
                            .accessibilityLabel("执行节奏")
                        Text("快速").font(T.caption).foregroundStyle(P.ink3)
                    }
                    Text("稳健模式会在每一步操作后等待画面稳定再继续。").font(T.callout).foregroundStyle(P.ink2)
                }
                Toggle("显示桌面悬浮伴侣", isOn: $state.showBuddy)
                Toggle("空闲时跟随鼠标指针", isOn: $state.followCursor)
            }
            Section(header: FormHeader("屏幕标注与画笔")) {
                Toggle(isOn: $state.drawingOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("允许 Freefall 在屏幕上绘制标注")
                        Text("支持方框、箭头、编号步骤、提示便签与文字回复。按 Esc 清空全部，点击单个标注可将其关闭。")
                            .font(T.callout).foregroundStyle(P.ink2)
                    }
                }
                Toggle(isOn: $state.drawingsVisible) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("让模型也能看到自己画的标注")
                        Text("开启后截图会包含标注图层，便于模型核对标注位置；隐私模式下始终不包含。")
                            .font(T.callout).foregroundStyle(P.ink2)
                    }
                }
                Picker("伴侣飞行速度", selection: $state.cursorSpeed) {
                    Text("慢").tag(Theme.Buddy.Speed.slow)
                    Text("标准").tag(Theme.Buddy.Speed.normal)
                    Text("快").tag(Theme.Buddy.Speed.fast)
                }
                .pickerStyle(.segmented)
            }
            startupSection
            safetySection
            brainSection
            Section(header: FormHeader("初始化")) {
                LabeledContent("新手引导") {
                    Button("重新运行新手引导") { state.runOnboarding() }
                        .accessibilityHint("从头打开首次设置向导，保留现有设置与授权记录。")
                }
            }
        }
    }

    var safetySection: some View {
        Section(header: FormHeader("安全防护")) {
            Toggle(isOn: $state.confirmRisky) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("在发送、删除、付款或输入密码前先询问")
                    Text("关闭后：仅在退出应用或关闭窗口/标签页前询问确认。").font(T.callout).foregroundStyle(P.ink2)
                }
            }
            Stepper(value: $state.countdown, in: 1...10) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack { Text("确认倒计时"); Spacer(); Text("\(state.countdown) 秒").font(T.mono.monospacedDigit()).foregroundStyle(P.ink2) }
                    Text("确认胶囊等待的秒数。若未点击「立即执行」，超时将自动取消操作。").font(T.callout).foregroundStyle(P.ink2)
                }
            }
            Toggle(isOn: $state.driveConsent) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("允许接管模式（Drive）")
                    Text("接管模式会操作你的真实鼠标和键盘。连按两下 Esc 可随时急停。").font(T.callout).foregroundStyle(P.ink2)
                }
            }
            LabeledContent("急停快捷键") { Text("连按两下 Esc（始终生效）").foregroundStyle(P.ink2) }
            VStack(alignment: .leading, spacing: 4) {
                Picker("鼠标接管灵敏度", selection: $state.pointerTolerance) {
                    ForEach(PointerTolerance.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Text(state.pointerTolerance.note + " 适用于接管与预演模式。").font(T.callout).foregroundStyle(P.ink2)
            }
        }
    }

    var brainSection: some View {
        Section(header: FormHeader("后台引擎（Brain）")) {
            LabeledContent("引擎地址") {
                HStack(spacing: 8) {
                    statusDot
                    TextField("", text: $state.brainURL).font(T.mono).textFieldStyle(.roundedBorder).frame(width: 230)
                    if state.offersRetry { Button("重试") { state.connect() } }
                }
            }
            if let note = state.brainNote {
                Text(note).font(T.callout).foregroundStyle(P.ink2).textSelection(.enabled)
            }
            Toggle(isOn: $state.autoStartBrain) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("自动启动本地引擎")
                    Text("当本机引擎地址无响应时，Freefall 会自动使用你所选的模型与密钥拉起内置引擎。")
                        .font(T.callout).foregroundStyle(P.ink2)
                }
            }
            LabeledContent("服务商与模型") {
                HStack {
                    Picker("", selection: Binding(get: { state.provider }, set: { name in
                        state.provider = name
                        state.model = ModelChoice.preselectedModel(provider: name)
                        state.brainSettingsChanged()
                    })) {
                        ForEach(BrainLaunch.providers, id: \.name) { Text($0.displayName).tag($0.name) }
                    }.labelsHidden().frame(width: 118)
                    TextField("", text: $state.model).font(T.mono).textFieldStyle(.roundedBorder).frame(width: 130)
                        .onSubmit { state.brainSettingsChanged() }
                }
            }
            ModelPicksNote(provider: state.provider, model: state.model)
            ChatGPTPlanRow(state: state)
        }
    }

    var statusDot: some View {
        let (text, color): (String, Color) = {
            switch state.status {
            case .connected: return ("已连接", P.landed)
            case .connecting: return ("连接中", P.hold)
            case .unreachable: return ("无法连接", P.cutaway)
            case .off: return ("未连接", P.ink3)
            }
        }()
        return HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text).font(T.caption).foregroundStyle(P.ink2)
        }
    }

    @ViewState var keyDraft = KeychainDraft()
    @ViewState var keyAccount = "OPENAI_API_KEY"

    var models: some View {
        Form {
            brainSection
            Section(header: FormHeader("API 密钥")) {
                Picker("密钥项", selection: $keyAccount) {
                    ForEach(BrainLaunch.keyAccounts, id: \.self) { Text($0).font(T.mono) }
                }
                .onChange(of: keyAccount) { _, _ in
                    keyDraft = KeychainDraft()
                }
                if KeychainStore.has(account: keyAccount) && !keyDraft.replacing {
                    LabeledContent("已保存在登录钥匙串") {
                        Button("替换") { keyDraft.beginReplacement() }
                    }
                } else {
                    HStack {
                        SecureField("粘贴 API Key", text: $keyDraft.value)
                        Button("保存") {
                            if keyDraft.save(using: { KeychainStore.save($0, account: keyAccount) }) {
                                state.keySaved(account: keyAccount)
                            }
                        }.disabled(!keyDraft.canSave)
                    }
                }
                if keyDraft.saveFailed { Text("无法写入钥匙串，请重试。").foregroundStyle(.red) }
                Text("密钥仅加密保存在 macOS 登录钥匙串中。Freefall 只会把当前所选模型的密钥（以及语音所需的 OpenAI 密钥）作为进程环境变量传给它在本机拉起的引擎，绝不走网络传输、不写文件也不进日志。保存密钥或切换模型后会自动重启本地引擎；若你手动自启引擎或连接远程引擎，则读取该引擎自身的环境变量。")
                    .font(T.callout).foregroundStyle(P.ink2)
            }
        }
    }

    var safety: some View { Form { safetySection } }

    var privacy: some View {
        Form {
            Section(header: FormHeader("外发数据范围")) {
                Picker("共享范围", selection: $state.captureMode) {
                    Text("整个屏幕").tag(CaptureMode.screen)
                    Text("隐私模式：仅单个应用").tag(CaptureMode.app)
                }
                if state.captureMode == .app {
                    Picker("共享应用", selection: $state.privateApp) {
                        Text("选择一个应用").tag("")
                        ForEach(Self.appChoices(state.privateApp), id: \.self) { Text($0).tag($0) }
                    }
                }
                Text(state.sendingText + "。").font(T.callout).foregroundStyle(P.ink2)
                Text(state.captureMode == .screen
                     ? "Freefall 运行期间，会将当前显示器上的所有窗口画面、你的语音及当前应用的界面文本发送给所选模型。"
                     : "仅发送所选应用的窗口画面，其余区域全部涂黑，且 Freefall 只读取并操作该应用。")
                    .font(T.callout).foregroundStyle(P.ink2)
                if state.companion.memoryEnabled {
                    Text(state.shownRecipients.isEmpty ? Disclosure.memoryLocal : Disclosure.memorySent)
                        .font(T.callout).foregroundStyle(P.ink2)
                }
                if appNotes.answer.enabled, !appNotes.answer.apps.isEmpty {
                    Text(Disclosure.appNotesLine(recipient: state.notesRecipient))
                        .font(T.callout).foregroundStyle(P.ink2)
                }
            }
            Section(header: FormHeader("模型可见画面")) {
                Toggle("让模型看到 Freefall 自身界面", isOn: $state.letModelSeeFreefall)
                Text("关闭时：悬浮伴侣、状态胶囊与菜单栏弹窗会自动从截图中隐藏。").font(T.callout).foregroundStyle(P.ink2)
                Toggle("自动遮挡密码管理器", isOn: $state.hidePasswordManagers)
                Text("开启时：1Password、Bitwarden、KeePassXC、Dashlane、LastPass、Proton Pass、钥匙串访问、密码 App 及系统密码弹窗的可见区域会在每一帧截图中涂黑（不含浏览器扩展小弹窗）。")
                    .font(T.callout).foregroundStyle(P.ink2)
            }
            memorySection
            appNotesSection
            Section(header: FormHeader("系统权限")) {
                let granted = state.currentPermissions()
                permissionRow("屏幕录制", granted.screenRecordingWorks) {
                    PermissionsModel.open("Privacy_ScreenCapture")
                }
                permissionRow(ControlPermission.name(), granted.accessibility) {
                    PermissionsModel.open("Privacy_Accessibility")
                }
                if let note = ControlPermission.note() {
                    Text(note).font(T.callout).foregroundStyle(P.ink2)
                }
                if let stale = InputReadiness.staleGrantNote(granted) {
                    Text(stale).font(T.callout).foregroundStyle(P.ink2)
                }
                permissionRow("麦克风", mic.status == .authorized,
                              button: mic.status == .notDetermined ? "允许" : "打开设置") {
                    Task { await mic.resolve { PermissionsModel.open("Privacy_Microphone") } }
                }
                .disabled(mic.requesting)
                .onAppear { mic.refresh() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    mic.refresh()
                }
            }
        }
    }

    /// Running apps for the Private mode picker, keeping the saved one listed.
    static func appChoices(_ saved: String) -> [String] {
        var apps = AppState.shareableApps()
        if !saved.isEmpty, !apps.contains(saved) { apps.insert(saved, at: 0) }
        return apps
    }

    func permissionRow(_ name: String, _ ok: Bool, button: String = "打开设置", action: @escaping () -> Void) -> some View {
        LabeledContent(name) {
            HStack {
                Image(systemName: ok ? "checkmark.circle.fill" : "circle").foregroundStyle(ok ? P.landed : P.ink3)
                Button(button, action: action)
            }
        }
    }

    var shortcuts: some View {
        Form {
            Section(header: FormHeader("全局热键")) {
                LabeledContent("按住说话") {
                    ShortcutRecorder(current: state.companion.talk, others: [state.companion.stop, state.companion.open],
                                     clearable: false) { s in
                        if let s { state.companion.talk = s }
                    }
                }
                LabeledContent("打开指令框") {
                    ShortcutRecorder(current: state.companion.open, others: [state.companion.talk, state.companion.stop],
                                     clearable: true) { s in
                        state.companion.open = s
                    }
                }
                if let note = state.openShortcutNote { Text(note).font(T.callout).foregroundStyle(P.cutaway) }
                LabeledContent("紧急停止一切") { Keycap(text: "Esc Esc") }
                LabeledContent("额外停止快捷键") {
                    ShortcutRecorder(current: state.companion.stop, others: [state.companion.talk, state.companion.open],
                                     clearable: true) { s in
                        state.companion.stop = s
                    }
                }
                LabeledContent("确认 / 取消") { HStack { Keycap(text: "Return"); Keycap(text: "Esc") } }
                if let note = state.shortcutNote { Text(note).font(T.callout).foregroundStyle(P.cutaway) }
                Text("连按两下 Esc 始终会立即停止所有操作，不可修改。已被 macOS 系统占用的快捷键（如聚焦搜索、截图、切换应用等）会被自动拒绝。")
                    .font(T.callout).foregroundStyle(P.ink2)
                if state.companion.talk != .defaultTalk {
                    Button("恢复默认 ⌃Space") { state.companion.talk = .defaultTalk }.buttonStyle(LinkButton())
                }
            }
        }
    }

    @ViewState var microphoneList: [AudioInputDevice] = []

    var voice: some View {
        Form {
            Section(header: FormHeader("麦克风")) {
                Picker("输入设备", selection: Binding(get: { state.companion.microphoneUID ?? "" },
                                                        set: { state.companion.microphoneUID = $0.isEmpty ? nil : $0 })) {
                    Text("系统默认").tag("")
                    ForEach(microphoneList) { Text($0.name).tag($0.uid) }
                    if let uid = state.companion.microphoneUID, MicrophoneChoice.resolve(uid: uid, in: microphoneList) == nil {
                        Text("未连接（使用系统默认）").tag(uid)
                    }
                }
                LabeledContent("采样格式") { Text("24 kHz 单声道，40 ms 分片").font(T.mono).foregroundStyle(P.ink2) }
                Text("仅在按住说话快捷键或开启 Live 实时模式时才会启用麦克风；若所选麦克风拔出，将自动回退至系统默认设备。")
                    .font(T.callout).foregroundStyle(P.ink2)
            }
            Section(header: FormHeader("语音转文字")) {
                Toggle(isOn: Binding(get: { state.voiceLocal }, set: { on in state.setVoiceLocal(on) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("语音仅留在本机（本地 Whisper 服务）")
                        Text("由本机运行的 Whisper 服务（\(BrainLaunch.Voice.localURL)）将语音转为文字，音频绝不上传云端；转写后的文字仍会发给你所选的大模型。开启此项期间 Live 实时模式将保持关闭。")
                            .font(T.callout).foregroundStyle(P.ink2)
                        if let m = LocalSpeechModel.named(state.speechModel) {
                            // The model wins over this switch, so off here does not mean Live can start.
                            Text("下方「语音识别」已选择本地模型 \(m.name)，使用期间 Live 实时模式同样保持关闭。")
                                .font(T.callout).foregroundStyle(P.ink2)
                        }
                    }
                }
                Picker("说话语言", selection: Binding(get: { state.voiceLanguage }, set: { code in
                    state.voiceLanguage = code
                    state.brainSettingsChanged()
                })) {
                    ForEach(BrainLaunch.Voice.languages, id: \.code) { Text($0.name).tag($0.code) }
                }
                Text("设置你平时说话的语言（已默认优化为中文），用于提高语音转写准确度并告知模型你的指令语言。")
                    .font(T.callout).foregroundStyle(P.ink2)
            }
            SpeechRecognitionSection(state: state)
            Section(header: FormHeader("语音朗读回复")) {
                Toggle(isOn: $state.voiceOn) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("朗读回复内容")
                        Text("默认关闭。回复始终会以文字展示在屏幕上；开启后会同时朗读出来。")
                            .font(T.callout).foregroundStyle(P.ink2)
                    }
                }
                Picker("朗读引擎", selection: $state.voiceEngine) {
                    Text("本机系统语音").tag(SpeechSettings.Engine.system)
                    Text("OpenAI（云端）").tag(SpeechSettings.Engine.openai)
                }
                .disabled(!state.voiceOn)
                .onChange(of: state.voiceEngine) { _, _ in state.voiceName = "" }
                Picker("音色", selection: $state.voiceName) {
                    Text("默认").tag("")
                    if state.voiceEngine == .system {
                        ForEach(SystemSpeech.voices, id: \.id) { v in Text(v.name).tag(v.id) }
                    } else {
                        ForEach(SpeechSettings.cloudVoices, id: \.self) { Text($0.capitalized).tag($0) }
                    }
                }
                .disabled(!state.voiceOn)
                HStack {
                    Text("语速").accessibilityHidden(true)
                    Spacer()
                    Text("慢").font(T.caption).foregroundStyle(P.ink3)
                    Slider(value: $state.voiceRate, in: 0...1).frame(width: 150)
                        .accessibilityLabel("朗读语速")
                    Text("快").font(T.caption).foregroundStyle(P.ink3)
                }
                .disabled(!state.voiceOn)
                LabeledContent("试听") {
                    Button("播放测试语音") { state.playTestReply() }
                        .accessibilityHint("使用所选音色朗读一句示例文本，无需麦克风。")
                }
                .disabled(!state.voiceOn)
                Text(state.voiceEngine == .system
                     ? "完全在本机合成朗读：无需密钥，不发送任何数据。按下说话快捷键或 Esc 可立即打断。"
                     : (KeychainStore.has(account: "OPENAI_API_KEY")
                        ? "使用你的 OpenAI 密钥将回复文本发往 OpenAI 并流式播放。按下说话快捷键或 Esc 可立即打断。"
                        : "需要先在「设置 > 模型与密钥」中保存 OpenAI 密钥；未配置前将自动使用本机系统语音朗读。"))
                    .font(T.callout).foregroundStyle(P.ink2)
            }
        }
        .onAppear { microphoneList = state.microphones.inputDevices() }
    }

    @ViewState var launchAtLogin = false
    @ViewState var launchNote: String?

    var startupSection: some View {
        Section(header: FormHeader("启动与更新")) {
            Toggle("登录时自动打开 Freefall", isOn: Binding(get: { launchAtLogin }, set: { on in
                state.loginItem.set(on)
                launchAtLogin = state.loginItem.isOn
                launchNote = state.loginItem.note
            }))
            if let launchNote { Text(launchNote).font(T.callout).foregroundStyle(P.ink2) }
            Toggle(isOn: $state.updateDaily) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("每天自动检查一次更新")
                    Text("仅向 GitHub 查询是否有新版签名安装包并提示你，未经确认绝不自动下载。关闭时仅在你右键菜单栏图标点「检查更新」时查询。")
                        .font(T.callout).foregroundStyle(P.ink2)
                }
            }
        }
        .onAppear {
            launchAtLogin = state.loginItem.isOn
            launchNote = state.loginItem.note
        }
    }

    @ViewState var memoryContents = MemoryStore.Contents()

    var memorySection: some View {
        Section(header: FormHeader("本地记忆")) {
            Toggle(isOn: $state.companion.memoryEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("记住我最近的任务与偏好")
                    Text("仅保存在本机 ~/.freefall/memory.json（仅当前用户可读）。每次请求会附带简短摘要供模型参考上下文，其余内容绝不外发。")
                        .font(T.callout).foregroundStyle(P.ink2)
                }
            }
            if memoryContents.isEmpty {
                Text("暂无已保存的记忆。").font(T.callout).foregroundStyle(P.ink3)
            } else {
                ForEach(memoryContents.preferences) { e in
                    LabeledContent("偏好") { Text(e.text).font(T.callout).lineLimit(2).textSelection(.enabled) }
                }
                ForEach(memoryContents.tasks) { e in
                    LabeledContent("任务") { Text(e.text).font(T.callout).lineLimit(1).truncationMode(.middle).textSelection(.enabled) }
                }
            }
            Button("清空记忆") {
                state.clearMemory()
                memoryContents = state.memory.load()
            }
            .disabled(memoryContents.isEmpty)
        }
        .onAppear { memoryContents = state.memory.load() }
    }

    /// Per-app notes (#143): the brain keeps them and sends an app's notes
    /// only while that app is the one Freefall works in or the one in front.
    var appNotesSection: some View {
        Section(header: FormHeader("单应用专属备注")) {
            Text("仅在操作特定应用时才附带给模型的专属规则（例如在邮件应用中写明落款格式）。仅当该应用处于前台或为当前操作目标时才会发送，不会影响安全确认。")
                .font(T.callout).foregroundStyle(P.ink2)
            Text(Disclosure.appNotesLine(recipient: state.notesRecipient)).font(T.callout).foregroundStyle(P.ink2)
            if !appNotes.answer.enabled {
                Text("引擎配置已关闭应用备注（app_notes = false），当前不会发送任何备注。")
                    .font(T.callout).foregroundStyle(P.ink3)
            }
            ForEach(appNotes.answer.appNames, id: \.self) { app in
                LabeledContent(app) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            // Keyed by position, never by the text: two equal notes
                            // would make SwiftUI log a fault that quotes them.
                            ForEach(Array((appNotes.answer.apps[app] ?? []).enumerated()), id: \.offset) { _, line in
                                Text(line).font(T.callout).lineLimit(2).textSelection(.enabled)
                            }
                        }
                        Button("移除") { removeNotesApp = app }
                            .disabled(appNotes.working)
                    }
                }
            }
            Picker("目标应用", selection: $noteApp) {
                Text("选择正在运行的应用").tag("")
                ForEach(appNotes.choices, id: \.self) { Text($0).tag($0) }
            }
            TextField("备注内容", text: $noteText, prompt: Text("单行指令，最多 200 字"))
            Button("添加备注") {
                appNotes.add(app: noteApp, note: noteText) { ok in if ok { noteText = "" } }
            }
            .disabled(appNotes.working || noteApp.isEmpty || noteText.trimmingCharacters(in: .whitespaces).isEmpty)
            if let why = appNotes.error { Text(why).font(T.callout).foregroundStyle(.red) }
        }
        .confirmationDialog(
            "确定移除「\(removeNotesApp ?? "该应用")」的全部备注？",
            isPresented: Binding(get: { removeNotesApp != nil }, set: { if !$0 { removeNotesApp = nil } }),
            titleVisibility: .visible
        ) {
            Button("移除全部备注", role: .destructive) {
                if let app = removeNotesApp { appNotes.remove(app: app) }
                removeNotesApp = nil
            }
            Button("取消", role: .cancel) { removeNotesApp = nil }
        } message: {
            Text("该应用下的所有专属备注都会被删除，此操作不可撤销。")
        }
        .onAppear {
            appNotes.refreshChoices()
            appNotes.refresh()
        }
    }

    var about: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    DropMark(size: 36)
                    VStack(alignment: .leading) {
                        Text("Freefall（中文定制版）").font(T.title)
                        Text("版本 \(Freefall.version) · MIT 开源，不绑定模型。").font(T.callout).foregroundStyle(P.ink2)
                    }
                }
            }
            Section(header: FormHeader("遇到问题？")) {
                HStack {
                    Button("复制诊断报告") { reportNote = state.pasteboard.write(state.diagnosticReport()) ? "已复制" : "复制失败" }
                    if let reportNote { Text(reportNote).font(T.caption).foregroundStyle(P.ink2) }
                }
                Text(DiagnosticReport.contents).font(T.callout).foregroundStyle(P.ink2)
            }
        }
    }
}
