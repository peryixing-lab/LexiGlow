# 词萤 · LexiGlow-CangJie

本目录是词萤 2.0.1 的仓颉与 ArkTS 混合工程，可以在 DevEco Studio 中单独打开。应用名仍为「词萤」，包名仍为 `com.lovexjy.lexiglow`，沿用原版图标、页面、`lexiglow://` 路由、数据库结构和备份格式。原版工程位于上级目录。新工程没有复制原版签名或用户数据。

**安装前请备份学习记录。** 两个工程使用同一包名，无法作为两个独立应用并存。覆盖安装还需要满足签名和版本要求。构建脚本只生成未签名的包，不会安装或清除设备数据。

## 仓颉业务代码

[仓颉核心](entry/src/main/cangjie/src) 负责跨记录校验、批量计算、文本处理和参数化 SQL。ArkTS 持有页面状态、设备句柄和异步请求的有效期。下表按应用实际使用的功能列出。已移除单词详情、学习页、设置、发音页面和听词控制的旧指令。页面无需为按钮状态、提示文案和导航往返调用仓颉。原生导出符号及外部应用标识保持不变。

| 模块 | 业务范围 |
| --- | --- |
| [review.cj](entry/src/main/cangjie/src/review.cj)、[plan.cj](entry/src/main/cangjie/src/plan.cj) | 记忆强度、等级、间隔、复习排期、每日配额、考试建议和五种学习模式的取词量 |
| [session.cj](entry/src/main/cangjie/src/session.cj)、[learning.cj](entry/src/main/cangjie/src/learning.cj) | 练习计时、答题统计、日历和连续学习、星光补记、设置与提醒规则、待补充词、旧备份掌握记录、深链接 |
| [practice.cj](entry/src/main/cangjie/src/practice.cj)、[meaning.cj](entry/src/main/cangjie/src/meaning.cj)、[cloze.cj](entry/src/main/cangjie/src/cloze.cj) | 练习推荐、中文释义判定、挑战计分、拼写与听写、原创例句补全、完形填空组卷 |
| [words.cj](entry/src/main/cangjie/src/words.cj)、[dictionary.cj](entry/src/main/cangjie/src/dictionary.cj) | 词形候选、离线词典校验、变形索引、同形异义和词头优先级 |
| [reading.cj](entry/src/main/cangjie/src/reading.cj)、[catalog.cj](entry/src/main/cangjie/src/catalog.cj) | 文章分词和分段、原句定位与遮盖、回忆推荐、阅读覆盖率与排序、段落掌握度、字母索引 |
| [backup_index.cj](entry/src/main/cangjie/src/backup_index.cj) | 词条来源及编号映射、词书成员归属、数字键去重、学习记录与文章引用校验 |
| [book_task.cj](entry/src/main/cangjie/src/book_task.cj) | 后台解析导入词表、匹配词典、补释义、预览、编辑查重及写入前校验 |
| [backup.cj](entry/src/main/cangjie/src/backup.cj) | 备份词条身份冲突检测、紧凑备份占位词条合并、本机 ID 匹配、缺词后的学习位置重算 |
| [transfer.cj](entry/src/main/cangjie/src/transfer.cj) | CSV 与 TXT 导入导出、DOCX 词表筛选、JSON 词条校验、去重和错误提示 |
| [sharing.cj](entry/src/main/cangjie/src/sharing.cj)、[notes.cj](entry/src/main/cangjie/src/notes.cj) | 分享取词、朗读文本与队列、知萤 Markdown 转文章、词卡、原句合集和错题笔记 |
| [database.cj](entry/src/main/cangjie/src/database.cj)、[schema.cj](entry/src/main/cangjie/src/schema.cj)、[migrations.cj](entry/src/main/cangjie/src/migrations.cj) | 建库和升级到第 6 版、事务执行和恢复顺序、历史强度修正、首次掌握时间、犹豫与连续答题指标 |
| [writes.cj](entry/src/main/cangjie/src/writes.cj)、[experience_store.cj](entry/src/main/cangjie/src/experience_store.cj) | 答题、撤销、学习计划、收藏标记、练习、原句回忆、待补充词、阅读进度和备份恢复 |
| [book_store.cj](entry/src/main/cangjie/src/book_store.cj)、[word_queries.cj](entry/src/main/cangjie/src/word_queries.cj) | 词典暂存与版本更新、词书去重、词条编辑与冲突检查、搜索转义、日期筛选、复习和各类练习取词 |
| [workflow.cj](entry/src/main/cangjie/src/workflow.cj)、[backup_links.cj](entry/src/main/cangjie/src/backup_links.cj) | 启动顺序、当前词书回退、学习会话续接、每日一词、词源与易混词写入、备份跨表引用校验 |
| [speech.cj](entry/src/main/cangjie/src/speech.cj)、[reminders.cj](entry/src/main/cangjie/src/reminders.cj) | 设备音色优先级、发音参数、提醒识别、替换和失败恢复 |
| [platform.cj](entry/src/main/cangjie/src/platform.cj)、[service_effects.cj](entry/src/main/cangjie/src/service_effects.cj) | 录音上限与 WAV 文件头、卡片编号和快照、计时显示、分享内容筛选、触觉反馈时序 |
| [reports.cj](entry/src/main/cangjie/src/reports.cj) | 学习统计、28 天日历、连续学习、历史补光、每周掌握与成功率、已学日期分组、错词、星图、练习和备份读取 |
| [practice_page.cj](entry/src/main/cangjie/src/practice_page.cj) | 批量筛选可用于拼写、释义练习的词条和近期练习结果 |
| [restore_models.cj](entry/src/main/cangjie/src/restore_models.cj) | 跨页重复键检查、旧版设置默认值、首掌握记录合并、内置和自定义词条来源区分 |
| [dictionary_import.cj](entry/src/main/cangjie/src/dictionary_import.cj) | 词书字段预检、目录修复决策、新增编号查询和词书成员整理 |
| [home_page.cj](entry/src/main/cangjie/src/home_page.cj) | 按学习日、会话起点和已完成词条批量筛选当前学习记录 |
| [library_page.cj](entry/src/main/cangjie/src/library_page.cj) | 词书分类、已学日期汇总、批量查重和未补释义预览 |
| [reading_page.cj](entry/src/main/cangjie/src/reading_page.cj) | 定位阅读段落、识别人名、划词入库、原句匹配、笔记检索和目标词选择 |
| [backup_scan.cj](entry/src/main/cangjie/src/backup_scan.cj) | 按块扫描 JSON 的引号、转义和容器深度，分别计算顶层数组及词书内 `books[].words` 的分页边界 |
| [backup_fields.cj](entry/src/main/cangjie/src/backup_fields.cj) | 备份版本、集合上限、数值范围、枚举、文本长度、跨页重复记录和旧版学习类型 |
| [storage_rows.cj](entry/src/main/cangjie/src/storage_rows.cj) | 词典与词书身份键、候选去重、查询词典暂存、词书单词与自定义覆盖字段、恢复时的批量列映射 |
| [backup_encoder.cj](entry/src/main/cangjie/src/backup_encoder.cj) | 第 5 版备份的字段顺序、记录编码、JSON 转义、缩进、分批拼接 |
| [imports.cj](entry/src/main/cangjie/src/imports.cj)、[docx.cj](entry/src/main/cangjie/src/docx.cj)、[document_text.cj](entry/src/main/cangjie/src/document_text.cj) | 文章和词书文件识别、大小限制、DOCX 目录与本地文件头核对、段落及表格提取 |
| [lifecycle.cj](entry/src/main/cangjie/src/lifecycle.cj) | 语音引擎回退和超时、跟读录音与回放、缓存文件筛选、实况窗状态切换 |

