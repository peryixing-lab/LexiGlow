<p align="center">
  <img src="./docs/banner.png" alt="LexiGlow 词萤" width="100%" />
</p>

<h1 align="center">词萤 · LexiGlow</h1>

<p align="center">
  <strong>HarmonyOS 原生离线英语单词记忆应用 · 严格间隔重复 · 26,071 词条词库与桌面卡片</strong>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="./README.en.md">English</a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare"><img src="https://img.shields.io/badge/AppGallery-%E5%8D%8E%E4%B8%BA%E5%BA%94%E7%94%A8%E5%B8%82%E5%9C%BA-CF0A2C?style=flat-square" alt="华为应用市场" /></a>
  <a href="https://github.com/peryixing-lab/LexiGlow/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/LexiGlow?style=flat-square&label=Release&color=D97706" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/HarmonyOS-API%2026%20%C2%B7%20Zero%20Network-111111?style=flat-square" alt="HarmonyOS API 26 Zero Network" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-blue.svg?style=flat-square" alt="MITNC-1.0" /></a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare"><strong>华为应用市场下载</strong></a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#这个应用能帮你搞定什么">核心功能</a> ·
  <a href="#安装与使用">安装与使用</a> ·
  <a href="#从源码构建测试与开发路线">源码构建</a> ·
  <a href="#项目结构与隐私边界">项目结构</a> ·
  <a href="#许可协议词库版权与联系">许可协议</a>
</p>

---

> **让单词一点一点亮起来**——专为中国英语学习者打造的 HarmonyOS 原生背词应用，无需登录、零广告、纯离线间隔重复调度。

每天拿碎片时间背单词时，主流应用往往让人越来越累：

- 打开先弹登录墙、会员弹窗与开屏广告，真正记词前注意力已经被消耗一半；
- 词库动辄联网拉取，地铁或弱网环境下连音标朗读都转圈卡死；
- 各个词书之间独立算进度，同一个四级/六级/考研高频词重复背三遍，还缺乏贴合中文语境的释义回忆与整句短文复现；
- 想把自己整理的 TXT / CSV / JSON / Word DOCX 词单倒进去，或者离线备份跨设备迁移学习记录，经常受限于闭源云服务。

**`词萤（LexiGlow）`** 运行在 **HarmonyOS（API 26）** 之上，以**本地学习记录与按回忆用时调整的间隔重复调度**为核心，结合 5 本内置 ECDICT 词书、独立 15,255 词头查询词典、离线 Core Speech Kit 朗读与 `2×2 / 2×4` 桌面卡片，让你每天只需几分钟稳步扩大词汇量。

---

## 界面预览

<p align="center">
  <img src="docs/screenshots/dock-light.png" alt="浅色主题" width="240"/>
  &nbsp;&nbsp;
  <img src="docs/screenshots/dock-dark.png" alt="深色主题" width="240"/>
</p>

---

## 这个应用能帮你搞定什么？

### 1. 五大内置离线词书与独立查询词典

