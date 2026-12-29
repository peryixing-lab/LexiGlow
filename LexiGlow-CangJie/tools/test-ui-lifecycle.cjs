/* Tests real component method bodies after removing ArkUI builder syntax and decorators.
 * No component logic is reimplemented here. Native UI rendering remains a separate device check. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require(process.env.LEXIGLOW_TYPESCRIPT || path.join(
  process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
  'plugins/openharmony/ace-server/node_modules/typescript'));
const root = path.resolve(__dirname, '..');
const ets = path.join(root, 'entry/src/main/ets');
require.extensions['.ets'] = (module, filename) => {
  const output = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, fileName: filename
  });
  module._compile(output.outputText, filename);
};
const experienceModels = require(path.join(ets, 'model/ExperienceModels.ets'));
const articleModels = require(path.join(ets, 'model/ArticleModels.ets'));
const experienceUtils = require(path.join(ets, 'utils/ExperienceUtils.ets'));
const practiceClock = require(path.join(ets, 'utils/PracticeClock.ets'));
const spellingUtils = require(path.join(ets, 'utils/SpellingUtils.ets'));
const clozeUtils = require(path.join(ets, 'utils/ClozeBuilder.ets'));
const modelsSource = ts.transpileModule(fs.readFileSync(path.join(ets, 'model/AppModels.ets'), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }
}).outputText;
const models = {};
new Function('exports', modelsSource)(models);
const timeSource = ts.transpileModule(fs.readFileSync(path.join(ets, 'utils/TimeUtils.ets'), 'utf8'), {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }
}).outputText;
const timeUtils = {};
new Function('exports', timeSource)(timeUtils);
const drain = async () => { for (let i = 0; i < 8; i++) { await new Promise(resolve => setImmediate(resolve)); } };
const deferred = () => {
  let resolve, reject;
  const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
  return { promise, resolve, reject };
};

class Stack {
  constructor() { this.paths = []; this.preloaded = []; }
  pushPathByName(name, param) { this.paths.push({ name, param }); }
  replacePathByName(name, param) { this.paths.pop(); this.pushPathByName(name, param); }
  async preloadPath(info, options) { this.preloaded.push({ info, options }); }
  clear() { this.paths = []; }
  pop() { return this.paths.pop(); }
  size() { return this.paths.length; }
  getAllPathName() { return this.paths.map(item => item.name); }
  disableAnimation(value) { this.animationDisabled = value; }
}
class PathInfo {
  constructor(name, param) { this.name = name; this.param = param; }
}
class Modifier { expandSafeArea() { return this; } offset() { return this; } }

function loadComponent(filename, name, service, extra = {}) {
  const source = fs.readFileSync(path.join(ets, filename), 'utf8');
  const builderMatch = source.match(/\n  @Builder\r?\n/);
  const firstBuilder = builderMatch ? builderMatch.index : -1;
  const build = source.indexOf('\n  build()');
  const ends = [firstBuilder, build].filter(index => index >= 0);
  assert.ok(ends.length > 0, `${name} must have an identifiable ArkUI builder boundary`);
  // Index defines the back handler after its ArkUI builders.
  const backHandler = name === 'Index' ? source.match(/\n  private leaveRoute\([^]*?\n  \}/)?.[0] : '';
  let logic = source.slice(0, Math.min(...ends)) + backHandler + '\n}\n';
  logic = logic.replace(/^import .*;\s*$/gm, '').replace(/@(Entry|ComponentV2|Component|Monitor)(?:\([^\n]*\))?\s*/g, '')
    .replace(/@(Local|Param|Event|State|BuilderParam)\s+/g, '').replace(/export\s+struct\s+/, 'export class ')
    .replace(/(^|\n)struct\s+/, '$1export class ');
  const output = ts.transpileModule(logic, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, fileName: name + '.ts'
  }).outputText;
  const storage = new Map();
  const timers = new Map();
  const motion = { reduced: false, failRead: false, failListen: false,
    listeners: new Set(), added: [], removed: [] };
  let nextTimer = 0;
  const instanceService = { getInstance: () => service };
  const noOpAudio = { getInstance: () => ({ async stop() {}, isActive: () => false,
    release() {}, speak: async () => {} }) };
  const context = { eventHub: { on() {}, off() {}, emit() {} }, getApplicationContext: () => ({ setColorMode() {} }) };
  const stubs = {
    ...require(path.join(ets,'service/PracticePageState.ets')),
    ...require(path.join(ets,'service/HomePageState.ets')),
    ...require(path.join(ets,'service/LibraryPageState.ets')),
    ...require(path.join(ets,'service/BookImportTask.ets')),
    ...models, ...experienceModels, ...articleModels, ...experienceUtils, ...timeUtils, ...practiceClock, ...spellingUtils, ...clozeUtils,
    PracticeJournal: class { beginQuestion() {} pause() {} resume() {} async record() {} },
    ExperienceService: { getInstance: () => ({ async attempts() { return []; } }) },
    ArticleService: { getInstance: () => ({ async recommendations() { return []; } }) },
    exports: {}, LearningService: instanceService,
    AudioFlowService: noOpAudio, AudioService: noOpAudio,
    PronunciationPresenter: class { cancel() {} async play() {} async setup() {} },
    LiveStudyService: { getInstance: () => ({ async stop() {}, async start() {}, async update() {} }) },
    HapticService: { pulse() {}, complete() {} }, FormService: { async update() {} },
    ReminderService: { async cleanupLegacyTests() {}, async syncDailyProgress() {} },
    SharedWordService: { wordsFromText: text => text.split(/\s+/).filter(Boolean) },
    AppStorage: { get: key => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) },
    Scroller: class { constructor() { this.scrolls = []; } scrollTo(options) { this.scrolls.push(options); } },
    TabsController: class { changeIndex(_index) {} }, CommonModifier: Modifier,
    UIUtils: { flushUIUpdates() {} },
    NavPathStack: Stack, NavPathInfo: PathInfo, SafeAreaType: { SYSTEM: 1 }, SafeAreaEdge: { TOP: 1, BOTTOM: 2 },
    TabBarStyle: { BOTTOM: 0, SIDEBAR: 1, SIDEBAR_ADAPTABLE: 2 },
    TabBarDisplayMode: { BOTTOM_TABBAR: 0, SIDEBAR: 1 },
    TabsSidebarDisplayStyle: { EMBED: 0, DISPLACE: 1 },
    BarPosition: { Start: 0, End: 1 },
    BlurStyle: { NONE: 0, COMPONENT_ULTRA_THIN: 1 },
    Color: { Transparent: 'transparent' },
    ...require(path.join(ets, 'utils/ResponsiveLayout.ets')),
    ...require(path.join(ets, 'utils/PageTransitions.ets')),
    deviceInfo: { deviceType: 'phone', apiAvailable: () => false },
    uiMaterial: { ImmersiveMaterial: class {}, ImmersiveStyle: { ULTRA_THIN: 1, THIN: 2 }, isImmersiveMaterialSupported: () => true },
    curves: { springMotion: () => ({}), cubicBezierCurve: () => ({}) },
    NavigationSystemTransitionType: { DEFAULT: 0, NONE: 1, TITLE: 2, CONTENT: 3, FADE: 4, EXPLODE: 5, SLIDE_RIGHT: 6, SLIDE_BOTTOM: 7 },
    ConfigurationConstant: { ColorMode: { COLOR_MODE_DARK: 0, COLOR_MODE_LIGHT: 1, COLOR_MODE_NOT_SET: -1 } },
    INTEGRATED_TITLE_HEIGHT: 64, WORKSPACE_TITLE_HEIGHT: 84, adaptiveWindowState: () => ({ titleButtonInset: 0 }), $r: resource => resource,
    setInterval: callback => { const id = ++nextTimer; timers.set(id, callback); return id; },
    clearInterval: id => timers.delete(id), setTimeout: callback => { const id = ++nextTimer; timers.set(id, callback); return id; },
    clearTimeout: id => timers.delete(id), Curve: { Linear: 0, EaseOut: 1, Friction: 2, Sharp: 3 }, KeyCode: {},
    accessibility: {
      isAnimationReduceEnabledSync() {
        if (motion.failRead) { throw new Error('motion setting unavailable'); }
        return motion.reduced;
      },
      onAnimationReduceStateChange(callback) {
        if (motion.failListen) { throw new Error('motion subscription unavailable'); }
        motion.added.push(callback); motion.listeners.add(callback);
      },
      offAnimationReduceStateChange(callback) { motion.removed.push(callback); motion.listeners.delete(callback); }
    },
    TransitionEffect: (() => {
      const makeEffect = (kind, extraProps = {}) => ({
        kind,
        ...extraProps,
        combine(other) { return makeEffect('combine', { first: this, second: other }); },
        animation(options) { return makeEffect(this.kind, { ...extraProps, options }); }
      });
      return {
        IDENTITY: Symbol('identity'),
        OPACITY: makeEffect('opacity'),
        translate(options) { return makeEffect('translate', { translate: options }); },
        asymmetric(appear, disappear) { return makeEffect('asymmetric', { appear, disappear }); }
      };
    })(),
    window: { async getLastWindow() { return { async setWindowKeepScreenOn() {} }; } },
    ...extra
  };
  const names = Object.keys(stubs);
  new Function(...names, output)(...names.map(key => stubs[key]));
  const instance = new stubs.exports[name]();
  instance.getUIContext = () => ({ getHostContext: () => context, animateTo(_options, change) { change(); },
    getPromptAction: () => ({ showToast() {} }), getFocusController: () => ({ clearFocus() {} }) });
  return { instance, storage, timers, motion, stubs };
}