### 数据库和系统接口

原版的页面、动画、窗口适配和隐私确认保持在 ArkUI。仓颉生成事务步骤和带类型的参数化 SQL。[DatabaseManager.ets](entry/src/main/ets/repository/DatabaseManager.ets) 负责把参数交给 ArkData，串行执行异步写操作，并在同一事务连接上完成查询、批量插入、提交或回滚。恢复前先备份，备份失败时不开始替换。数据库名称仍为 `ciying.db`，备份支持第 1 至 5 版。

升级时，[LearningMigrations.ets](entry/src/main/ets/repository/LearningMigrations.ets) 每次传输最多 2,048 条历史。仓颉按单词连续核对历史与当前进度，跨页时暂存待定修正。任何一页发现不一致都会丢弃该词的待定修正。所有修正和迁移标记在同一事务中写入。

首页读取当前会话的复习历史时，[LearningRepository.ets](entry/src/main/ets/repository/LearningRepository.ets) 每批传入最多 250 个单词编号。仓颉在 [reports.cj](entry/src/main/cangjie/src/reports.cj) 中生成参数化 SQL，按输入位置保留重复词，通过已有索引按复习时间、记录编号降序取每个词最近 5 条记录。空会话不发起查询。没有修改数据库结构。

统计页用一个游标读取总量、首次掌握、四个强度区间、本周复习成功率、连续学习天数、28 天日历和历次补光日期。ArkTS 传入设备本地日期和周一起点，仓颉生成带参数的递归查询。日历补齐无活动的日期，连续学习只计有实际答题的日期。原版需要 9 次查询。主机 SQLite 对照涵盖 400 天连续记录、闰日、今天未学习和只有补光的日期。

