/* Test real ArkTS page transition policy helpers across phone, tablet and 2in1. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const deveco = process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents';
const ts = require(process.env.LEXIGLOW_TYPESCRIPT ||
  path.join(deveco, 'plugins/openharmony/ace-server/node_modules/typescript'));

function loadEts(relPath) {
  const filename = path.resolve(__dirname, '..', relPath);
  const compiled = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
    fileName: filename
  });
  const mod = new Module(filename, module);
  mod.filename = filename;
  const origResolve = Module._resolveFilename;
  Module._resolveFilename = function(request, parent, isMain, options) {
    if (request.startsWith('.') && !request.endsWith('.ets') && !request.endsWith('.js')) {
      const candidate = path.resolve(path.dirname(parent.filename), request + '.ets');
      if (fs.existsSync(candidate)) {
        return candidate;
      }
    }
    return origResolve.call(this, request, parent, isMain, options);
  };
  const origExt = require.extensions['.ets'];
  require.extensions['.ets'] = (m, f) => {
    const out = ts.transpileModule(fs.readFileSync(f, 'utf8'), {
      compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
      fileName: f
    });
    m._compile(out.outputText, f);
  };
  try {
    mod._compile(compiled.outputText, filename);
  } finally {
    Module._resolveFilename = origResolve;
    if (origExt) {
      require.extensions['.ets'] = origExt;
    } else {
      delete require.extensions['.ets'];
    }
  }
  return mod.exports;
}

const {
  deviceMotionClass,
  destinationTransitionKind,
  primaryTabEntrySpec,
  stageTransitionSpec
} = loadEts('entry/src/main/ets/utils/PageTransitions.ets');

let checks = 0;
function check(label, action) {
  action();
  checks++;
  console.log(`PASS ${label}`);
}

const WIDTHS = [320, 390, 600, 719, 720, 840, 1040, 1280, 1920];
const DEVICES = ['phone', 'tablet', '2in1'];

check('deviceMotionClass aligns with phone, tablet and desktop workspace breakpoints', () => {
  for (const width of WIDTHS) {
    assert.equal(deviceMotionClass(width, 'phone'), 'phone', `phone at ${width}vp`);
    assert.equal(deviceMotionClass(width, 'tablet'), width >= 720 ? 'tablet' : 'phone', `tablet at ${width}vp`);
    assert.equal(deviceMotionClass(width, '2in1'), width >= 720 ? 'desktop' : 'phone', `2in1 at ${width}vp`);
  }
});

check('destinationTransitionKind uses unified native DEFAULT across all routes and device forms', () => {
  const routes = [
    'WordDetail', 'Learn', 'Article', 'Articles', 'Mistakes', 'LearnedWords',
    'Import', 'EditWord', 'RestoreBackup', 'SharedWords', 'Summary', 'WordList',
    'PracticeLibrary', 'Sentences', 'SentenceRecall'
  ];
  for (const device of DEVICES) {
    for (const width of WIDTHS) {
      for (const route of routes) {
        assert.equal(
          destinationTransitionKind(route, width, device),
          'default',
          `${device} ${width}vp ${route}`
        );
      }
    }
  }
});

check('primaryTabEntrySpec covers phone portrait/landscape, tablet, and 2in1 cleanly', () => {
  assert.deepEqual(primaryTabEntrySpec(390, 'phone', 0, 2), { duration: 250, offsetX: 20, offsetY: 0 });
  assert.deepEqual(primaryTabEntrySpec(390, 'phone', 3, 1), { duration: 250, offsetX: -20, offsetY: 0 });
  assert.deepEqual(primaryTabEntrySpec(840, 'phone', 0, 2), { duration: 240, offsetX: 0, offsetY: 12 });

  for (const width of WIDTHS) {
    if (width >= 720) {
      assert.deepEqual(primaryTabEntrySpec(width, 'tablet', 0, 2), { duration: 240, offsetX: 0, offsetY: 12 }, `tablet ${width}vp`);
      assert.deepEqual(primaryTabEntrySpec(width, '2in1', 0, 2), { duration: 200, offsetX: 0, offsetY: 8 }, `2in1 ${width}vp`);
    } else {
      assert.deepEqual(primaryTabEntrySpec(width, 'tablet', 0, 2), { duration: 250, offsetX: 20, offsetY: 0 }, `narrow tablet fwd ${width}vp`);
      assert.deepEqual(primaryTabEntrySpec(width, 'tablet', 2, 0), { duration: 250, offsetX: -20, offsetY: 0 }, `narrow tablet bwd ${width}vp`);
      assert.deepEqual(primaryTabEntrySpec(width, '2in1', 0, 2), { duration: 250, offsetX: 20, offsetY: 0 }, `narrow 2in1 fwd ${width}vp`);
      assert.deepEqual(primaryTabEntrySpec(width, '2in1', 2, 0), { duration: 250, offsetX: -20, offsetY: 0 }, `narrow 2in1 bwd ${width}vp`);
    }
  }
});

check('stageTransitionSpec obeys desktop <= tablet <= phone pacing with positive metrics', () => {
  const desktop = stageTransitionSpec(1280, '2in1');
  const tablet = stageTransitionSpec(1024, 'tablet');
  const phone = stageTransitionSpec(390, 'phone');

  for (const spec of [desktop, tablet, phone]) {
    assert.ok(spec.enterDuration > 0 && spec.exitDuration > 0);
    assert.ok(spec.stepDuration > 0 && spec.stepOffsetX > 0);
    assert.ok(spec.revealDuration > 0 && spec.sidebarHighlightDuration > 0);
  }
  assert.ok(desktop.enterDuration <= tablet.enterDuration && tablet.enterDuration <= phone.enterDuration);
  assert.ok(desktop.exitDuration <= tablet.exitDuration && tablet.exitDuration <= phone.exitDuration);
  assert.ok(desktop.stepDuration <= tablet.stepDuration && tablet.stepDuration <= phone.stepDuration);
  assert.ok(desktop.stepOffsetX <= tablet.stepOffsetX && tablet.stepOffsetX <= phone.stepOffsetX);
  assert.ok(desktop.revealDuration <= tablet.revealDuration && tablet.revealDuration <= phone.revealDuration);
  assert.ok(desktop.sidebarHighlightDuration <= tablet.sidebarHighlightDuration &&
    tablet.sidebarHighlightDuration <= phone.sidebarHighlightDuration);
});

console.log(`${checks} transition policy checks passed.`);