function word(id, spelling) { const result = new models.Word(); result.id = id; result.word = spelling; result.meaning = '微光'; return result; }
function snapshot() { const result = new models.AppSnapshot(); result.settings.onboarded = true; return result; }
function session(item) { const result = new models.StudySession(); result.mode = 'today'; result.items = [{ word: item, type: 'review' }]; return result; }

async function testImportOwnership() {
  const picker=deferred(), dictionary=deferred(), oldFailure=deferred(), fresh=deferred();
  const list=[word(1, 'glow')];
  let fetches=0;
  const service={resolveImportWords:async rows=>{ fetches++; return fetches===1 ? dictionary.promise : rows; }};
  const transfer={importFile:()=>picker.promise,parseAsync:async()=>({name:'新词书',words:list})};
  const {instance:page,stubs}=loadComponent('pages/Index.ets','Index',service,{TransferService:transfer});
  const log=[];
  page.toast=m=>log.push(m);
  const opened=()=>page.pathStack.pushPathByName('Import','');
  const close=()=>{page.leaveRoute('Import');assert.equal(page.busy,false);assert.equal(page.importProgress,'');};
  opened();
  const old=page.importFile();
  assert.equal(page.busy,true);
  close();
  opened();
  const middle=page.importPasted();
  await drain();
  picker.resolve({name:'过期的文件',words:list});
  await old;
  assert.equal(page.busy,true,'stale picker must not release a new import');
  assert.equal(fetches,1,'stale picker must not start lookup');
  close();
  opened();
  transfer.importFile=()=>oldFailure.promise;
  const failed=page.importFile();
  close();
  opened();
  transfer.importFile=()=>fresh.promise;
  const current=page.importFile();
  const task=stubs.BookImportTask.current(page);
  dictionary.resolve([word(2,'stale')]);
  oldFailure.reject(new Error('stale file error'));
  await Promise.all([middle,failed]);
  assert.equal(page.busy,true);
  assert.equal(stubs.BookImportTask.current(page),task);
  assert.deepEqual(page.pathStack.getAllPathName(),['Import']);
  assert.deepEqual(log,[]);
  fresh.resolve({name:'最终词书',words:list});
  await current;
  assert.equal(page.importName,'最终词书');
  assert.equal(page.pendingWords[0].word,'glow');
  assert.deepEqual(page.pathStack.getAllPathName(),['Import','ImportPreview']);
  assert.equal(page.busy,false);
  assert.equal(page.importProgress,'');
  assert.equal(stubs.BookImportTask.current(page),undefined);
  assert.throws(()=>task.check(),/取消/);
  page.editWord(page.pendingWords[0],0);
  page.editHeadword='stale';
  const saving=page.saveEditedWord();
  page.leaveRoute('EditWord');
  await saving;
  assert.deepEqual(page.pathStack.getAllPathName(),['Import','ImportPreview']);
  assert.equal(page.pendingWords[0].word,'glow');
  assert.equal(page.busy,false);
  assert.deepEqual(log,[]);
}

async function testSpellingSaveRestart() {
  const gate = deferred(), saved = [];
  const service = {
    getSpellingWords: async () => [word(2, 'shine')], getPracticeResults: async () => [],
    async savePracticeResult(...values) { saved.push(values); if (saved.length === 1) { await gate.promise; } }
  };
  const { instance: page, timers } = loadComponent('pages/SpellingChallengePage.ets', 'SpellingChallengePage', service);
  page.active = true; page.words = [word(1, 'glow')]; page.correctCount = 1; page.clock.resume();
  page.complete = true; page.loading = false;
  const saving = page.saveResult(); await drain();
  const previousVersion = page.version;
  await page.start();
  // The page may disable restart until persistence ends, or start a separately versioned round.
  const restarted = page.version !== previousVersion;
  gate.resolve(); await saving; await drain();
  if (restarted) {
    assert.equal(page.saved, false, 'an old result must not mark the new round already saved');
  } else { await page.start(); }
  page.correctCount = 1; page.finish(); await drain();
  assert.equal(saved.length, 2, 'both completed rounds must receive their own durable result');
  assert.deepEqual(saved.map(values => values.slice(0, 3)), [['spelling', 1, 1], ['spelling', 1, 1]]);
  page.aboutToDisappear(); assert.equal(timers.size, 0);
}

async function testSpellingHistoryFailurePreservesSavedResult() {
  let saves = 0, queries = 0;
  const result = { id: 1, mode: 'spelling', correct: 1, total: 1 };
  const service = {
    async savePracticeResult() { saves++; },
    async getPracticeResults() {
      queries++;
      if (queries === 1) { throw new Error('history read unavailable'); }
      return [result];
    }
  };
  const { instance: page } = loadComponent('pages/SpellingChallengePage.ets', 'SpellingChallengePage', service);
  page.active = true; page.words = [word(1, 'glow')]; page.correctCount = 1;
  page.complete = true; page.loading = false; page.clock.resume();
  await page.saveResult();
  assert.equal(page.saved, true, 'a committed score remains saved even if the history query fails');
  assert.equal(page.error, '', 'history errors must not claim a committed score was not saved');
  assert.ok(page.historyError);
  await page.saveResult();
  assert.equal(saves, 1, 'the failed history query must not duplicate an already committed score');
  await page.loadResults();
  assert.equal(page.historyError, ''); assert.deepEqual(page.results, [result]);
  assert.equal(saves, 1, 'the history retry only rereads results');
}

async function testSpellingSaveFailureStillRetries() {
  let saves = 0;
  const service = {
    async savePracticeResult() {
      saves++;
      if (saves === 1) { throw new Error('score write unavailable'); }
    },
    async getPracticeResults() { return []; }
  };
  const { instance: page } = loadComponent('pages/SpellingChallengePage.ets', 'SpellingChallengePage', service);
  page.active = true; page.words = [word(1, 'glow')]; page.correctCount = 1;
  page.complete = true; page.loading = false; page.clock.resume();
  await page.saveResult();
  assert.equal(page.saved, false); assert.ok(page.error); assert.equal(page.saving, false);
  await page.saveResult();
  assert.equal(page.saved, true); assert.equal(page.error, ''); assert.equal(saves, 2);
}