[答题事务](entry/src/main/cangjie/src/writes.cj) 先更新当天计划与统计，再根据最新计数决定是否为昨天补光。昨天已有学习记录时跳过。复习目标和额外新词目标同时达标时优先记复习，已有补光的原因保持不变。撤销和写入失败回滚沿用原版规则。

[BackupEncoder.ets](entry/src/main/ets/service/BackupEncoder.ets) 从数据库游标分批读取回忆记录、逐词练习和原句回忆，每批最多 128 条。仓颉查询备份引用的词条，保留会话和自定义词书独有的引用，并按第 5 版的属性顺序与两空格缩进编码。页面保存时，先检查所有片段的 UTF-8 总字节数，再打开系统选择器，每次最多写入 64 KiB。保存期间仍保留编码后的字符串片段。兼容接口 `exportData()` 继续返回完整字符串。

从系统选择器预览时，[TransferService.ets](entry/src/main/ets/service/TransferService.ets) 在读取前检查 20 MiB 上限，复用最多 64 KiB 的缓冲区，按字节流严格解码 UTF-8。仓颉在同步调用期间直接扫描桥接层的缓冲区，为每次预览分别记录扫描状态，向 ArkTS 返回 UTF-16 切分位置。[BackupJson.ets](entry/src/main/ets/service/BackupJson.ets) 对顶层集合和集合成员内的数组分别分页，每页最多 256 项。单本词书的 `words` 在外层词书页完成前就能逐页解析。系统 JSON 解析器处理转义键和重复键，按占位索引还原内层数组后释放该页的临时索引。仓颉按需读取词条编号和拼写，使用整数索引检查重复编号、身份冲突和定义替换。单个长字段、更深的子对象和最终预览模型仍需占用内存。

对已经持有完整字符串的调用，保留系统直接解析路径，避免同时保留原文和跨语言转换产生的分片。两条路径共用恢复校验。仓颉校验字段和跨表引用，解析器仅复用自己刚解析且字段、顺序完全匹配的单词、身份和回忆对象，其余行按模型重新构造，去掉未知字段并补齐默认值。提交时仍隔离调用方的预览。仓颉用按行数分配、最多 100,001 个槽位的数组查找常见编号，稀疏或超大编号另存哈希表。仅在回忆编号乱序时排序，每批最多 256 条，通过 `Float64Array` 同步传入 `lg_history`。数组头包含版本及上一批末尾的编号，每行含 9 个数值、学习类型标记和是否首次出现。非数值类型以 NaN 送检，避免把字符串或空值强制转换成合法数字。仓颉只在调用期间读取数组，校验后返回学习类型。预览和提交时仍分别校验，保留原有安全备份和事务回滚机制。

恢复提交时，`BackupService.revalidate` 将达到 256 项的回忆记录、词典单词、单词身份和各词书单词数组从序列化主体中分离，按页计算紧凑 JSON 长度，保留分隔符并逐次计入重复引用。通过长度检查后在私有数组副本中重建对象，避免构造第二份包含这些大数组的完整 JSON。同一单词同时出现在预览词典和嵌套词书中时，先按位置或编号找到候选，再检查对象身份和来源词书。仅当两处引用同一对象且来源一致时复用已校验的私有副本。词书专有释义保持独立。回忆记录复用一块最多容纳 256 条记录的数字缓冲区。最后一批仅传递有效区间。仓颉根据本机单词编号选出要写入的进度、回忆和掌握记录，并为 ArkData 指定列名与顺序。每次最多写入 500 行，保留预览数据的原始编号和顺序。

