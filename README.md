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
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-blue.svg?style=flat-square" alt="GPL-3.0 License" /></a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare"><strong>华为应用市场下载</strong></a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#这个应用能帮你搞定什么">核心功能</a> ·
  <a href="#安装与使用">安装与使用</a> ·
  <a href="#从源码构建测试与开发路线">源码构建</a> ·
  <a href="#项目结构与隐私边界">项目结构</a> ·
  <a href="#开源协议词库版权与联系">开源协议</a>
</p>

---

> **让单词一点一点亮起来**——专为中国英语学习者打造的 HarmonyOS 原生背词应用，无需登录、零广告、纯离线间隔重复调度。

每天拿碎片时间背单词时，主流应用往往让人越来越累：

- 打开先弹登录墙、会员弹窗与开屏广告，真正记词前注意力已经被消耗一半；
- 词库动辄联网拉取，地铁或弱网环境下连音标朗读都转圈卡死；
- 各个词书之间独立算进度，同一个四级/六级/考研高频词重复背三遍，还缺乏贴合中文语境的释义回忆与整句短文复现；
- 想把自己整理的 TXT / CSV / Excel / Word DOCX 词单倒进去，或者离线备份跨设备迁移学习记录，经常受限于闭源云服务。

**`词萤（LexiGlow）`** 运行在 **HarmonyOS（API 26）** 之上，以**完全本地化与严格的 V1 间隔重复调度**为核心，结合 5 本内置 ECDICT 词书、独立 15,255 词头查询词典、离线 Core Speech Kit 朗读与 `2×2 / 2×4` 桌面卡片，让你每天只需几分钟稳步扩大词汇量。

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

### 2. 严格间隔重复调度与动态每日计划

- **V1 间隔调度（产品方案第 13 节）**：采用**不认识 / 模糊 / 认识**三档自评判断，记忆状态按方案第 8.2 节累计强度划分（`0–24` 陌生、`25–49` 模糊、`50–74` 熟悉、`75–100` 掌握）；首次选「认识」增至 `12`，连续认识 5 次达 `60`（熟悉）、7 次达 `84`（掌握），升级时按完整历史判断记录撤回旧版强度保底值并保留已保存的复习时间和进度：

| 判断 | 强度变化 | 下次间隔 |
| :--- | :--- | :--- |
| **不认识** | −20 | 10 分钟（回到 L0）/ 12 小时 |
| **模糊** | +5，上限 100，等级不变 | 当前基础间隔 × 0.6 |
| **认识** | +12，上限 100，升一级 | 下一等级基础间隔：1 → 3 → 7 → 14 → 30 → 60 天 |

- **动态每日计划**：按用户保存的每日新词目标安排任务（旧忙碌程度和考试模式不再调整此数量）；到期词超过 `100` 个时按当日起始积压分批释放。跨本地午夜自动生成新日期计划，长期进度不清零；今日计划进度分列新词数与复习次数，两类目标均达标才算完成，只复习不增加去重词数且计为活跃学习日。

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
- **学习备份（v5）与词书导出**：词书导出支持 JSON / CSV / TXT（仅含词书，不含进度）；学习备份使用 JSON 保存完整学习记录、文章、原句准确词形、阅读位置、逐词练习、回忆成绩与待补充词（兼容 v1–v4 备份，新版需重新确认原句目标并清空回忆成绩，缺失必要单词引用时拒绝恢复）。通过「我的 → 导出学习数据」生成 JSON，在另一设备确认「从备份恢复进度」覆盖迁移（提醒与系统授权保留目标设备配置）；全部文件读写经由系统 DocumentViewPicker，无需申请存储权限。

---

## 安装与使用