async function testDictationIsIndependentAndPauses() {
  const realNow = Date.now;
  let now = 100000, audioStops = 0;
  const spoken = [], saved = [];
  Date.now = () => now;
  try {
    const service = {
      getSpellingWords: async () => [word(1, 'glow')],
      getSettings: () => ({ hapticsEnabled: false }),
      getPracticeResults: async () => [
        { id: 1, mode: 'spelling', correct: 1, total: 1 },
        { id: 2, mode: 'dictation', correct: 0, total: 1 }
      ],
      async savePracticeResult(...values) { saved.push(values); }
    };
    const { instance: page, timers } = loadComponent('pages/SpellingChallengePage.ets', 'SpellingChallengePage', service, {
      PronunciationPresenter: class {
        cancel() {}
        async play(text, ui, current, update) {
          if (current()) { spoken.push(text); update('ready', ''); }
        }
      },
      AudioService: { getInstance: () => ({ stop() { audioStops++; } }) }
    });
    page.initialMode = 'dictation'; page.aboutToAppear(); await drain();
    assert.equal(page.mode, 'dictation'); assert.deepEqual(spoken, ['glow']);
    assert.deepEqual(page.letters, [], 'the target letters must not enter the dictation tile model');
    assert.deepEqual(page.results.map(result => result.mode), ['dictation']);
    now += 3500; page.tick(); assert.equal(page.remaining, 87);
    page.visibilityListener(false); assert.equal(timers.size, 0);
    const before = audioStops;
    now += 300000; page.visibilityListener(true); assert.equal(page.remaining, 87);
    now += 1000; page.tick(); assert.equal(page.remaining, 86);
    page.answer = 'lo'; page.submit();
    assert.equal(page.correct, false, 'a middle-letter answer cannot pass dictation');
    await drain(); page.next(); await drain();
    assert.equal(saved.length, 1); assert.deepEqual(saved[0].slice(0, 3), ['dictation', 0, 1]);
    assert.equal(saved[0][3], 4500, 'the saved duration excludes the five minutes in the background');
    assert.ok(audioStops > before, 'finishing cancels pronunciation');
    page.aboutToDisappear(); assert.equal(timers.size, 0);
  } finally { Date.now = realNow; }
}

async function testClozeSelectionAndSaveAreSingleFlight() {
  const first = word(1, 'river'); first.meaning = 'n. 河流';
  first.example = 'A bridge crosses the river.'; first.translation = '一座桥横跨这条河。';
  const distractors = [word(2, 'forest'), word(3, 'garden'), word(4, 'market')];
  const question = clozeUtils.buildClozeQuestion(first, [first, ...distractors]);
  assert.ok(question);
  const gate = deferred(), saved = [];
  const service = {
    getSettings: () => ({ hapticsEnabled: false }),
    getPracticeResults: async () => [
      { id: 1, mode: 'dictation' }, { id: 2, mode: 'cloze' }
    ],
    async savePracticeResult(...values) { saved.push(values); await gate.promise; }
  };
  const { instance: page } = loadComponent('pages/ClozeChallengePage.ets', 'ClozeChallengePage', service);
  page.active = true; page.loading = false; page.questions = [question]; page.clock.resume();
  const right = question.options.find(option => option.wordId === first.id);
  page.select(right); page.select(right);
  assert.equal(page.correctCount, 1, 'double taps cannot add a second correct answer');
  await drain(); page.next(); await drain();
  await page.start(); assert.equal(page.questions[0], question, 'a pending save blocks a new round');
  await page.saveResult(); assert.equal(saved.length, 1, 'repeated saves share the one pending write');
  gate.resolve(); await drain();
  assert.equal(page.complete, true); assert.equal(page.saved, true);
  assert.deepEqual(saved[0].slice(0, 3), ['cloze', 1, 1]);
  assert.deepEqual(page.results.map(result => result.mode), ['cloze']);
  page.aboutToDisappear();
}

async function testClozeIgnoresExamplesLoadedAfterLeaving() {
  const gate = deferred();
  const service = { getChallengeWords: async () => [word(1, 'river')], getPracticeResults: async () => [] };
  const { instance: page } = loadComponent('pages/ClozeChallengePage.ets', 'ClozeChallengePage', service, {
    OriginalExampleService: { supplement: () => gate.promise }
  });
  page.aboutToAppear(); await drain();
  page.aboutToDisappear();
  gate.resolve([word(1, 'river'), word(2, 'forest'), word(3, 'garden'), word(4, 'market')]);
  await drain();
  assert.deepEqual(page.questions, [], 'a delayed content load cannot publish to a departed page');
  assert.equal(page.clock.duration(), 0);
}

async function testAudioFlowReplayKeepsRetainedQueue() {
  const calls = [];
  const flowService = {
    async resume() { calls.push(['resume']); },
    async start(words, context) { calls.push(['start', words.map(item => item.id)]); assert.ok(context); }
  };
  const { instance: page } = loadComponent('pages/AudioFlowPage.ets', 'AudioFlowPage', {}, {
    AudioFlowState: class { constructor() { this.status = 'idle'; this.total = 0; this.word = word(0, ''); } },
    AudioFlowService: { getInstance: () => flowService }
  });
  // Reopening during background playback intentionally supplies no replacement words.
  page.available = []; page.flow = { status: 'completed', total: 1 };
  await page.control();
  assert.deepEqual(calls, [['resume']], 'replay must reuse the completed service queue instead of starting an empty one');
  page.available = [word(2, 'shine')]; page.flow = { status: 'idle', total: 0 };
  await page.control();
  assert.deepEqual(calls, [['resume'], ['start', [2]]], 'a fresh idle page still starts its selected words');
}

async function testLearnedDatePickerOnlyOffersKnownDates() {
  const queries = [], dialogs = [];
  const service = { async getLearnedWords(...args) { queries.push(args); return []; } };
  const { instance: page } = loadComponent('pages/LearnedWordsPage.ets', 'LearnedWordsPage', service, {
    dateKey: timestamp => new Date(timestamp).toLocaleDateString('sv-SE')
  });
  page.getUIContext = () => ({ showDatePickerDialog: options => dialogs.push(options) });
  page.dates = [{ date: '', count: 2 }];
  assert.equal(page.hasKnownDates(), false, 'unknown legacy dates must use the static date label');
  page.pickDate(); assert.equal(dialogs.length, 0);
  page.dates = [{ date: '2026-10-09', count: 1 }, { date: '2026-10-08', count: 1 }, { date: '', count: 2 }];
  assert.equal(page.hasKnownDates(), true);
  page.pickDate(); assert.equal(dialogs.length, 1);
  assert.equal(dialogs[0].selected.getDate(), 9, 'the picker starts from a real dated learning day');
  dialogs[0].onDateAccept(new Date(2026, 9, 8)); await drain();
  assert.equal(page.selectedDate, '2026-10-08'); assert.equal(queries[0][0], '2026-10-08');
}

async function testQuietCompletesWithoutTimer() {
  const { instance: page, timers } = loadComponent('pages/QuietReviewPage.ets', 'QuietReviewPage', {});
  page.active = true; page.words = [word(1, 'glow')]; page.mode = 'night';
  page.elapsedBeforePause = 30000; page.index = 0;
  page.run();
  assert.equal(page.complete, true, 'the resumed first tick should finish the final word');
  assert.equal(timers.size, 0, 'the completed final tick must not create a new interval');
  assert.equal(page.timer, -1);
}

async function testFamilyWordPublishesAtomically() {
  const progressGate = deferred();
  const original = word(1, 'glow'), related = word(2, 'shine');
  const service = {
    getWord: async () => related, getProgress: () => progressGate.promise,
    getHistory: async () => [], getWordEnrichment: async () => new models.WordEnrichment()
  };
  const { instance: page } = loadComponent('pages/Index.ets', 'Index', service);
  page.active = true; page.ready = true; page.snapshot = snapshot(); page.currentWord = original;
  page.currentProgress = new models.WordProgress(); page.currentProgress.wordId = 1;
  page.session = session(original); page.pathStack.pushPathByName('Learn', 'today');
  const opening = page.openRelatedWord(2); await drain();
  assert.equal(page.currentWord.id, 1, 'pending related-word metadata must not replace the visible learning word');
  assert.deepEqual(page.pathStack.getAllPathName(), ['Learn']);
  const progress = new models.WordProgress(); progress.wordId = 2; progressGate.resolve(progress);
  await opening;
  assert.equal(page.currentWord.id, 2); assert.equal(page.currentProgress.wordId, 2);
  assert.deepEqual(page.pathStack.getAllPathName(), ['Learn', 'WordDetail']);
}