内置 5 本离线词书共 **26,071 词条 · 10,689 个不同词头**，数据源自 [ECDICT](https://github.com/skywind3000/ECDICT)（MIT 许可），同一词头在不同词书间共享学习进度、不重复计数；`v1.3.0` 起新增 **15,255 词头独立离线查询词典**，为阅读、全词典搜索与系统收词提供统一候选：

| 词书 | 词条数 |
| :--- | ---: |
| 四级 · ECDICT 词书 | 3,849 |
| 六级 · ECDICT 词书 | 5,407 |
| 考研 · ECDICT 词书 | 4,801 |
| 雅思 · ECDICT 词书 | 5,040 |
| 托福 · ECDICT 词书 | 6,974 |

### 2. 间隔重复调度与动态每日计划

每次揭晓答案后，选择「不认识」「模糊」或「认识」。记忆强度范围为 0–100，分为陌生（0–24）、模糊（25–49）、熟悉（50–74）和掌握（75–100）。

| 判断 | 强度和等级变化 | 下次复习间隔 |
| :--- | :--- | :--- |
| 不认识 | −20，降一级，最低为 0 级 | 降至或保持 0 级时为 10 分钟，否则为 12 小时 |
| 模糊 | +5，等级不变 | 当前等级基础间隔 × 0.6 |
| 认识，回忆用时不超过 4 秒 | +12，升一级 | 新等级基础间隔。连续认识至少 3 次且距上次复习至少 14 天时，再乘 1.2 |
| 认识，回忆用时超过 4 秒 | +8，升一级 | 新等级基础间隔 × 0.8 |

基础间隔从 0 级起依次为 10 分钟、1 天、3 天、7 天、14 天、30 天和 60 天，6 级以上沿用 60 天。调整后的间隔四舍五入到分钟。回忆超过 3.5 秒或连续至少两次选「模糊」或「不认识」时，系统还会累计一次犹豫记录。

每日新词量由已保存的目标和当前词书剩余新词决定。系统按当天「到期词数＋已完成复习次数」的最高值计算复习量。超过 100 时取 20% 并向上取整，正常计划最多安排 60 次复习，已完成的次数始终保留。新词和复习分别达标后才算完成今日计划。跨本地午夜生成新计划，历史进度保留。

### 3. 中文释义挑战、原句回忆与精选短文

- **中文释义挑战**：首页可发起一轮最多 `10` 词的中文释义挑战，题目仅从有学习记录的词中随机抽取（轮内不重复），答出词典中任意完整中文义项即通过（兼容词性、标点、括号说明和形容词自然写法），独立计分；词库页可按本地首次学习日期倒序浏览已学单词，复习不改变首次学习日期，收藏未学词汇不进入挑战与已学列表，优先展示当前词书自定义释义。
- **原句回忆与待补充词（v1.3）**：阅读遇到未收录词可存为待补充项，填写释义后转为词条与原句（不自动增加每日任务）；「我的原句」支持搜索、来源筛选、目标词确认、暂停推荐及每日最多 `5` 条跨日原句回忆（练习不改写间隔调度）。
- **18 篇分层精选短文（v1.3）**：支持层次/主题筛选、预计阅读时间、续读、推荐理由、`36` 道理解题及 `54` 条双语词语提示与搭配（人名使用明确本文语境说明；阅读说明见 [1.3 阅读说明](docs/V1.3_READING_CONTENT.md)）。

### 4. V2 沉浸学习能力、桌面卡片与离线语音

- **V2 学习工具集**：涵盖睡前复盘、后台听词、拼写速记与熟词微拼写、精选词根/易混/搭配、词汇星图、补光、反应时调度与积压缓冲、书桌伴读、完整学习键盘快捷键与可选触觉（官方 PC 划词与系统分享提供本地匹配确认入口，实况窗与锁屏卡片保留权益配置条件；实现细节见 [V2实施记录](docs/UPGRADE_V2_IMPLEMENTATION.md)）。
- **离线系统语音朗读**：接入华为 [Core Speech Kit](https://developer.huawei.com/consumer/cn/sdk/core-speech-kit/) 系统离线音色，英语优先使用英语专用音色（设备缺少时可在「我的 → 学习偏好 → 单词朗读」由用户主动下载后离线使用，系统双语音色作兼容路径），自动朗读默认关闭、手动可点音符按钮播报；不携带 MeloTTS / ONNX Runtime / Flite 模型，也不申请联网权限。
- **ArkTS 桌面卡片与轻提醒**：提供两款桌面卡片直达「单词详情 / 今日学习 / 到期复习 / 3 分钟速学」；轻提醒仅在用户主动开启后请求通知权限，当日实际新学不足目标时按设定时间推送提醒，达标后利用系统日历排除日期跳过当天并保留后续循环，修改时间取消旧日程、关闭即停止。

| 卡片 | 尺寸 | 展示内容 |
| :--- | :--- | :--- |
| **每日一词** | `2×2` | 当日推荐单词及音标 |
| **今日计划** | `2×4` | 新词 / 复习进度与快捷入口 |

### 5. 多格式词书导入导出与进度备份（v5）

- **导入支持**：UTF-8 JSON、CSV（含 BOM、引号、多行例句）、TXT（多种分隔格式）、Word **DOCX**（含中文表格/正文行）。仅含词头的词条优先匹配本地词典补全释义，未匹配项须在导入预览手动填写后方可保存。
- **学习备份（v5）与词书导出**：词书导出支持 JSON / CSV / TXT（仅含词书，不含进度）；学习备份使用上限 20 MB 的 JSON 文件 保存完整学习记录、文章、原句准确词形、阅读位置、逐词练习、回忆成绩与待补充词（兼容 v1–v4 备份，恢复旧版原句后需重新确认目标词，旧版不含原句回忆成绩，缺失必要单词引用时拒绝恢复）。通过「我的 → 导出学习数据」生成 JSON，在另一设备确认「从备份恢复进度」覆盖迁移（提醒与系统授权保留目标设备配置）；全部文件读写经由系统 DocumentViewPicker，无需申请存储权限。

---

## 安装与使用

- **华为应用市场（推荐）**：直接前往 [华为应用市场 · 词萤 LexiGlow](https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare) 获取官方签名正式版。
- **GitHub Releases**：也可前往 [Releases](https://github.com/peryixing-lab/LexiGlow/releases/latest) 查看版本发布记录与归档。
- **离线语音提示**：英语发音使用系统离线音色，如设备尚未预置可在「我的 → 学习偏好 → 单词朗读」按需下载后离线使用。

---

## 项目结构与隐私边界

### 本地存储与视觉体验

- **本地数据**保存在设备上。应用无需登录，也未申请联网权限。每次学习判断都会在同一个 RDB 事务中更新 `word_progress`、`review_record`、`daily_plan`、`daily_summary` 和 `study_session`，写入失败时一起回滚。
- **双主题与沉浸光感**：浅色主题采用 `#F6F2E4` 暖黄底 + 奶油卡片 + 萤光黄强调；深色主题采用中性炭黑 + `#FFD45C` 金黄 + `#665000` 暖黄卡片（主文字对比度约 `6.86:1`）；启用 `ohos.arkui.UIMaterial.state` 原生 `ImmersiveMaterial` 悬浮底栏（高 `56 vp`、底距 `8 vp`、透明遮罩零高度）与 `Navigation BarStyle.STACK` + `ScrollEffectType.GRADUAL_BLUR` 渐进模糊标题栏；支持无障碍字体放大。
- **平板与 2in1** 在窗口宽度达到 720vp 时显示侧栏与查词框，窄窗口自动恢复底部导航。支持 Ctrl+1 至 Ctrl+4 切换主页面，Ctrl+K 查词。学习页在 840 × 460vp 及以上支持单词与释义左右对照。

<details>
<summary>展开查看：完整工程目录结构与数据表映射</summary>

```text
词萤 · LexiGlow
│
├── 平台：HarmonyOS API 26 / Stage 模型 / ArkTS
├── 构建：DevEco Studio + Hvigor
│
├── entry/src/main/ets/
│   ├── pages/              # Index、BooksPage、StatisticsPage、ProfilePage 等
│   ├── components/         # ImmersiveDock 沉浸悬浮底栏
│   ├── model/              # 数据模型（Word、WordProgress、DailyPlan …）
│   ├── repository/         # 数据访问、行映射、历史迁移与备份恢复（Schema 6）
│   ├── service/            # 业务逻辑
│   │   ├── ReviewScheduler  # 间隔重复纯函数调度器
│   │   ├── LearningService  # 学习会话管理
│   │   ├── AudioService     # 内置英语合成 / 系统离线中文发音
│   │   ├── DocxReader       # DOCX 安全解析
│   │   ├── TransferService  # 导入导出
│   │   ├── FormService      # 桌面卡片更新
│   │   └── ReminderService  # 代理提醒
│   ├── store/              # UserSettingsStore（RDB 持久化，兼容旧版 Preferences）
│   ├── widget/pages/       # DailyWordCard、TodayPlanCard
│   └── utils/              # TimeUtils 等工具
│
├── entry/src/main/resources/rawfile/wordbooks/
│   └── catalog.json        # 五本词书 JSON（离线词库，版本 v2）
│
└── tools/
    ├── build_dictionary.py  # 从 ECDICT CSV 构建词库
    ├── verify_dictionary.py # 词库结构与内容校验
    └── test-*.cjs           # 平台服务、语音、UI 生命周期与 v1.3 阅读回归脚本
```

| 数据类型 | 存储方式 |
| :--- | :--- |
| 词库、学习进度、复习记录 | HarmonyOS RDB（SQLite），`ciying.db`（Schema 6） |
| 用户设置 | RDB 的 `app_meta` 表，键为 `user_settings`。首次升级从旧版 Preferences 迁入 |
| 当日计划、每日统计 | RDB 的 `daily_plan` 和 `daily_summary` 表 |
| 桌面卡片编号、快照和系统提醒编号 | Preferences 的 `lexiglow_forms` 和 `lexiglow_reminders` |

</details>

---

## 从源码构建、测试与开发路线

- **环境要求**：**DevEco Studio 26.0.1**（含 HarmonyOS API 26.0.1 Release SDK `26.0.1.130`，兼容 `26.0.0`）、**Node.js**（回归脚本）、**Python 3**（词库构建与校验）。
- **当前版本**：工程版本 **`v2.0.0`**（`versionCode: 200620000`，Bundle ID：`com.lovexjy.lexiglow`）；本地构建与应用市场发布分别验收（精确真题频次与完整 FSRS 属于后续规划工作）。

<details>
<summary>展开查看：HAP 构建、全套回归验证脚本、词库构建与真机测试命令</summary>

```sh
# 1. 构建 HAP
zsh tools/build.sh

# 2. 运行所有本地回归脚本。Node.js 需支持 node:sqlite，DOCX 测试需 Python 3。
# 如系统 python3 不可用，可先设置 LEXIGLOW_PYTHON 为可用解释器的绝对路径。
for test in tools/test-*.cjs; do node "$test" || break; done

# 3. 从 ECDICT CSV 重建并校验词库
python3 tools/build_dictionary.py /path/to/ecdict.csv
python3 tools/verify_dictionary.py

# 4. 真机单元测试（DOCX / TXT / CSV 往返等）
hdc shell aa test -b com.lovexjy.lexiglow -m entry_test \
  -s unittest OpenHarmonyTestRunner \
  -s class PlatformNativeTest -w 20
```

> 注：语音回归覆盖音色查询、用户主动下载、取消与播报结束回调，设备音色可用性与实际听感仍需在真机上实测。

</details>

| 阶段 | 状态 | 内容 |
| :--- | :--- | :--- |
| **MVP** | ✅ 已实现 | CET-4 词库、学习/复习闭环、间隔调度、RDB + Preferences、基础统计 |
| **V1.0** | ✅ 已实现 | 五本词书、收藏/生词本、3 分钟速学、桌面卡片、深浅色、28 天统计日历、导入导出 |
| **V1.3** | ✅ 本地实现 | 独立离线查询词典、词形候选、原句回忆、18 篇分层短文、待补充词与备份 v5 |
| **V2 升级** | ✅ 已集成 | 睡前复盘、后台听词、拼写速记、词根/易混/搭配、词汇星图、快捷键等（见 [V2实施记录](docs/UPGRADE_V2_IMPLEMENTATION.md)） |
| **后续规划** | 🔜 待规划 | FSRS 算法、精确真题频次、AI 例句/辨析、账号自动同步 |

---

## 许可协议、词库版权与联系

- **应用与原创例句**采用 [MITNC-1.0](LICENSE)，随包许可见 [LexiGlow-MITNC-1.0.txt](entry/src/main/resources/rawfile/licenses/LexiGlow-MITNC-1.0.txt)。
- 该许可不向 Anthropic 及第 2 条列明的其他主体授予权利。再分发时须保留版权声明、许可声明和第 2 条。
- **内置词书与查询词典版权**：数据来自 [skywind3000/ECDICT](https://github.com/skywind3000/ECDICT)（固定提交 `bc015ed`，2025-03-28），遵循 [MIT License（ECDICT）](entry/src/main/resources/rawfile/licenses/ECDICT-MIT.txt)。
- **原创图形与语音声明**：应用图标 `ciying_icon.svg`（暖黄背景 + 深灰折叠词卡 + 萤光点）为原创矢量图形；英语语音由设备端华为系统语音服务提供与管理，不随应用打包分发模型或推理引擎。
- **问题与建议**：欢迎发送邮件至 [peryixing@Gmail.com](mailto:peryixing@Gmail.com)。