- **华为应用市场（推荐）**：直接前往 [华为应用市场 · 词萤 LexiGlow](https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare) 获取官方签名正式版。
- **GitHub Releases**：也可前往 [Releases](https://github.com/peryixing-lab/LexiGlow/releases/latest) 查看版本发布记录与归档。
- **离线语音提示**：英语发音使用系统离线音色，如设备尚未预置可在「我的 → 学习偏好 → 单词朗读」按需下载后离线使用。

---

## 项目结构与隐私边界

### 本地存储与视觉体验

- **完全离线隐私**：V1 **不需要登录**，不申请联网权限、不发送网络请求；所有学习进度保存在本机 RDB（`ciying.db`）与 Preferences 中；每次学习判断将 `progress`、`review_record`、`daily_plan`、`daily_summary`、`study_session` 纳入同一官方 `Transaction` 原子提交，失败完整回滚。
- **双主题与沉浸光感**：浅色主题采用 `#F6F2E4` 暖黄底 + 奶油卡片 + 萤光黄强调；深色主题采用中性炭黑 + `#FFD45C` 金黄 + `#665000` 暖黄卡片（主文字对比度约 `6.86:1`）；启用 `ohos.arkui.UIMaterial.state` 原生 `ImmersiveMaterial` 悬浮底栏（高 `56 vp`、底距 `8 vp`、透明遮罩零高度）与 `Navigation BarStyle.STACK` + `ScrollEffectType.GRADUAL_BLUR` 渐进模糊标题栏；支持无障碍字体放大与平板 / 2in1 双列布局（宽限 `1200vp`）。

<details>
<summary>展开查看：完整工程目录结构与数据表映射</summary>

```text
词萤 · LexiGlow
│
├── 平台：HarmonyOS API 26 / Stage 模型 / ArkTS
├── 构建：DevEco Studio + Hvigor
│
├── entry/src/main/ets/
│   ├── pages/              # 主页面（首页、词库、统计、我的）
│   ├── components/         # ImmersiveDock 沉浸悬浮底栏
│   ├── model/              # 数据模型（Word、WordProgress、DailyPlan …）
│   ├── repository/         # 数据访问层（DatabaseManager、LearningRepository，Schema 6）
│   ├── service/            # 业务逻辑
│   │   ├── ReviewScheduler  # 间隔重复纯函数调度器
│   │   ├── LearningService  # 学习会话管理
│   │   ├── AudioService     # 内置英语合成 / 系统离线中文发音
│   │   ├── DocxReader       # DOCX 安全解析
│   │   ├── TransferService  # 导入导出
│   │   ├── FormService      # 桌面卡片更新
│   │   └── ReminderService  # 代理提醒
│   ├── store/              # UserSettingsStore（Preferences 持久化）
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
| 用户设置、当日计划 | Preferences（键值持久化） |
| 卡片快照 | Preferences（小型 JSON） |

</details>

---

## 从源码构建、测试与开发路线

- **环境要求**：**DevEco Studio**（含 HarmonyOS API 26 Release SDK `26.0.0.105`）、**Node.js**（回归脚本）、**Python 3**（词库构建与校验）。
- **当前版本**：工程版本 **`v1.3.0`**（`versionCode: 200613000`，Bundle ID：`com.lovexjy.lexiglow`）；本地构建与应用市场发布分别验收（精确真题频次与完整 FSRS 属于后续规划工作）。

<details>
<summary>展开查看：HAP 构建、全套回归验证脚本、词库构建与真机测试命令</summary>

```sh
# 1. 构建 HAP
hvigorw assembleHap --mode module -p module=entry@default -p product=default

# 2. 平台服务、语音流、UI 生命周期及 v1.3 词典/阅读回归检查
node tools/test-platform.cjs
node tools/test-pronunciation.cjs
node tools/test-audio-flow.cjs
node tools/test-ui-lifecycle.cjs
node tools/test-lookup-dictionary.cjs
node tools/test-sentence-recall.cjs
node tools/test-pending-words.cjs
node tools/test-curated-reading.cjs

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

## 开源协议、词库版权与联系

- **应用开源协议**：GNU GPL v3.0，详情见 [LexiGlow-GPL-3.0.txt](entry/src/main/resources/rawfile/licenses/LexiGlow-GPL-3.0.txt)。
- **内置词书与查询词典版权**：数据来自 [skywind3000/ECDICT](https://github.com/skywind3000/ECDICT)（固定提交 `bc015ed`，2025-03-28），遵循 [MIT License（ECDICT）](entry/src/main/resources/rawfile/licenses/ECDICT-MIT.txt)。
- **原创图形与语音声明**：应用图标 `ciying_icon.svg`（暖黄背景 + 深灰折叠词卡 + 萤光点）为原创矢量图形；英语语音由设备端华为系统语音服务提供与管理，不随应用打包分发模型或推理引擎。
- **问题与建议**：欢迎发送邮件至 [peryixing@Gmail.com](mailto:peryixing@Gmail.com)。