async function testJudgmentCannotReopenOldDestination() {
  const recordGate = deferred(); const original = word(1, 'glow');
  const service = { record: () => recordGate.promise, canUndo: () => false, getSnapshot: async () => snapshot(),
    getProgress: async id => Object.assign(new models.WordProgress(), { wordId: id }),
    getWordEnrichment: async () => new models.WordEnrichment() };
  const { instance: page, storage } = loadComponent('pages/Index.ets', 'Index', service);
  page.active = true; page.ready = true; page.snapshot = snapshot(); page.currentWord = original;
  page.session = session(original); page.answerVisible = true; page.pathStack.pushPathByName('Learn', 'today');
  const judgment = page.judge(models.ReviewResult.KNOW); await drain();
  storage.set('lexiglowSharedText', 'shine'); page.handleRoute('shared', 0);
  const completed = session(original); completed.index = 1; completed.completed = 1;
  recordGate.resolve(completed); await judgment; await drain();
  assert.deepEqual(page.pathStack.getAllPathName(), ['SharedWords'], 'old judgment must not replace a newer share route with Summary');
  assert.equal(page.sharedText, 'shine');
}

async function testOldShareCannotEraseNewText() {
  const gate = deferred(); const ids = [];
  const service = { async setNewWord(id) { ids.push(id); await gate.promise; } };
  const { instance: page, storage } = loadComponent('pages/SharedWordsPage.ets', 'SharedWordsPage', service);
  page.active = true; page.text = 'glow'; page.selected = [1];
  storage.set('lexiglowSharedText', 'glow'); storage.set('lexiglowSharedRevision', 1);
  const saving = page.save(); await drain();
  page.aboutToDisappear(); storage.set('lexiglowSharedText', 'shine'); storage.set('lexiglowSharedRevision', 2);
  gate.resolve(); await saving;
  assert.deepEqual(ids, [1], 'the original explicit selection remains the only save payload');
  assert.equal(storage.get('lexiglowSharedText'), 'shine', 'an unloaded older confirmation must not clear a newer share');
}

async function testOnboardingMotionListenerLifecycle() {
  const state = snapshot(); state.settings.onboarded = false;
  const service = { async initialize() {}, async getSnapshot() { return state; } };
  const { instance: page, timers, motion, stubs } = loadComponent('pages/Index.ets', 'Index', service);
  motion.reduced = true;
  page.aboutToAppear(); await drain();
  assert.equal(page.pathStack.animationDisabled, true, 'native page navigation remains separate from onboarding motion');
  assert.equal(page.reduceMotion, true, 'the first render must read the current system motion preference');
  assert.equal(page.welcomeTransition(), stubs.TransitionEffect.IDENTITY, 'reduced motion must bypass onboarding transforms');
  assert.equal(motion.listeners.size, 1);
  const listener = motion.added[0];
  listener(false); assert.equal(page.reduceMotion, false, 'system preference updates while visible must reach the page');
  listener(true); assert.equal(page.reduceMotion, true);
  page.aboutToDisappear();
  assert.deepEqual(motion.removed, [listener], 'unsubscribe must use the exact registered callback');
  assert.equal(motion.listeners.size, 0); assert.equal(timers.size, 0);
  listener(false); assert.equal(page.reduceMotion, true, 'a queued callback after removal must not mutate a hidden page');
  page.aboutToDisappear();
  assert.deepEqual(motion.removed, [listener], 'repeat cleanup must not unregister the same listener twice');
  motion.reduced = false;
  page.aboutToAppear(); await drain();
  assert.equal(page.reduceMotion, false); assert.equal(motion.listeners.size, 1);
  assert.equal(motion.added[1], listener, 'reopening must reuse the stable callback instead of allocating another identity');
  page.aboutToDisappear(); assert.equal(motion.listeners.size, 0); assert.equal(timers.size, 0);
}

async function testOnboardingMotionCapabilityFailure() {
  for (const failure of ['failRead', 'failListen']) {
    const state = snapshot(); state.settings.onboarded = false;
    const service = { async initialize() {}, async getSnapshot() { return state; } };
    const { instance: page, timers, motion, stubs } = loadComponent('pages/Index.ets', 'Index', service);
    motion[failure] = true;
    page.aboutToAppear(); await drain();
    assert.equal(page.ready, true, `${failure} must not block database initialization or onboarding`);
    assert.equal(page.reduceMotion, true, `${failure} must fall back to motion-free onboarding`);
    assert.equal(page.welcomeTransition(), stubs.TransitionEffect.IDENTITY);
    page.aboutToDisappear(); assert.equal(motion.listeners.size, 0); assert.equal(timers.size, 0);
    assert.equal(motion.removed.length, 0, 'an unsuccessful subscription must not remove someone else\'s listener');
  }
}

async function testOnboardingRapidStepsPreserveSelections() {
  const { instance: page, timers } = loadComponent('pages/Index.ets', 'Index', {});
  page.selectedBook = 'cet6'; page.foundation = 'sprint'; page.selectedTarget = 30;
  for (const step of [1, 2, 3, 2, 1, 0, 1, 3, 2, 3]) { page.setWelcomeStep(step); }
  assert.equal(page.welcomeStep, 3, 'the latest explicit step must win without waiting on an earlier animation callback');
  assert.equal(page.selectedBook, 'cet6'); assert.equal(page.foundation, 'sprint'); assert.equal(page.selectedTarget, 30);
  assert.equal(timers.size, 0, 'step navigation must not queue timer-based state changes');
  assert.equal(page.welcomeScroller.scrolls.length, 10);
  assert.ok(page.welcomeScroller.scrolls.every(scroll => scroll.xOffset === 0 && scroll.yOffset === 0 && scroll.animation === false),
    'each new step must expose its heading immediately even when the previous wordbook list was scrolled');
  for (const step of [-1, 4, 3]) { page.setWelcomeStep(step); }
  assert.equal(page.welcomeStep, 3); assert.equal(page.welcomeScroller.scrolls.length, 10);
  page.busy = true; page.setWelcomeStep(2);
  assert.equal(page.welcomeStep, 3, 'step controls must not change the selection phase while completion is saving');
  assert.equal(page.welcomeScroller.scrolls.length, 10);
}

async function testOnboardingCompletionIsSingleFlight() {
  const gate = deferred(), saved = [], started = [];
  const state = snapshot(); state.settings.onboarded = false;
  state.settings.reminderEnabled = true;
  const service = {
    async updateSettings(settings) { saved.push(settings); await gate.promise; state.settings = settings; },
    async getSnapshot() { return state; }
  };
  const { instance: page } = loadComponent('pages/Index.ets', 'Index', service);
  page.snapshot = state; page.welcomeStep = 3; page.selectedBook = 'cet6';
  page.foundation = 'sprint'; page.selectedTarget = 30;
  page.beginStudy = async mode => { started.push(mode); };
  const first = page.finishOnboarding(); await drain();
  assert.equal(page.busy, true);
  await page.finishOnboarding(); page.setWelcomeStep(2);
  assert.equal(saved.length, 1, 'rapid repeated completion taps must not submit multiple settings updates');
  assert.equal(page.welcomeStep, 3);
  gate.resolve(); await first;
  assert.equal(page.busy, false); assert.equal(page.snapshot.settings.onboarded, true);
  assert.equal(saved[0].currentBookId, 'cet6'); assert.equal(saved[0].dailyNewTarget, 30);
  assert.equal(saved[0].foundation, 'sprint'); assert.equal(saved[0].learningMode, 'exam');
  assert.equal(saved[0].reminderEnabled, true, 'onboarding completion must preserve unrelated settings');
  assert.deepEqual(started, ['onboarding']);
}

