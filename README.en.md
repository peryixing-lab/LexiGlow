<p align="center">
  <img src="./docs/banner.png" alt="LexiGlow" width="100%" />
</p>

<h1 align="center">LexiGlow (词萤)</h1>

<p align="center">
  <strong>Native Offline HarmonyOS English Vocabulary App · Strict Spaced Repetition · 26,071-Entry Lexicon & Home Widgets</strong>
</p>

<p align="center">
  <a href="./README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare"><img src="https://img.shields.io/badge/AppGallery-Huawei%20AppGallery-CF0A2C?style=flat-square" alt="Huawei AppGallery" /></a>
  <a href="https://github.com/peryixing-lab/LexiGlow/releases/latest"><img src="https://img.shields.io/github/v/release/peryixing-lab/LexiGlow?style=flat-square&label=Release&color=D97706" alt="Latest Release" /></a>
  <img src="https://img.shields.io/badge/HarmonyOS-API%2026%20%C2%B7%20Zero%20Network-111111?style=flat-square" alt="HarmonyOS API 26 Zero Network" />
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MITNC--1.0-blue.svg?style=flat-square" alt="MITNC-1.0" /></a>
</p>

<p align="center">
  <a href="https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare"><strong>Download on AppGallery</strong></a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#what-can-this-app-do-for-you">Core Features</a> ·
  <a href="#installation-and-usage">Installation & Usage</a> ·
  <a href="#build-from-source-testing-and-roadmap">Build from Source</a> ·
  <a href="#project-structure-and-privacy-boundaries">Project Structure</a> ·
  <a href="#license-lexicon-copyright-and-contact">License</a>
</p>

---

> **Let every word light up bit by bit** — a native HarmonyOS vocabulary app built for Chinese English learners, featuring zero login, zero ads, and pure offline spaced-repetition scheduling.

Studying vocabulary in short daily bursts with mainstream apps often creates unnecessary friction:

- Login walls, membership paywalls, and splash ads drain half your focus before you even review the first word;
- Online wordbooks stall on subway commutes or weak networks, leaving even basic phonetic playback spinning;
- Wordbooks track progress in isolation so high-frequency CET-4, CET-6, and Postgraduate Exam words get repeated three times, while lacking Chinese meaning recall and full-sentence reading reinforcement;
- Importing custom TXT / CSV / Excel / Word DOCX word lists or migrating study history offline across devices is often locked behind closed cloud services.

**`LexiGlow (词萤)`** runs natively on **HarmonyOS (API 26)** around **pure local storage and strict V1 spaced-repetition scheduling**, combining 5 built-in ECDICT wordbooks, a standalone 15,255-headword lookup dictionary, offline Core Speech Kit pronunciation, and `2×2 / 2×4` home-screen widgets to help you steadily grow your vocabulary in just a few minutes a day.

---

## Screenshots

<p align="center">
  <img src="docs/screenshots/dock-light.png" alt="Light Theme" width="240"/>
  &nbsp;&nbsp;
  <img src="docs/screenshots/dock-dark.png" alt="Dark Theme" width="240"/>
</p>

---

## What Can This App Do for You

### 1. Five Built-In Offline Wordbooks & Standalone Lookup Dictionary