备份预览和恢复通过 `backupIndex` 同步传入 `Float64Array`。词条以来源标记和原编号成对传递，仓颉返回候选位置。恢复时按拼写查找本机词条，每批最多 2,048 对编号，在私有缓冲区中压缩有效配对。仓颉按照同一套冲突规则处理新旧备份，检查学习记录、原句、待补充词和阅读进度中的数字引用，兼容内置文章负编号、已脱离文章的原句及未确认的目标位置。单词拼写、词书和原句等文本标识继续按 UTF-8 传递。缓冲区不会跨异步调用保存。

从文件或粘贴导入时，[TransferService.ets](entry/src/main/ets/service/TransferService.ets) 负责读取输入、调用系统 JSON 解析器及构造平台对象。[异步适配层](entry/src/main/cpp/book_work.h) 复制输入后调度原生工作线程，仓颉通过 `spawn` 执行 CSV、TXT 和 DOCX 词表处理、JSON 字段检查、去重、词典匹配、缺失释义补全和预览。仅缺少释义的输入参与匹配，释义齐全时跳过词典读取。仓颉一次建立待匹配词头的索引，保留同一词的多个输入位置。ArkTS 用一个按编号升序的数据库游标，每次最多读取 4,096 个词，向后台只发送当前页词头。仓颉返回命中的位置对。保留最后一次命中的释义，随后每批补全最多 512 项。读取失败或取消时也会关闭游标并释放索引。预览按数组实例缓存，编辑生成新数组并重算。文件导入仍限制为 5,000 词，内部校验和释义补全接口最多支持 50,000 词。

词书导入先按批次校验五个文本字段。同一事务内先建立本机单词索引，只在写入新单词后读取自增主键超过原最大值的行。不会假定编号连续。词书修复仍按去重后的词头数量判断。自定义释义保留在词书成员的覆盖字段中。

[BookImportTask.ets](entry/src/main/ets/service/BookImportTask.ets) 按页面登记当前导入任务，串行提交可取消的后台批次。原导入页副标题在运行时显示阶段及进度。0% 到 100% 表示预处理至预览完成，仍需用户确认后写库。返回、切换入口、修改输入或新任务替代旧任务时，停止后续读取和排队工作。仓颉为操作分配独立编号，取消时移除登记并设置原子标志。输入转换、词典匹配、文本解析、补释义和预览循环均检查取消标志。单次系统调用或正在执行的字符串处理可能先完成。返回值和错误仍按任务身份过滤，旧任务不能解除新任务的忙碌状态。编辑预览词条时，查重和生成预览共用一次后台扫描。取消预处理不会打断已开始的写库事务。

[练习页适配层](entry/src/main/ets/service/PracticePageState.ets) 批量筛选候选词和近期结果。页面在 ArkTS 管理计时、焦点、答题、保存和重试。答题证据尚未写入或写入失败时，不允许切换到下一题。

[ReadingPageState.ets](entry/src/main/ets/service/ReadingPageState.ets) 将文章、所点单词和笔记交给仓颉匹配。同一词条在同一文章、同一段落和同一原句内重复出现时复用笔记，并更新目标词位置。理解题的答案和完成状态在保存成功后才显示。跳回原句时，优先定位到原句所在段落。

[HomePageState.ets](entry/src/main/ets/service/HomePageState.ets) 传递当前会话和复习记录。ArkTS 直接提取已完成的编号并保留重复项。仓颉按本地日界、会话起点及当前时间筛选推荐依据。[LibraryPageState.ets](entry/src/main/ets/service/LibraryPageState.ets) 批量处理词书分类、已学日期和导入预览，优先展示缺少释义的词条，最多展示 100 条。学习计时、按键、详情返回、搜索防抖、开关和提醒反馈保留在 ArkTS。

[听词队列](entry/src/main/ets/utils/AudioFlowUtils.ets) 每批最多 256 个词。仓颉一次返回有效位置、中文核心释义和可朗读的英文例句。ArkTS 按词条对象弱引用缓存，复制播放快照时复用，词头、释义或例句变化时失效。播放、暂停、切换、倒计时和音频焦点由 [AudioFlowService.ets](entry/src/main/ets/service/AudioFlowService.ets) 管理。513 条输入的主机对照只调用 3 次批处理，未改动队列的重播和快照读取无需再调用文本接口。