async function testRefreshUsesDailyNewProgressAndConfiguredGoal() {
  const state = snapshot(), synced = [];
  const today = timeUtils.dateKey(), yesterday = timeUtils.shiftedDate(Date.now(), -1);
  state.settings.dailyNewTarget = 37; state.settings.reminderEnabled = true;
  state.plan.newTarget = 5; state.plan.newDone = 5; state.plan.reviewDone = 80;
  state.stats.days = [
    Object.assign(new models.DaySummary(), { date: yesterday, newCount: 400, reviewCount: 500 }),
    Object.assign(new models.DaySummary(), { date: today, newCount: 36, reviewCount: 120 })
  ];
  const { instance: page } = loadComponent('pages/Index.ets', 'Index', { async getSnapshot() { return state; } }, {
    ReminderService: { async syncDailyProgress(_context, settings, newCount) { synced.push({ settings, newCount }); } }
  });
  await page.refresh();
  assert.equal(synced.length, 1); assert.equal(synced[0].settings, state.settings);
  assert.equal(synced[0].settings.dailyNewTarget, 37, 'native reminder synchronization must receive the user\'s configured goal');
  assert.equal(synced[0].newCount, 36, 'only today\'s actual new-word count may satisfy that goal');
  assert.ok(synced[0].newCount < synced[0].settings.dailyNewTarget,
    'a completed reduced daily plan or high review count must not make the configured new-word goal complete');
  state.stats.days[1].newCount = 37;
  await page.refresh();
  assert.equal(synced[1].newCount, 37, 'a refreshed durable new-word record must reach reminder synchronization');
  state.stats.days = state.stats.days.slice(0, 1);
  await page.refresh();
  assert.equal(synced[2].newCount, 0, 'yesterday\'s progress must not satisfy today\'s goal when today has no row yet');
}

async function testSavedJudgmentSurvivesReminderSyncFailure() {
  const original = word(1, 'glow'), savedSnapshot = snapshot(), toasts = [], synced = [];
  savedSnapshot.stats.days = [Object.assign(new models.DaySummary(), { date: timeUtils.dateKey(), newCount: 1, reviewCount: 3 })];
  savedSnapshot.stats.totalLearned = 1;
  const completed = session(original); completed.index = 1; completed.completed = 1;
  let saves = 0;
  const service = {
    async record() { saves++; return completed; },
    canUndo() { return false; },
    async getSnapshot() { return savedSnapshot; }
  };
  const { instance: page } = loadComponent('pages/Index.ets', 'Index', service, {
    ReminderService: { async syncDailyProgress(_context, settings, newCount) {
      synced.push({ settings, newCount }); throw new Error('native reminder unavailable');
    } }
  });
  page.active = true; page.ready = true; page.snapshot = snapshot(); page.currentWord = original;
  page.session = session(original); page.session.items[0].type = 'new'; page.answerVisible = true;
  page.pathStack.pushPathByName('Learn', 'today'); page.toast = message => toasts.push(message);
  await page.judge(models.ReviewResult.KNOW);
  assert.equal(saves, 1); assert.equal(synced.length, 1); assert.equal(synced[0].newCount, 1);
  assert.equal(page.snapshot, savedSnapshot, 'a reminder failure must preserve the newly loaded durable learning snapshot');
  assert.equal(page.session, completed); assert.equal(page.answerVisible, false);
  assert.deepEqual(page.pathStack.getAllPathName(), ['Summary'], 'the saved final word must still finish the learning flow');
  assert.equal(page.busy, false); assert.equal(page.error, '');
  assert.match(page.reminderFeedback, /学习记录已保存/);
  assert.deepEqual(toasts, [], 'native reminder failure must not tell the user that a saved word was not saved');
  await page.judge(models.ReviewResult.KNOW);
  assert.equal(saves, 1, 'reminder failure must not leave the saved judgment available for duplicate submission');
}

async function testWordDetailReturn() {
  for (const filter of ['all', 'favorites', 'new']) {
    const searches = [];
    const { instance } = loadComponent('pages/Index.ets', 'Index', {
      getWords: async (_book, activeFilter) => { searches.push(activeFilter); return []; },
      setFavorite: async () => {}, setNewWord: async () => {},
      getProgress: async () => new models.WordProgress()
    });
    instance.refresh = async () => {};
    instance.listFilter = filter;
    instance.words = [word(1, 'eagerly')];
    const original = instance.words;
    instance.pathStack.pushPathByName('WordList', '');
    for (let i = 0; i < 5; i++) {
      instance.pathStack.pushPathByName('WordDetail', 1);
      instance.leaveRoute('WordDetail');
      await drain();
      assert.equal(instance.words, original, 'reading a word must retain the list data source');
      assert.deepEqual(searches, []);
    }
    instance.pathStack.pushPathByName('WordDetail', 1);
    await instance.toggleFavorite();
    await instance.toggleNewWord();
    instance.leaveRoute('WordDetail');
    await drain();
    assert.deepEqual(searches, filter === 'all' ? [] : [filter], 'refresh only the affected filter once');
    assert.deepEqual(instance.pathStack.getAllPathName(), ['WordList']);
  }
}

async function testSearchInvalidatesDuringDebounce() {
  const old = deferred(), current = deferred(), calls = [];
  const { instance, timers } = loadComponent('pages/Index.ets', 'Index', {
    getWords(book, filter, query) { calls.push(query); return query === 'a' ? old.promise : current.promise; }
  });
  instance.searchText = 'a';
  const pending = instance.search();
  instance.scheduleSearch('apple');
  old.resolve([word(1, 'ant')]); await pending;
  assert.equal(instance.words.length, 0, 'old result is invalid as soon as input changes');
  assert.equal(instance.loadingWords, true);
  const timer = timers.get(instance.searchTimer); timer(); await drain();
  current.resolve([word(2, 'apple')]); await drain();
  assert.deepEqual(calls, ['a', 'apple']);
  assert.equal(instance.words[0].word, 'apple');
  assert.equal(instance.loadingWords, false);
  assert.equal(timers.size, 0, 'completed debounce does not leave a timer');
}

async function testSearchIgnoresObsoleteErrors() {
  const old = deferred();
  const { instance } = loadComponent('pages/Index.ets', 'Index', { getWords: () => old.promise });
  let toasts = 0; instance.toast = () => { toasts++; };
  const pending = instance.search(); instance.scheduleSearch('new');
  old.reject(new Error('obsolete')); await pending;
  assert.equal(toasts, 0);
  assert.equal(instance.loadingWords, true);
  instance.service = { getWords: async () => { throw new Error('current'); } };
  instance.words = [word(1, 'old')]; await instance.search();
  assert.equal(toasts, 1); assert.equal(instance.words.length, 0);
  assert.equal(instance.loadingWords, false);
}

async function testNavigationPreloadAndVisibility() {
  const { instance: index2600 } = loadComponent('pages/Index.ets', 'Index', {});
  index2600.ready = true; index2600.snapshot = snapshot(); index2600.api2601Supported = false;
  index2600.preloadCommonRoutes();
  assert.equal(index2600.pathStack.preloaded.length, 0, 'API 26.0.0 must skip preloadPath');

  const { instance: index2601 } = loadComponent('pages/Index.ets', 'Index', {}, {
    deviceInfo: { deviceType: 'phone', apiAvailable: v => v === '26.0.1' }
  });
  index2601.aboutToAppear();
  assert.equal(index2601.api2601Supported, true);
  index2601.ready = true; index2601.snapshot = snapshot();
  index2601.preloadCommonRoutes();
  index2601.preloadCommonRoutes();
  assert.deepEqual(index2601.pathStack.preloaded.map(entry => entry.info.name),
    ['PracticeLibrary', 'TodayPlan', 'Articles', 'LearnedWords']);
  index2601.pathStack.preloaded[0].options.onDestroy();
  index2601.preloadCommonRoutes();
  assert.equal(index2601.pathStack.preloaded.length, 5, 'destroyed preloaded route can be preloaded again');
  index2601.aboutToDisappear();

  let dateCalls = 0;
  const { instance: learned } = loadComponent('pages/LearnedWordsPage.ets', 'LearnedWordsPage', {
    getLearnedDates: async () => { dateCalls++; return []; }
  });
  learned.visible = false;
  learned.aboutToAppear();
  await drain();
  assert.equal(dateCalls, 0, 'preloaded hidden LearnedWordsPage must defer SQLite reads until shown');
  learned.visible = true;
  learned.onVisibleChange();
  await drain();
  assert.equal(dateCalls, 1);
}