Includes 5 offline wordbooks totaling **26,071 entries and 10,689 unique headwords**, sourced from [ECDICT](https://github.com/skywind3000/ECDICT) (MIT License). Shared headwords sync study progress across wordbooks without double-counting. Starting in `v1.3.0`, a **standalone 15,255-headword offline lookup dictionary** provides unified candidates for reading, full-dictionary search, and system word capture:

| Wordbook | Entries |
| :--- | ---: |
| CET-4 · ECDICT Wordbook | 3,849 |
| CET-6 · ECDICT Wordbook | 5,407 |
| Postgraduate Exam (考研) · ECDICT Wordbook | 4,801 |
| IELTS · ECDICT Wordbook | 5,040 |
| TOEFL · ECDICT Wordbook | 6,974 |

### 2. Strict Spaced-Repetition Scheduling & Dynamic Daily Plans

- **V1 Interval Scheduling (Product Spec Section 13)**: Uses a three-tier self-assessment (**Unknown / Fuzzy / Known**) and categorizes memory strength per Section 8.2 (`0–24` Unfamiliar, `25–49` Fuzzy, `50–74` Familiar, `75–100` Mastered). Selecting "Known" starts at `+12`, reaching `60` (Familiar) after 5 consecutive "Known" ratings and `84` (Mastered) after 7. On upgrade, legacy strength floors are rolled back based on full historical ratings while preserving saved review timestamps and progress:

| Rating | Strength Delta | Next Interval |
| :--- | :--- | :--- |
| **Unknown** | −20 | 10 minutes (resets to L0) / 12 hours |
| **Fuzzy** | +5, capped at 100, level unchanged | Current base interval × 0.6 |
| **Known** | +12, capped at 100, level +1 | Next level base interval: 1 → 3 → 7 → 14 → 30 → 60 days |

- **Dynamic Daily Plan**: Schedules tasks based on the user's saved daily new-word target (legacy busy-level and exam modes no longer alter this count). When due words exceed `100`, they are released in batches based on the day's starting backlog. New daily plans are automatically generated across local midnight without resetting long-term progress; today's progress tracks new words and review counts separately, requiring both targets to be met for completion. Review-only days still count as active study days without inflating deduplicated word counts.

### 3. Chinese Meaning Challenge, Sentence Recall & Curated Readings

- **Chinese Meaning Challenge**: Launch a round of up to `10` Chinese meaning challenges from the Home screen. Questions are randomly drawn only from words with study history (without repeats within a round), accepting any complete Chinese definition in the dictionary (tolerant of part-of-speech labels, punctuation, parenthetical notes, and natural adjective phrasing) with independent scoring. The Wordbook view lets you browse studied words in reverse chronological order of first study date; reviews do not alter the first-study date, favoriting unstudied words does not add them to challenges or studied lists, and custom definitions from the current wordbook are prioritized.
- **Sentence Recall & Pending Words (v1.3)**: Save unlisted words encountered while reading as pending items, then convert them into entries and source sentences once you fill in definitions (without auto-inflating daily tasks). "My Sentences" supports search, source filtering, target-word confirmation, recommendation pausing, and up to `5` cross-day sentence recall prompts per day (practice never alters spaced-repetition scheduling).
- **18 Tiered Curated Short Passages (v1.3)**: Supports level/topic filtering, estimated reading time, resume reading, recommendation rationale, `36` comprehension questions, and `54` bilingual word hints and collocations (proper-noun persona notes clearly explain passage context; see [v1.3 Reading Content Notes](docs/V1.3_READING_CONTENT.md)).

### 4. V2 Immersive Study Tools, Home Widgets & Offline Speech

- **V2 Study Toolkit**: Includes bedtime recap, background listening, spelling speed-drill and familiar-word micro-spelling, curated word roots/confusables/collocations, vocabulary star map, fill-light mode, response-time scheduling with backlog buffering, desk study companion, full study keyboard shortcuts, and optional haptics (official PC text selection and system share provide local matching confirmation entry points; Live View and lock-screen cards retain entitlement-configuration readiness; see [V2 Implementation Notes](docs/UPGRADE_V2_IMPLEMENTATION.md)).
- **Offline System Voice Pronunciation**: Integrates Huawei [Core Speech Kit](https://developer.huawei.com/consumer/cn/sdk/core-speech-kit/) offline system voices, prioritizing dedicated English voices (if missing on a device, users can proactively download them offline via **Me → Study Preferences → Word Pronunciation**, with bilingual system voices as fallback). Auto-pronunciation is off by default and can be triggered manually via the speaker button; no MeloTTS / ONNX Runtime / Flite models are bundled, and no network permission is requested.
- **ArkTS Home Widgets & Gentle Reminders**: Two home-screen widgets jump straight to **Word Details / Today's Study / Due Reviews / 3-Minute Quick Study**. Gentle reminders request notification permission only after explicit user opt-in, push reminders at the configured time when daily new words are below target, skip the current day via system calendar exclusion rules once the target is met while preserving future recurrence, cancel old schedules on time changes, and stop immediately when disabled.

| Widget | Size | Displayed Content |
| :--- | :--- | :--- |
| **Word of the Day** | `2×2` | Recommended word of the day with phonetics |
| **Today's Plan** | `2×4` | New-word / review progress & quick entry points |

### 5. Multi-Format Wordbook Import/Export & Study Backup (v5)

- **Import Support**: UTF-8 JSON, CSV (including BOM, quoted fields, and multi-line examples), TXT (multiple delimiter formats), and Word **DOCX** (including Chinese tables and body lines). Headword-only entries auto-fill definitions from the local dictionary first; unmatched items must be filled manually in the import preview before saving.
- **Study Backup (v5) & Wordbook Export**: Wordbook export supports JSON / CSV / TXT (wordbook entries only, excluding study progress). Study backups use JSON to preserve full study records, articles, exact source-sentence word forms, reading positions, word-by-word drills, recall scores, and pending words (backward compatible with v1–v4 backups; new versions require re-confirming target words in sentences and reset recall scores, and reject restores missing required word references). Export JSON via **Me → Export Study Data** and overwrite-restore on another device via **Restore Progress from Backup** (reminder schedules and system authorizations retain the target device's configuration). All file I/O uses the system `DocumentViewPicker`, requiring zero storage permissions.

---

## Installation and Usage

- **Huawei AppGallery (Recommended)**: Download the official signed release directly from [Huawei AppGallery · LexiGlow (词萤)](https://appgallery.huawei.com/app/detail?id=com.lovexjy.lexiglow&channelId=SHARE&source=appshare).
- **GitHub Releases**: Check [Releases](https://github.com/peryixing-lab/LexiGlow/releases/latest) for release notes and archives.
- **Offline Speech Tip**: English pronunciation uses offline system voices; if your device does not have one preinstalled, download it on demand under **Me → Study Preferences → Word Pronunciation**.

---

## Project Structure and Privacy Boundaries

### Local Storage & Visual Experience

- **100% Offline Privacy**: V1 **requires no login**, requests zero network permissions, and sends zero network requests. All study progress is stored locally in RDB (`ciying.db`) and Preferences; every study assessment commits `progress`, `review_record`, `daily_plan`, `daily_summary`, and `study_session` atomically inside a single official `Transaction`, rolling back cleanly on failure.
- **Dual Themes & Immersive Light**: Light mode pairs a `#F6F2E4` warm cream canvas with cream cards and luminous yellow accents; dark mode pairs neutral charcoal with `#FFD45C` gold and `#665000` warm amber cards (primary text contrast ~`6.86:1`). Uses `ohos.arkui.UIMaterial.state` native `ImmersiveMaterial` floating dock (`56 vp` height, `8 vp` bottom offset, zero-height transparent mask) and `Navigation BarStyle.STACK` + `ScrollEffectType.GRADUAL_BLUR` progressive blur title bar; supports accessibility font scaling and dual-column tablet / 2in1 layouts (max width `1200vp`).

<details>
<summary>Expand to view: Full project directory tree and storage table mapping</summary>

```text
LexiGlow (词萤)
│
├── Platform: HarmonyOS API 26 / Stage Model / ArkTS
├── Build: DevEco Studio + Hvigor
│
├── entry/src/main/ets/
│   ├── pages/              # Main pages (Home, Wordbooks, Stats, Me)
│   ├── components/         # ImmersiveDock floating bottom bar
│   ├── model/              # Data models (Word, WordProgress, DailyPlan, …)
│   ├── repository/         # Data access layer (DatabaseManager, LearningRepository, Schema 6)
│   ├── service/            # Business logic
│   │   ├── ReviewScheduler  # Pure-function spaced-repetition scheduler
│   │   ├── LearningService  # Study session management
│   │   ├── AudioService     # Built-in English TTS / offline system pronunciation
│   │   ├── DocxReader       # Safe DOCX parser
│   │   ├── TransferService  # Import and export
│   │   ├── FormService      # Home widget updates
│   │   └── ReminderService  # Agent reminders
│   ├── store/              # UserSettingsStore (Preferences persistence)
│   ├── widget/pages/       # DailyWordCard, TodayPlanCard
│   └── utils/              # TimeUtils and helpers
│
├── entry/src/main/resources/rawfile/wordbooks/
│   └── catalog.json        # Five wordbook JSON datasets (offline lexicon v2)
│
└── tools/
    ├── build_dictionary.py  # Build lexicon from ECDICT CSV
    ├── verify_dictionary.py # Lexicon schema and content verification
    └── test-*.cjs           # Platform service, speech, UI lifecycle & v1.3 reading regression scripts
```

| Data Category | Storage Mechanism |
| :--- | :--- |
| Lexicon, study progress, review logs | HarmonyOS RDB (SQLite), `ciying.db` (Schema 6) |
| User settings, daily plan | Preferences (key-value persistence) |
| Widget snapshots | Preferences (compact JSON) |

</details>

---

## Build from Source, Testing, and Roadmap

- **Requirements**: **DevEco Studio 26.0.1** (with HarmonyOS API 26.0.1 Release SDK `26.0.1.130`, compatible with `26.0.0`), **Node.js** (for regression scripts), and **Python 3** (for lexicon building and verification).
- **Current Version**: Project version **`v2.0.0`** (`versionCode: 200620000`, Bundle ID: `com.lovexjy.lexiglow`). Local builds and AppGallery releases are verified separately (exact past-exam frequencies and full FSRS scheduling remain planned future work).

<details>
<summary>Expand to view: HAP build, regression verification suite, lexicon build, and on-device test commands</summary>

```sh
# 1. Build HAP
hvigorw assembleHap --mode module -p module=entry@default -p product=default

# 2. Platform service, audio flow, UI lifecycle, and v1.3 dictionary/reading regression checks
node tools/test-platform.cjs
node tools/test-pronunciation.cjs
node tools/test-audio-flow.cjs
node tools/test-ui-lifecycle.cjs
node tools/test-lookup-dictionary.cjs
node tools/test-sentence-recall.cjs
node tools/test-pending-words.cjs
node tools/test-curated-reading.cjs

# 3. Rebuild and verify lexicon from ECDICT CSV
python3 tools/build_dictionary.py /path/to/ecdict.csv
python3 tools/verify_dictionary.py

# 4. On-device unit tests (DOCX / TXT / CSV round-trips, etc.)
hdc shell aa test -b com.lovexjy.lexiglow -m entry_test \
  -s unittest OpenHarmonyTestRunner \
  -s class PlatformNativeTest -w 20
```

> Note: Speech regression tests cover voice querying, user-initiated downloads, cancellation, and playback completion callbacks; actual voice availability and audio quality still require testing on physical hardware.

</details>

| Phase | Status | Scope |
| :--- | :--- | :--- |
| **MVP** | ✅ Implemented | CET-4 lexicon, study/review loop, spaced-repetition scheduler, RDB + Preferences, basic stats |
| **V1.0** | ✅ Implemented | Five wordbooks, favorites/vocabulary notebook, 3-minute quick study, home widgets, light/dark themes, 28-day study calendar, import/export |
| **V1.3** | ✅ Implemented Locally | Standalone offline lookup dictionary, word-form candidates, sentence recall, 18 tiered passages, pending words & backup v5 |
| **V2 Upgrade** | ✅ Integrated | Bedtime recap, background listening, spelling drill, roots/confusables/collocations, vocab star map, shortcuts, etc. (see [V2 Implementation Notes](docs/UPGRADE_V2_IMPLEMENTATION.md)) |
| **Future Roadmap** | 🔜 Planned | FSRS algorithm, exact exam-frequency weights, AI example sentences/nuance notes, automatic account sync |

---

## License, Lexicon Copyright, and Contact

- **Application and original examples** are licensed under [MITNC-1.0](LICENSE). See the bundled [LexiGlow-MITNC-1.0.txt](entry/src/main/resources/rawfile/licenses/LexiGlow-MITNC-1.0.txt).
- The license excludes Anthropic and the other parties defined in Section 2. Redistributors must retain the copyright and permission notices and Section 2.
- **Built-In Wordbooks & Lookup Dictionary Copyright**: Data derived from [skywind3000/ECDICT](https://github.com/skywind3000/ECDICT) (pinned commit `bc015ed`, 2025-03-28), licensed under the [MIT License (ECDICT)](entry/src/main/resources/rawfile/licenses/ECDICT-MIT.txt).
- **Original Graphics & Voice Notice**: The app icon `ciying_icon.svg` (warm cream background + dark gray folded word card + luminous dot) is an original vector artwork; English speech synthesis is provided and managed by on-device Huawei system speech services without bundling TTS models or inference engines inside the app.
- **Feedback & Suggestions**: Feel free to reach out at [peryixing@Gmail.com](mailto:peryixing@Gmail.com).