[DocxReader.ets](entry/src/main/ets/service/DocxReader.ets) 将原始 Uint8Array 交给仓颉检查 ZIP 目录。二进制接口只在同步调用中读取传入视图，不保留指针。ArkTS 调用系统 zlib 解压和核对 CRC，使用 XmlPullParser 读取事件。仓颉按每批最多 1,024 个事件处理正文，保留未结束的段落、单元格和行。文件不解压到磁盘。

ArkTS 继续管理数据库连接和结果集、文件描述符、系统授权、定时器、媒体句柄、异步回调和系统服务调用，还负责 JSON 对象形状检查、字段类型标记、集合去重和平台数据对象构造。实况窗沿用原版的授权开关，未启用额外权限。

### 跨语言调用

[类型声明](entry/src/main/cpp/types/liblexiglow.so/Index.d.ts) 和 [N-API 适配层](entry/src/main/cpp/binding.c) 连接 ArkTS 与 `liblexicore.so`。数值接口见 [ffi.cj](entry/src/main/cangjie/src/ffi.cj)。时间戳以毫秒为单位，日期根据设备本地日历计算。练习推荐单批最多 4,096 行。

[文本接口](entry/src/main/cangjie/src/text.cj) 以带长度的 UTF-8 字段传输数据，保留空字段、换行和内嵌空字符。[fields.cj](entry/src/main/cangjie/src/fields.cj) 校验每种操作的字段个数及可变长度分区。文章和收藏原句的位置使用 UTF-16 单元，与原版 ArkUI 和备份位置一致。词典缓存由每个服务实例单独持有。

## 构建和测试

已验证的主机环境为 Apple Silicon macOS、Xcode 命令行工具、DevEco Studio 26.0.1、HarmonyOS SDK 26.0.1.130、仓颉 1.2.1、Node.js 26 和 Python 3。工程目标和兼容版本均为 26.0.0。原生库目前只编译 ARM64。

在本目录运行以下命令。

```bash
# 初次配置，校验并解压到本工程的 .toolchains/
bash tools/setup.sh

# 构建调试 HAP 并检查库、导出符号、词库和权限
bash tools/build.sh

# 运行仓颉单元测试、Node 回归脚本和词库检查
bash tools/test.sh

# 生成用于设备测试的 HAP
bash tools/build.sh --ohos-test
```

应用构建使用 DevEco 配套的 HarmonyOS 仓颉 SDK。`tools/native.sh ohos` 自动查找 `~/.cangjie-sdk`，也可指定 `DEVECO_CANGJIE_HOME`。设备侧由 [ark_interop 入口](entry/src/main/cangjie/ohos/lexiglow.cj) 注册原生接口。HAP 中保留 `liblexicore.so` 和 `liblexiglow.so`，使用系统仓颉运行时。Node 主机回归使用本地运行时。