async function testImmersiveDockAdaptiveSidebar() {
  const { instance: dock2600 } = loadComponent('components/ImmersiveDock.ets', 'ImmersiveDock', {});
  dock2600.availableWidth = 900;
  dock2600.aboutToAppear();
  assert.equal(dock2600.api2601Supported, false);
  assert.equal(dock2600.useLegacySidebar(), true, 'API 26.0.0 keeps custom sideDock on wide phone');
  assert.equal(dock2600.hideBarHeight(), true);
  dock2600.aboutToDisappear();

  const { instance: dock2601, stubs } = loadComponent('components/ImmersiveDock.ets', 'ImmersiveDock', {}, {
    deviceInfo: { deviceType: 'phone', apiAvailable: v => v === '26.0.1' }
  });
  dock2601.availableWidth = 900;
  dock2601.aboutToAppear();
  assert.equal(dock2601.api2601Supported, true);
  assert.equal(dock2601.useLegacySidebar(), false, 'API 26.0.1 disables custom sideDock');
  assert.equal(dock2601.hideBarHeight(), false, 'native sidebar keeps barHeight active');
  const calls = [];
  let modeCallback;
  const fakeTabs = new Proxy({}, {
    get(_t, prop) {
      return (...args) => {
        calls.push([String(prop), ...args]);
        if (prop === 'onBarDisplayModeChange') { modeCallback = args[0]; }
        return fakeTabs;
      };
    }
  });
  dock2601.tabsModifier().applyNormalAttribute(fakeTabs);
  assert.equal(calls.find(c => c[0] === 'barStyle')[1], stubs.TabBarStyle.SIDEBAR_ADAPTABLE);
  assert.equal(calls.find(c => c[0] === 'sidebarDisplayStyle')[1], stubs.TabsSidebarDisplayStyle.DISPLACE);
  modeCallback(stubs.TabBarDisplayMode.BOTTOM_TABBAR);
  dock2601.availableWidth = 390;
  assert.equal(dock2601.hideBottomDock(), false);
  modeCallback(stubs.TabBarDisplayMode.SIDEBAR);
  dock2601.availableWidth = 900;
  assert.equal(dock2601.hideBottomDock(), true);
  dock2601.aboutToDisappear();

  const { instance: tabletDock } = loadComponent('components/ImmersiveDock.ets', 'ImmersiveDock', {}, {
    deviceInfo: { deviceType: 'tablet', apiAvailable: v => v === '26.0.1' }
  });
  tabletDock.availableWidth = 1280;
  tabletDock.aboutToAppear();
  const tabletCalls = [];
  const tabletTabs = { barStyle(style) { tabletCalls.push(style); return this; } };
  tabletDock.tabsModifier().applyNormalAttribute(tabletTabs);
  assert.deepEqual(tabletCalls, [stubs.TabBarStyle.BOTTOM], 'tablet wide window disables the built-in sidebar');
  assert.equal(tabletDock.hideBarHeight(), true);
  tabletDock.aboutToDisappear();
}

function testWindowTitleIntegration() {
  const source = fs.readFileSync(path.join(ets, 'utils/AdaptiveWindow.ets'), 'utf8')
    .replace(/^import .*;$/gm, '').replace(/@ObservedV2|@Trace/g, '');
  const code = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }
  }).outputText;
  for (const deviceType of ['phone', 'tablet', '2in1']) {
    const api = {}, events = new Map();
    let state, fail = false, visible = true, height = 37, style = { colorMode: 1, buttonIconSize: 18 };
    const original = style;
    const win = {
      on(name, handler) { events.set(name, handler); },
      off(name, handler) { assert.equal(events.get(name), handler); events.delete(name); },
      getWindowStatus: () => 1,
      getUIContext: () => ({ setKeyboardAvoidMode() {}, px2vp: px => px / 2 }),
      getWindowAvoidArea: () => ({ topRect: { height: 48 }, bottomRect: { height: 24 } }),
      getWindowDecorVisible: () => visible, setWindowDecorVisible(value) { visible = value; },
      getWindowDecorHeight: () => height, setWindowDecorHeight(value) { height = value; },
      getDecorButtonStyle: () => style, setDecorButtonStyle(value) { style = value; },
      getTitleButtonRect() {
        if (fail) { throw Error('unsupported window'); }
        return { width: 122, right: 18 };
      }
    };
    new Function('exports', 'deviceInfo', 'AppStorageV2', 'window', 'KeyboardAvoidMode', 'canIUse', code)(
      api, { deviceType }, { connect: (_, create) => state ||= create() },
      { WindowStatusType: { FLOATING: 3, MAXIMIZE: 2 }, AvoidAreaType: {} }, {}, () => true);
    const controller = new api.AdaptiveWindowController(win);
    controller.start();
    controller.syncTitleTheme(0);
    assert.equal(state.topInset, 24);
    if (deviceType === 'tablet') {
      assert.equal(visible, true);
      events.get('windowStatusDidChange')(3);
    }
    if (deviceType !== 'phone') {
      assert.equal(visible, false);
      assert.equal(height, 64);
      state.setWorkspaceVisible(true);
      assert.equal(height, 84, 'system buttons line up with the taller workspace header');
      state.setWorkspaceVisible(false);
      assert.equal(height, 64, 'leaving the workspace restores the compact drag region');
      assert.equal(style.colorMode, 0, 'dark mode is zero and must not be ignored');
      assert.equal(state.titleButtonInset, 140, 'native title rect is already in vp');
      events.get('windowTitleButtonRectChange')({ width: 135, right: 20 });
      assert.equal(state.titleButtonInset, 155);
      events.get('windowTitleButtonRectChange')({ width: 0, right: 20 });
      assert.equal(state.titleButtonInset, 0);
    } else {
      assert.equal(visible, true);
      assert.equal(events.has('windowTitleButtonRectChange'), false);
    }
    controller.stop();
    assert.equal(events.size, 0);
    assert.equal(style, original);
    assert.equal(height, 37);
    assert.equal(visible, true);
    if (deviceType === '2in1') {
      fail = true;
      controller.start();
      assert.equal(visible, true);
      assert.equal(height, 37);
      assert.equal(events.has('windowTitleButtonRectChange'), false);
      controller.stop();
    }
  }
}

async function testWorkspace() {
  for (const deviceType of ['tablet', '2in1']) {
    for (const modern of [false, true]) {
      const deviceInfo = { deviceType, apiAvailable: v => modern && v === '26.0.1' };
      const { instance: dock } = loadComponent('components/ImmersiveDock.ets', 'ImmersiveDock', {}, { deviceInfo });
      dock.aboutToAppear();
      for (const width of [1280, 1024, 720, 719, 390, 768, 1440]) {
        dock.availableWidth = width;
        assert.equal(dock.animateTabChange(), false, 'container swaps immediately on all widths; Index drives body-only entry');
        assert.equal(dock.hideBarHeight(), width >= 720);
        assert.equal(dock.hideBottomDock(), width >= 720);
        assert.equal(dock.useLegacySidebar(), false);
      }
      dock.availableWidth = 390;
      dock.reduceMotion = true;
      assert.equal(dock.animateTabChange(), false, 'narrow tabs still respect reduced motion');
      dock.availableWidth = 1280;
      assert.equal(dock.animateTabChange(), false, 'workspace tabs also respect reduced motion');
      dock.aboutToDisappear();
    }
    const queries = [];
    const { instance: page } = loadComponent('pages/Index.ets', 'Index', {
      async getWords(...args) { queries.push(args); return []; }
    }, { deviceInfo: { deviceType, apiAvailable: () => true } });
    page.viewportWidth = 1280;
    page.viewportHeight = 720;
    assert.equal(page.mainContentWidth(), 1020);
    assert.equal(page.primaryTitleHeight(), 76);
    page.windowState.titleButtonInset = 140;
    assert.equal(page.primaryTitleHeight(), 84);
    page.viewportWidth = 680;
    assert.equal(page.primaryTitleHeight(), 56);
    page.viewportWidth = 1280;
    assert.equal(page.titleRightPadding(24), 152);
    assert.equal(page.titleRightPadding(200), 200);
    for (const width of [720, 768, 1040, 1280, 1920]) {
      page.viewportWidth = width;
      const padding = page.mainTitlePadding();
      const available = page.mainPaneWidth() - padding - page.titleRightPadding(padding);
      assert.ok(available - page.workspaceSearchWidth(0) >= 270, 'title, two gaps and page action fit');
    }
    page.viewportWidth = 1280;
    assert.equal(page.splitStudy(), true);
    page.splitBeforeKeyboard = page.splitStudy();
    page.spellingEditing = true;
    page.viewportHeight = 420;
    assert.equal(page.splitStudy(), true, 'soft keyboard must not remount the spelling field');
    page.spellingEditing = false;
    assert.equal(page.splitStudy(), false);
    const { instance: rail } = loadComponent('components/PrimaryNavigation.ets', 'PrimaryNavigation', {});
    const tools = ['PracticeLibrary', 'Articles', 'Sentences', 'Mistakes'];
    for (const tool of tools) {
      page.workspaceAction(tool);
      page.workspaceAction(tool);
      assert.equal(page.workspaceTool, tool);
      assert.equal(page.pathStack.size(), 0, 'tool switches must keep the workspace visible');
      rail.selectedTool = page.workspaceTool;
      assert.equal(rail.isSelected(0, ''), false);
      assert.deepEqual(tools.filter(name => rail.isSelected(-1, name)), [tool]);
    }
    page.switchWorkspaceTab(0);
    assert.equal(page.workspaceTool, '', 'returning to the current tab closes the tool');
    page.openPrimaryRoute('Articles');
    page.openReading(1);
    assert.equal(page.onBackPress(), false, 'article detail handles back first');
    page.pathStack.pop();
    assert.equal(page.workspaceTool, 'Articles');
    assert.equal(page.onBackPress(), true);
    assert.equal(page.workspaceTool, '');
    page.viewportWidth = 719;
    page.openPrimaryRoute('Mistakes');
    assert.deepEqual(page.pathStack.getAllPathName(), ['Mistakes']);
    page.pathStack.pop();
    page.viewportWidth = 1280;
    page.workspaceQuery = '  shine  ';
    page.workspaceAction('Search');
    await drain();
    assert.deepEqual(queries, [['', 'all', 'shine']]);
    assert.equal(page.searchText, 'shine');
    assert.equal(page.workspaceQuery, '');
    page.workspaceAction('Search');
    assert.equal(page.pathStack.size(), 1, 'a hidden shortcut must not push a duplicate route');
    page.pathStack.pop();
    await page.openList('我的收藏', '', 'favorites');
    assert.deepEqual(queries[1], ['', 'favorites', '']);
  }
}

