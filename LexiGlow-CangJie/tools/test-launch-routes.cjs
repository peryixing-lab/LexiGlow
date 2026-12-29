/* Exercises the real route parser, Ability lifecycle methods and Index route handler.
 * System URI matching and actual UI rendering still need device verification. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const ts = require(process.env.LEXIGLOW_TYPESCRIPT || path.join(
  process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
  'plugins/openharmony/ace-server/node_modules/typescript'));
const root = path.resolve(__dirname, '..');
const ets = path.join(root, 'entry/src/main/ets');
const read = name => fs.readFileSync(path.join(ets, name), 'utf8');
const transpile = source => ts.transpileModule(source, { compilerOptions: {
  module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021
} }).outputText;
const imports = {};
new Function('exports', 'require', transpile(read('service/BookImportTask.ets')))(imports, require);
const routeExports = {};
new Function('exports', 'require', transpile(read('utils/LaunchRouteUtils.ets')))(routeExports, require);
const { TODAY_PLAN_DEEP_LINK, MISTAKES_DEEP_LINK, SENTENCES_DEEP_LINK, parseLaunchUri, resolveLaunchRoute } = routeExports;
const drain = async () => { await new Promise(resolve => setImmediate(resolve)); };
let checks = 0;
const check = async (label, action) => { await action(); checks++; console.log(`PASS ${label}`); };

function loadPrivacy() {
  const policy = {};
  new Function('exports', transpile(read('pages/PrivacyPolicyText.ets')))(policy);
  const store = new Map();
  const preferences = { getPreferencesSync: () => ({
    getSync: (key, fallback) => store.get(key) ?? fallback,
    putSync: (key, value) => store.set(key, value),
    deleteSync: key => store.delete(key),
    flush: async () => {}
  }) };
  const privacy = {};
  new Function('exports', 'require', transpile(read('entryability/PrivacyGate.ets')))(
    privacy, name => name === '@kit.ArkData' ? { preferences } : policy);
  return { ...privacy, store, policy };
}

function makeAbility(accepted = true) {
  const privacy = loadPrivacy();
  if (accepted) {
    const p = privacy.policy;
    privacy.store.set('acceptedVersion', JSON.stringify([p.POLICY_TITLE, p.POLICY_DATES, p.POLICY_SOURCES,
      ...p.POLICY_BLOCKS.map(block => block.text)]));
  }
  const storage = new Map(), events = [];
  const appStorage = { get: key => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) };
  const shareExports = {};
  const shareSource = read('service/SharedWordService.ets').replace(/^import .*;\s*$/gm, '');
  new Function('exports', 'AppStorage', 'systemShare', 'core', transpile(shareSource))(
    shareExports, appStorage, { getSharedData: async want => ({ getRecords: () => [
      { utd: 'general.plain-text', content: want.testSharedText || '' }
    ] }) }, require('liblexiglow.so'));
  const hub = new (require('node:events').EventEmitter)();
  const context = { eventHub: {
    on: hub.on.bind(hub), off: hub.off.bind(hub),
    emit: (...args) => { events.push(args); hub.emit(...args); }
  },
    getApplicationContext: () => ({ setColorMode() {} }) };
  const stubs = {
    exports: {},
    PrivacyGate: privacy.PrivacyGate,
    UIAbility: class { constructor() { this.context = context; } },
    AudioService: { getInstance: () => ({ initialize() {} }) },
    SharedWordService: shareExports.SharedWordService,
    AppStorage: appStorage,
    ConfigurationConstant: { ColorMode: { COLOR_MODE_NOT_SET: -1 } },
    parseLaunchUri,
    resolveLaunchRoute
  };
  const source = read('entryability/EntryAbility.ets').replace(/^import .*;\s*$/gm, '');
  const names = Object.keys(stubs);
  new Function(...names, transpile(source))(...names.map(name => stubs[name]));
  return { ability: new stubs.exports.default(), storage, events, privacy, context };
}

function makeRouteHandler({ ready = true, onboarded = true, restoring = false } = {}) {
  const source = read('pages/Index.ets');
  const method = signature => {
    const start = source.indexOf(`  ${signature}`);
    assert.ok(start >= 0, signature);
    let end = source.indexOf('{', start), depth = 1;
    while (depth > 0) {
      const char = source[++end];
      assert.notEqual(char, undefined, 'method braces must balance');
      if (char === '{') { depth++; }
      if (char === '}') { depth--; }
    }
    return source.slice(start, end + 1);
  };
  const storage = new Map([['launchRoute', 'todayPlan']]);
  const effects = { started: [], stopped: 0, timerStops: 0, clears: 0, paths: [] };
  const stubs = {
    exports: {}, ...imports,
    AppStorage: { get: key => storage.get(key), setOrCreate: (key, value) => storage.set(key, value) },
    LiveStudyService: { getInstance: () => ({ stop: () => { effects.stopped++; } }) }
  };
  const names = Object.keys(stubs);
  const methods = [
    'handleRoute(route: string, wordId: number): void {',
    'dispatchInitialRoute(): void {',
    'async finishOnboarding(): Promise<void> {'
  ].map(method).join('\n');
  new Function(...names, transpile(`export class RouteHarness {\n${methods}\n}`))(
    ...names.map(name => stubs[name]));
  const handler = new stubs.exports.RouteHarness();
  Object.assign(handler, {
    ready, restoring, snapshot: { settings: { onboarded }, dailyWord: { id: 1 } }, tab: 3,
    busy: false, foundation: 'normal', selectedBook: 2, selectedTarget: 10,
    wordLoadVersion: 0, studyNavigationVersion: 0,
    stopQuickTimer: () => { effects.timerStops++; },
    beginStudy: mode => effects.started.push(mode),
    pathStack: {
      clear: () => { effects.clears++; effects.paths = []; },
      pushPathByName: (name, parameters) => effects.paths.push({ name, parameters })
    }
  });
  handler.copySettings = () => ({ ...handler.snapshot.settings });
  handler.service = { updateSettings: async settings => { handler.snapshot.settings = settings; } };
  handler.refresh = async () => {};
  handler.toast = message => { throw new Error(message); };
  return { handler, storage, effects };
}

(async () => {
  await check('only the supported plan URI is accepted', () => {
    assert.equal(resolveLaunchRoute(TODAY_PLAN_DEEP_LINK, 'quick'), 'todayPlan');
    const rejected = [
      'lexiglow://study/today', 'lexiglow://study/plan/', 'lexiglow://study/plan?route=quick',
      'lexiglow://study/plan#quick', 'lexiglow://study.example/plan', 'lexiglow://study:80/plan',
      'lexiglow://user@study/plan', 'lexiglow://study/%70lan', 'other://study/plan',
      'https://study/plan', ' lexiglow://study/plan', 'lexiglow://study/plan\n'
    ];
    for (const uri of rejected) { assert.equal(resolveLaunchRoute(uri, 'quick'), '', uri); }
    for (const route of ['word', 'shared', 'review', 'today', 'quick', 'audioFlow', 'night', 'desk']) {
      assert.equal(resolveLaunchRoute('', route), route, 'existing internal Wants retain route parameters');
    }
  });
  await check('first visit, policy update and renewed consent display the appropriate prompt', async () => {
    const { privacy, context } = makeAbility(false);
    const state = privacy.PrivacyConsentState;
    const page = read('pages/PrivacyConsent.ets');
    const appear = page.match(/  aboutToAppear\(\): void \{[\s\S]*?\n  \}/)[0];
    const labels = [...page.matchAll(/Text\((this\.policyUpdated \? [^)]+)\)/g)].map(m => m[1]);
    assert.equal(labels.length, 2);
    const ui = {};
    new Function('exports', 'privacyConsentState', 'PrivacyConsentState', transpile(
      'export class Dialog { ' + appear + '\n labels() { return [' + labels.join(',') + ']; } }'
    ))(ui, privacy.privacyConsentState, state);
    const prompt = () => {
      const dialog = new ui.Dialog();
      dialog.getUIContext = () => ({ getHostContext: () => context });
      dialog.aboutToAppear();
      return dialog.labels();
    };
    assert.equal(privacy.privacyConsentState(context), state.FirstVisit);
    assert.equal(prompt()[0], '词萤隐私保护提示');
    await privacy.acceptPrivacyPolicy(context);
    const current = privacy.store.get('acceptedVersion');
    const previous = current.replace('词萤当前版本未申请', '词萤 2.0.0 未申请');
    assert.notEqual(previous, current);
    for (const saved of ['2026-12-19', previous]) {
      privacy.store.set('acceptedVersion', saved);
      const gate = new privacy.PrivacyGate();
      let launched = 0;
      gate.start(context, () => launched++);
      assert.equal(gate.waiting, true);
      assert.equal(launched, 0);
      assert.deepEqual(prompt(), ['我们更新了隐私政策', '请重新阅读《词萤隐私政策》，确认同意后继续使用。']);
      assert.equal(privacy.store.get('acceptedVersion'), saved);
      gate.show(context, { loadContent: async () => {} }, () => {});
      await privacy.acceptPrivacyPolicy(context);
      assert.equal(launched, 1);
      assert.equal(privacy.privacyConsentState(context), state.Accepted);
      const nextLaunch = new privacy.PrivacyGate();
      nextLaunch.start(context, () => launched++);
      assert.equal(nextLaunch.waiting, false);
      assert.equal(launched, 2);
    }
    privacy.store.get = () => { throw new Error('unreadable preferences'); };
    assert.equal(prompt()[0], '词萤隐私保护提示');
    assert.equal(privacy.privacyConsentState(context), state.FirstVisit);
  });
  await check('consent delays dispatch and keeps only the most recent launch', async () => {
    const { ability, storage, privacy, context } = makeAbility(false);
    const pages = [];
    const stage = { loadContent: async page => { pages.push(page); } };
    ability.onCreate({ uri: TODAY_PLAN_DEEP_LINK }, {});
    ability.onWindowStageCreate(stage);
    ability.onNewWant({ uri: MISTAKES_DEEP_LINK }, {});
    await drain();
    assert.deepEqual(pages, ['pages/PrivacyConsent']);
    assert.equal(storage.has('launchRoute'), false);
    await privacy.acceptPrivacyPolicy(context);
    await drain();
    assert.equal(storage.get('launchRoute'), 'mistakes');
    assert.deepEqual(pages, ['pages/PrivacyConsent', 'pages/Index']);
    const cold = new privacy.PrivacyGate();
    let count = 0;
    cold.start(context, () => count++);
    assert.equal(count, 1);
    privacy.policy.POLICY_TITLE += ' revised';
    cold.start(context, () => count++);
    assert.equal(count, 1);
    assert.equal(cold.waiting, true);
  });
  await check('cold launch stores the plan route for initialized UI', async () => {
    const { ability, storage, events } = makeAbility();
    ability.onCreate({ uri: TODAY_PLAN_DEEP_LINK, parameters: { route: 'quick', wordId: 9 } }, {});
    await drain();
    assert.equal(storage.get('launchRoute'), 'todayPlan');
    assert.equal(storage.get('launchWordId'), 0);
    assert.deepEqual(events, []);
  });
  await check('warm launch notifies the existing page with the plan route', async () => {
    const { ability, storage, events } = makeAbility();
    ability.onNewWant({ uri: TODAY_PLAN_DEEP_LINK }, {});
    await drain();
    assert.equal(storage.get('launchRoute'), 'todayPlan');
    assert.deepEqual(events, [['openRoute', 'todayPlan', 0]]);
  });
  await check('unknown URI cannot replace or dispatch a running route', async () => {
    const { ability, storage, events } = makeAbility();
    storage.set('launchRoute', 'word');
    ability.onNewWant({ uri: 'lexiglow://study/unknown', parameters: { route: 'quick' } }, {});
    await drain();
    assert.equal(storage.get('launchRoute'), 'word');
    assert.deepEqual(events, []);
  });
  await check('existing parameter and share Wants remain compatible', async () => {
    const { ability, storage, events } = makeAbility();
    ability.onNewWant({ parameters: { route: 'review', wordId: 7 } }, {});
    await drain();
    assert.deepEqual(events, [['openRoute', 'review', 7]]);
    events.length = 0;
    ability.onNewWant({ action: 'ohos.want.action.sendData', uri: 'file://shared.txt', testSharedText: 'apple' }, {});
    await drain();
    assert.equal(storage.get('launchRoute'), 'shared');
    assert.equal(storage.get('lexiglowSharedText'), 'apple');
    assert.deepEqual(events, [['openRoute', 'shared', 0]]);
    events.length = 0;
    ability.onNewWant({ parameters: { route: 'shared', lexiglowSharedText: 'pear' } }, {});
    await drain();
    assert.equal(storage.get('lexiglowSharedText'), 'pear');
    assert.deepEqual(events, [['openRoute', 'shared', 0]]);
  });
  await check('plan route opens the plan destination without creating a study session', () => {
    const { handler, storage, effects } = makeRouteHandler();
    handler.handleRoute('todayPlan', 0);
    assert.equal(handler.tab, 0);
    assert.deepEqual(effects.paths, [{ name: 'TodayPlan', parameters: '' }]);
    assert.deepEqual(effects.started, []);
    assert.equal(storage.get('launchRoute'), '');
  });
  await check('plan route waits for initialization and onboarding without clearing the current UI', () => {
    for (const condition of [{ ready: false }, { onboarded: false }, { restoring: true }]) {
      const { handler, storage, effects } = makeRouteHandler(condition);
      handler.dispatchInitialRoute();
      assert.equal(storage.get('launchRoute'), 'todayPlan');
      assert.equal(effects.clears, 0);
      assert.equal(effects.stopped, 0);
      assert.deepEqual(effects.started, []);
      handler.ready = true; handler.snapshot.settings.onboarded = true; handler.restoring = false;
      handler.dispatchInitialRoute();
      assert.deepEqual(effects.paths, [{ name: 'TodayPlan', parameters: '' }]);
    }
  });
  await check('finishing onboarding consumes the pending plan instead of starting onboarding study', async () => {
    const { handler, storage, effects } = makeRouteHandler({ onboarded: false });
    handler.dispatchInitialRoute();
    assert.equal(storage.get('launchRoute'), 'todayPlan');
    await handler.finishOnboarding();
    assert.equal(handler.snapshot.settings.onboarded, true);
    assert.equal(handler.busy, false);
    assert.equal(storage.get('launchRoute'), '');
    assert.deepEqual(effects.paths, [{ name: 'TodayPlan', parameters: '' }]);
    assert.deepEqual(effects.started, []);
  });
  await check('selection is optional and only connected devices can open a preview', async () => {
    const events = [], opened = [];
    let supported = false, listener;
    const stubs = {
      exports: {}, rpc: { RemoteObject: class {} }, hilog: { warn() {} },
      SelectionExtensionAbility: class { context = { startAbility: async want => opened.push(want) }; },
      canIUse: name => supported && name === 'SystemCapability.SelectionInput.Selection',
      selectionManager: {
        on(name, callback) { events.push(name); listener = callback; },
        off(name, callback) { assert.equal(callback, listener); events.push('off'); },
        async getSelectionContent() { return 'glow'; }
      }
    };
    const code = read('selectionability/WordSelectionAbility.ets').replace(/^import .*;\s*$/gm, '');
    new Function(...Object.keys(stubs), transpile(code))(...Object.values(stubs));
    const extension = new stubs.exports.default();
    extension.onConnect({}); extension.onDisconnect();
    assert.deepEqual(events, []);
    supported = true;
    extension.onConnect({}); extension.onConnect({});
    listener(); await drain();
    assert.equal(opened[0].parameters.lexiglowSharedText, 'glow');
    listener(); extension.onDisconnect(); await drain();
    assert.equal(opened.length, 1);
    assert.deepEqual(events, ['selectionCompleted', 'off']);
  });
  await check('system declaration matches the configured platform link and preserves launcher skill', () => {
    const modulePath = path.join(root, 'entry/src/main/module.json5');
    const config = JSON.parse(fs.readFileSync(modulePath, 'utf8').replace(/,\s*([}\]])/g, '$1'));
    const ability = config.module.abilities.find(item => item.name === 'EntryAbility');
    assert.equal(ability.exported, true);
    assert.equal(ability.launchType, 'singleton');
    assert.ok(ability.skills.some(skill => skill.actions.includes('ohos.want.action.home')));
    const skill = ability.skills.find(item => item.actions.includes('ohos.want.action.viewData'));
    assert.ok(skill.entities.includes('entity.system.browsable'));
    assert.deepEqual(skill.uris[0], { scheme: 'lexiglow', host: 'study', path: 'plan' });
    assert.equal(`${skill.uris[0].scheme}://${skill.uris[0].host}/${skill.uris[0].path}`, TODAY_PLAN_DEEP_LINK);
    assert.equal(resolveLaunchRoute(MISTAKES_DEEP_LINK, ''), 'mistakes');
    assert.equal(resolveLaunchRoute(SENTENCES_DEEP_LINK, ''), 'sentences');
    assert.equal(resolveLaunchRoute('lexiglow://word?spelling=Ephemeral', ''), 'lookupWord');
    assert.equal(parseLaunchUri('lexiglow://word?spelling=Ephemeral').spelling, 'ephemeral');
    assert.equal(resolveLaunchRoute('lexiglow://article?id=12', ''), 'article');
    assert.equal(parseLaunchUri('lexiglow://article?id=12').articleId, 12);
  });
  console.log(`${checks} launch route checks passed`);
})().catch(error => { console.error(error); process.exitCode = 1; });