主机测试安装脚本使用[仓颉官方下载中心](https://cangjie-lang.cn/download/1.2.1)的 macOS ARM64 OHOS SDK 和[同版本的运行时头文件](https://github.com/cangjielanguage/cangjie_runtime/blob/v1.2.1/runtime/src/Cangjie.h)。编译工具与生成的库均已加入忽略列表。DevEco Studio 安装位置不同时，可设置 `DEVECO_STUDIO_HOME` 指向应用的 `Contents` 目录。Node 测试需要 `node:sqlite` 以及与当前 Node 匹配的 N-API 头文件。

[Hvigor 构建任务](entry/hvigorfile.ts) 在应用打包前调用 `tools/native.sh ohos`。本地测试复用同一份仓颉与 C 代码，在 macOS 上生成 Node 原生模块。平台服务使用模拟接口，数据库回归在主机 SQLite 上执行。原生接口测试覆盖 10 万条备份身份及本机 ID 映射。两个构建目标都检查 HAP 中的 ARM64 库、动态依赖和导出符号。

原版工程仍在上级目录时，还可以执行以下对照测试。该脚本只读上级工程，逐字节核对资源与应用配置。页面源代码对照单独检查 Index 的 47 个构建器、答案动画、导入进度与取消入口、听词预处理文本读取和其他未迁移代码。脚本还对照复习排期、词形、词典结果、中文释义、文章定位和知萤笔记。回忆推荐对照覆盖 30 万条记录和 5,000 个收藏原句，在上海和纽约两个时区运行。

```bash
bash tools/native.sh host
DYLD_LIBRARY_PATH="$PWD/target/host" node tools/stress-index.cjs
DYLD_LIBRARY_PATH="$PWD/target/host" node tools/compare-arkts.cjs ..
DYLD_LIBRARY_PATH="$PWD/target/host" node tools/compare-platform.cjs ..
DYLD_LIBRARY_PATH="$PWD/target/host" node tools/compare-platform.cjs .. stressBackup stressRestore compareDamagedHistory compareBackupWrites
DYLD_LIBRARY_PATH="$PWD/target/host" node tools/compare-platform.cjs .. stressImport
DYLD_LIBRARY_PATH="$PWD/target/host" node -r ./tools/host-core.cjs tools/test-platform.cjs --compare-docx ..
```

[平台和数据库对照脚本](tools/compare-platform.cjs) 在相同的模拟接口和时钟下分别运行两个工程，核对卡片存取和更新顺序、计时内容、WAV 字节、音色排序、查询参数、分享与振动，以及备份转换和错误提示。可在原工程路径后指定检查函数名，例如 `compareForms`、`compareTimers` 或 `compareBackups`。[备份引用压力测试](tools/test-backup-links.cjs) 不依赖原工程，随 `tools/test.sh` 一同运行。

跨时区统计和完整备份对照可单独运行 `compareReports`，实况窗启动、更新、停止及异常恢复可单独运行 `compareLiveCommands`。前者使用内存 SQLite 和固定时钟，还对照了 0、1、5、249、250、251、501 个会话位置的查询结果和次数，覆盖重复编号、并列时间、缺失历史和索引使用，后者仅替换测试对象的可用性判断，不启用系统权限。[备份序列化测试](tools/test-backup-encoder.cjs) 覆盖全部记录类型、控制字符、批次边界及 25,000 条复习记录。DOCX 对照覆盖跨页表格、空单元格、偏移视图、目录损坏和异常 XML。

[练习页面对照](tools/compare-practice.cjs) 通过 `comparePractice` 执行原版和迁移版四个练习页面的控制方法，检查前后台切换、答题、提示、计分、跳题和重试。`compare-arkts.cjs` 分别核对四个练习页的全部渲染代码和未迁移方法。`compareCatalog` 检查首装、重复导入、成员缺失修复、旧版本跳过和增量导入后的数据库快照，以及异常词条的拒绝行为。

[页面业务对照](tools/compare-pages.cjs) 通过 `comparePages` 检查两版的 1,143 组控制方法调用，覆盖单词详情加载与返回、发音回调、词书切换与导入导出、词书筛选与编辑、搜索响应顺序、已学和错题分页、设置与提醒、恢复阅读位置、文末答题、重复划词、关联旧笔记、收藏与生词、筛选、练习入口和工作区跳转。`compare-arkts.cjs` 另行核对这些页面和组件的渲染代码及未迁移方法。

[数字缓冲区与后台导入测试](tools/test-book-work.cjs) 检查偏移视图、最大安全整数、非法数值、负文章编号、跨批重复、异步输入隔离、同时排队、失败恢复和事件循环可响应性。`compareBookTasks` 对照 16 份词书输入和 8 种补全规模，覆盖 5,000 和 50,000 两个上限以及超限拒绝。

[分段预览测试](tools/test-backup-stream.cjs) 覆盖转义符、嵌套数组、跨块中文和表情、重复键、文件截断、损坏编码、取消、短读和 20 MiB 边界。`compareBackups` 用第 1 至 5 版样本执行 484 项对照，将同一批样本分别送入完整字符串和分段预览两条路径，对照原版的结果和错误提示。

[学习页面对照](tools/compare-study.cjs) 通过 `compareStudy` 对照两个工程的实际控制方法，覆盖键盘、时钟回拨、快速切换会话、保存失败和撤销。[大备份压力测试](tools/stress-backup.cjs) 通过 `stressBackup` 在独立的 Node 进程中使用相同的 SQLite 数据和时钟，核对导出字节摘要、5 万条乱序回忆和含 5 万个词条的单本自定义词书。日志中的 `peakKiB` 是整个主机进程的最高常驻内存，包含运行时和测试环境，`growthKiB` 是操作前后最高值的差。`revalidatedKiB` 是嵌套词书从预览到提交前二次校验完成的累计峰值，未执行数据库写入。主机指标不能代替真机内存测量。

`compareDamagedHistory` 检查 5 万条记录中的跨批重复编号、非法类型、数值越界和不存在的单词引用，确认提交前的校验失败不会触及本地设置或数据库。`compareBackupWrites` 检查多字节文件的 20 MiB 上限、用户取消、短写、零字节写入、写入异常和关闭异常。

`stressRestore` 从已有预览对象开始执行提交前校验、单词编号映射和 SQLite 恢复事务。它比较全部 50,000 行写入结果，并检查外键以及调用方对象是否保持不变。测试使用内存数据库，省略真机安全备份文件 I/O 和提交后的词源补全。真实数据库备份失败和事务中断由领域回归中的故障注入测试覆盖。

### 本次主机测量

主机回归通过 29 项仓颉测试和 25 组 Node 测试，其中包含 72 项业务与 SQLite 检查、28 项页面生命周期检查和 19 项听词检查。原版对照另行覆盖 484 项备份样本、6 个损坏的 5 万条回忆备份、27 项 DOCX 边界、597 组学习页、1,080 组练习页和 1,143 组其他页面调用。后台导入覆盖读取途中取消、任务排队和执行中取消、旧错误晚返回、编辑退出、5 页匹配、10 批释义补全、完整词书跳过词典查询和 Unicode 空白边界。

各场景在独立 Node 进程中对原版与本轮迁移版分别运行 3 次。表中为进程峰值常驻内存的中位数，单位为 MiB。上轮迁移版采用同一批样本的历史日志。五个阶段的输出摘要与原版及上轮一致。各行不能相加。

| 测试场景 | 原版 | 上轮迁移版 | 本轮迁移版 |
| --- | ---: | ---: | ---: |
| 从文件预览嵌套 5 万词的单本词书 | 267.14 | 247.45 | 247.52 |
| 同一进程继续完成写库前二次校验 | 395.41 | 264.23 | 259.30 |
| 从文件预览 5 万条乱序回忆 | 227.53 | 190.97 | 185.80 |
| 已有完整字符串，解析 5 万条倒序回忆 | 204.95 | 203.42 | 203.58 |
| 5 万条乱序回忆提交到 SQLite | 264.47 | 248.38 | 249.61 |
| 导出含 5 万条回忆、1.6 万个词条和 2,048 条练习记录的备份 | 331.59 | 262.55 | 262.48 |

5 万词备份预览与上轮相差 0.07 MiB。继续完成二次校验时，累计峰值比上轮低 4.93 MiB，比原版低 136.11 MiB。乱序回忆预览比上轮低 5.17 MiB。SQLite 恢复峰值比上轮高 1.23 MiB。进程峰值包含运行时加载和测试样本准备，微小差异可能来自进程波动。

[词典导入压力测试](tools/stress-import.cjs) 使用 SQLite 迭代游标从 10 万词本地词典补全 5,000 条输入，三轮独立进程的输出摘要与原版一致。首次测试发现逐词进行正则替换会积累大量临时对象。改为直接扫描 UTF-8 两端的空白字符，并在大批次复用堆内存回收机制后，主机峰值从开发中的 1,063.11 MiB 降至 234.86 MiB。同期原版为 224.84 MiB。大词典无需同时保留全部 Word 对象，当前测试仍有 10.02 MiB 的进程峰值差距。单次设备查询、ArkUI 帧耗时和真机内存需要另行测量。

## 设备验收

调试包在 `entry/build/default/outputs/default/entry-default-unsigned.hap`。设备测试包在 `entry/build/default/outputs/ohosTest/entry-ohosTest-unsigned.hap`。两者均未签名。[LexiCoreTest](entry/src/ohosTest/ets/test/LexiCore.test.ets) 包含动态库加载、评分、查词、中文匹配、原句位置、文件解析、事务顺序、卡片编号、计时显示、WAV 文件头、批量历史查询、词书预览、数字索引、后台解析、分批匹配和听词文本、阅读选词、嵌套数组分段扫描、词典映射和备份字段检查。构建设备测试包并不代表已执行真机测试。仍需使用可签名的测试设备核验冷启动、跨日恢复、语音、录音、通知、多窗口、动画和实际界面表现。