async function testThreeEndPrimaryAndWorkspaceTabTransitions() {
  // ImmersiveDock swaps container immediately on all three ends so bars never shift or ghost.
  for (const [deviceType, width] of [
    ['phone', 390],
    ['phone', 900],
    ['tablet', 680],
    ['tablet', 1280],
    ['2in1', 640],
    ['2in1', 1440]
  ]) {
    const { instance: dock } = loadComponent('components/ImmersiveDock.ets', 'ImmersiveDock', {}, {
      deviceInfo: { deviceType, apiAvailable: () => true }
    });
    dock.availableWidth = width;
    dock.aboutToAppear();
    assert.equal(dock.animateTabChange(), false, `${deviceType} ${width}vp uses immediate container swap`);
    dock.reduceMotion = true;
    assert.equal(dock.animateTabChange(), false, `${deviceType} ${width}vp reduced motion`);
    dock.aboutToDisappear();
  }

  // Phone portrait runs direction-aware horizontal body-only entry via onContentWillChange + onChange.
  const phoneEvents = [];
  const { instance: phonePage, stubs: phoneStubs } = loadComponent('pages/Index.ets', 'Index', {}, {
    deviceInfo: { deviceType: 'phone', apiAvailable: () => true },
    UIUtils: { flushUIUpdates() {
      phoneEvents.push(['flush', phonePage.tabEntryOpacity.slice(), phonePage.tabEntryOffsetX.slice(), phonePage.tabEntryOffsetY.slice()]);
    } }
  });
  phonePage.getUIContext = () => ({
    animateTo(options, change) {
      phoneEvents.push(['animateToStart', options.duration, options.curve,
        phonePage.tabEntryOpacity.slice(), phonePage.tabEntryOffsetX.slice(), phonePage.tabEntryOffsetY.slice()]);
      change();
      phoneEvents.push(['animateToEnd', phonePage.tabEntryOpacity.slice(),
        phonePage.tabEntryOffsetX.slice(), phonePage.tabEntryOffsetY.slice()]);
    }
  });
  phonePage.viewportWidth = 390;
  phonePage.reduceMotion = false;

  phonePage.preparePrimaryTabEntry(0, 2);
  phonePage.selectTab(2);
  assert.equal(phoneEvents[0][0], 'flush');
  assert.equal(phoneEvents[0][1][2], 0);
  assert.equal(phoneEvents[0][2][2], 20);
  assert.equal(phoneEvents[0][3][2], 0);
  assert.equal(phoneEvents[1][0], 'flush');
  assert.equal(phoneEvents[2][0], 'animateToStart');
  assert.equal(phoneEvents[2][1], 250);
  assert.equal(phoneEvents[2][2], phoneStubs.Curve.Friction);
  assert.equal(phoneEvents[2][3][2], 0);
  assert.equal(phoneEvents[2][4][2], 20);
  assert.deepEqual(phoneEvents[3], ['animateToEnd', [1, 1, 1, 1], [0, 0, 0, 0], [0, 0, 0, 0]]);

  // Phone backward switch glides from the left (-20vp).
  phoneEvents.length = 0;
  phonePage.preparePrimaryTabEntry(2, 0);
  phonePage.selectTab(0);
  assert.equal(phoneEvents[0][2][0], -20);
  assert.equal(phoneEvents[2][1], 250);
  assert.deepEqual(phonePage.tabEntryOffsetX, [0, 0, 0, 0]);
  assert.deepEqual(phonePage.tabEntryOpacity, [1, 1, 1, 1]);

  // Phone reduced motion skips flush/animateTo and keeps resting identity.
  phoneEvents.length = 0;
  phonePage.reduceMotion = true;
  phonePage.preparePrimaryTabEntry(0, 1);
  phonePage.selectTab(1);
  assert.deepEqual(phoneEvents, []);
  assert.deepEqual(phonePage.tabEntryOpacity, [1, 1, 1, 1]);
  assert.deepEqual(phonePage.tabEntryOffsetX, [0, 0, 0, 0]);
  assert.deepEqual(phonePage.tabEntryOffsetY, [0, 0, 0, 0]);

  // Tablet and 2in1 workspace play sync-flushed vertical body-only entry animations; onWillSelect deduplicates.
  for (const [deviceType, width, expectedDuration, expectedOffsetY] of [
    ['tablet', 1280, 240, 12],
    ['2in1', 1440, 200, 8]
  ]) {
    const events = [];
    const { instance: page, stubs } = loadComponent('pages/Index.ets', 'Index', {}, {
      deviceInfo: { deviceType, apiAvailable: () => true },
      UIUtils: { flushUIUpdates() { events.push(['flush', page.tabEntryOpacity.slice(), page.tabEntryOffsetY.slice()]); } }
    });
    page.primaryTabsController = {
      changeIndex(index) {
        events.push(['changeIndex', index]);
        page.preparePrimaryTabEntry(page.tab, index); // mimics onContentWillChange firing after switchWorkspaceTab
        page.selectTab(index);
      }
    };
    page.getUIContext = () => ({
      animateTo(options, change) {
        events.push(['animateToStart', options.duration, options.curve, page.tabEntryOpacity.slice(), page.tabEntryOffsetY.slice()]);
        change();
        events.push(['animateToEnd', page.tabEntryOpacity.slice(), page.tabEntryOffsetY.slice()]);
      }
    });
    page.viewportWidth = width;
    page.reduceMotion = false;

    page.switchWorkspaceTab(2);
    assert.equal(events[0][0], 'flush');
    assert.equal(events[0][1][2], 0);
    assert.equal(events[0][2][2], expectedOffsetY);
    assert.deepEqual(events[1], ['changeIndex', 2]);
    // Pre-change flush in playPrimaryTabEntry commits lazy TabContent before animateTo.
    assert.equal(events[2][0], 'flush');
    assert.equal(events[2][1][2], 0);
    assert.equal(events[3][0], 'animateToStart');
    assert.equal(events[3][1], expectedDuration);
    assert.equal(events[3][2], stubs.Curve.Friction);
    assert.equal(events[3][3][2], 0);
    assert.equal(events[3][4][2], expectedOffsetY);
    assert.deepEqual(events[4], ['animateToEnd', [1, 1, 1, 1], [0, 0, 0, 0]]);
    assert.deepEqual(page.tabEntryOpacity, [1, 1, 1, 1]);
    assert.deepEqual(page.tabEntryOffsetX, [0, 0, 0, 0]);
    assert.deepEqual(page.tabEntryOffsetY, [0, 0, 0, 0]);

    // Direct selectTab (e.g. keyboard shortcut or programmatic change) also prepares, flushes, and animates.
    events.length = 0;
    page.selectTab(1);
    assert.equal(events[0][0], 'flush');
    assert.equal(events[0][1][1], 0);
    assert.equal(events[1][0], 'animateToStart');
    assert.deepEqual(events[2], ['animateToEnd', [1, 1, 1, 1], [0, 0, 0, 0]]);

    // Rapid switches keep all tabs cleanly at rest after each change.
    for (const next of [2, 3, 0]) {
      page.switchWorkspaceTab(next);
      assert.deepEqual(page.tabEntryOpacity, [1, 1, 1, 1]);
      assert.deepEqual(page.tabEntryOffsetX, [0, 0, 0, 0]);
      assert.deepEqual(page.tabEntryOffsetY, [0, 0, 0, 0]);
    }

    // Reduced motion skips flush/animateTo and keeps resting identity.
    events.length = 0;
    page.reduceMotion = true;
    page.switchWorkspaceTab(3);
    assert.deepEqual(events, [['changeIndex', 3]]);
    assert.deepEqual(page.tabEntryOpacity, [1, 1, 1, 1]);
    assert.deepEqual(page.tabEntryOffsetX, [0, 0, 0, 0]);
    assert.deepEqual(page.tabEntryOffsetY, [0, 0, 0, 0]);
  }
}

async function testThreeEndNavigationAndEntryTransitions() {
  const allRoutes = [
    'WordDetail', 'Learn', 'Import', 'EditWord', 'Summary',
    'WordList', 'PracticeLibrary', 'Articles', 'Sentences', 'Mistakes'
  ];
  for (const [deviceType, widths] of [
    ['phone', [390, 840]],
    ['tablet', [640, 1024]],
    ['2in1', [640, 1280]]
  ]) {
    const { instance: page, stubs } = loadComponent('pages/Index.ets', 'Index', {}, {
      deviceInfo: { deviceType, apiAvailable: () => true }
    });
    for (const width of widths) {
      page.viewportWidth = width;
      for (const route of allRoutes) {
        assert.equal(
          page.routeTransition(route),
          stubs.NavigationSystemTransitionType.DEFAULT,
          `${deviceType} ${width}vp ${route} uses official native DEFAULT transition`
        );
      }
    }
  }

  const { instance: phonePage, stubs } = loadComponent('pages/Index.ets', 'Index', {}, {
    deviceInfo: { deviceType: 'phone', apiAvailable: () => true }
  });
  phonePage.viewportWidth = 390;
  phonePage.reduceMotion = false;

  // Welcome transition flips direction for forward vs backward steps.
  phonePage.setWelcomeStep(2);
  const forwardEffect = phonePage.welcomeTransition();
  assert.equal(forwardEffect.kind, 'asymmetric');
  assert.ok(forwardEffect.appear.second.translate.x > 0);
  assert.equal(forwardEffect.disappear, stubs.TransitionEffect.IDENTITY);
  phonePage.setWelcomeStep(1);
  const backwardEffect = phonePage.welcomeTransition();
  assert.ok(backwardEffect.appear.second.translate.x < 0);

  // Stage and loading transitions respect reduced motion.
  assert.equal(phonePage.stageEntryTransition().kind, 'asymmetric');
  assert.equal(phonePage.loadingExitTransition().kind, 'asymmetric');
  const animateCalls = [];
  phonePage.getUIContext = () => ({ animateTo(options, change) { animateCalls.push(options); change(); } });
  phonePage.answerVisible = false; phonePage.busy = false;
  phonePage.showAnswer();
  assert.equal(animateCalls.length, 1);
  assert.equal(phonePage.answerOpacity, 1);

  phonePage.reduceMotion = true;
  assert.equal(phonePage.stageEntryTransition(), stubs.TransitionEffect.IDENTITY);
  assert.equal(phonePage.loadingExitTransition(), stubs.TransitionEffect.IDENTITY);
  phonePage.answerVisible = false; phonePage.answerOpacity = 0;
  phonePage.showAnswer();
  assert.equal(animateCalls.length, 1, 'reduced motion must reveal answer without animateTo');
  assert.equal(phonePage.answerOpacity, 1);
}

(async () => {
  const tests = [
    ['import cancellation ignores late picker, stale lookup and stale error without unlocking a new job',testImportOwnership],
    ['integrated title controls, theme, tablet transitions and native fallback', testWindowTitleIntegration],
    ['workspace resize, keyboard focus and dictionary query handoff', testWorkspace],
    ['word detail returns preserve the list and only matching writes refresh it', testWordDetailReturn],
    ['search invalidates old results during debounce', testSearchInvalidatesDuringDebounce],
    ['search suppresses obsolete errors and clears failed results', testSearchIgnoresObsoleteErrors],
    ['spelling round persistence survives a rapid restart', testSpellingSaveRestart],
    ['saved spelling scores survive a history-read failure without duplicates', testSpellingHistoryFailurePreservesSavedResult],
    ['an uncommitted spelling score remains retryable', testSpellingSaveFailureStillRetries],
    ['dictation hides letter tiles, requires complete spelling, and pauses in the background', testDictationIsIndependentAndPauses],
    ['cloze double taps and restarts cannot duplicate an independent score', testClozeSelectionAndSaveAreSingleFlight],
    ['late original-example loads do not mutate a departed cloze page', testClozeIgnoresExamplesLoadedAfterLeaving],
    ['audio replay reuses its retained queue while a fresh page starts selected words', testAudioFlowReplayKeepsRetainedQueue],
    ['unknown learned dates have no picker while known dates load the selected day', testLearnedDatePickerOnlyOffersKnownDates],
    ['quiet final tick completes without leaking a timer', testQuietCompletesWithoutTimer],
    ['family details publish only after all local data is ready', testFamilyWordPublishesAtomically],
    ['old judgments cannot replace a newer incoming route', testJudgmentCannotReopenOldDestination],
    ['old share saving preserves newer pending text', testOldShareCannotEraseNewText],
    ['onboarding follows system reduced motion and cleans up its listener', testOnboardingMotionListenerLifecycle],
    ['unavailable motion APIs keep onboarding usable without animations', testOnboardingMotionCapabilityFailure],
    ['rapid onboarding steps preserve selections and reveal the next heading', testOnboardingRapidStepsPreserveSelections],
    ['onboarding completion submits once while settings save is pending', testOnboardingCompletionIsSingleFlight],
    ['reminder refresh uses today\'s durable new-word count and the configured goal', testRefreshUsesDailyNewProgressAndConfiguredGoal],
    ['saved learning survives native reminder synchronization failure', testSavedJudgmentSurvivesReminderSyncFailure],
    ['API 26.0.1 navigation preload deduplicates routes and defers hidden page queries', testNavigationPreloadAndVisibility],
    ['API 26.0.1 ImmersiveDock uses native adaptable sidebar and avoids duplicate workspace navigation', testImmersiveDockAdaptiveSidebar],
    ['three-end primary native Tabs and sync-flushed workspace body-only entry animations', testThreeEndPrimaryAndWorkspaceTabTransitions],
    ['three-end navigation and entry transitions follow HarmonyOS DEFAULT policy and reduced motion', testThreeEndNavigationAndEntryTransitions]
  ];
  let failures = 0;
  for (const [name, test] of tests) {
    try { await test(); console.log(`PASS ${name}`); }
    catch (error) { failures++; console.error(`FAIL ${name}\n${error.stack}`); }
  }
  if (failures) { process.exitCode = 1; }
  else { console.log(`UI lifecycle: ${tests.length} real-component race checks passed.`); }
})();
