// Use the same N-API implementation as HarmonyOS. Only the module path changes.
const Module = require('node:module');
const original = Module._load;
Module._load = function (name, parent, main) {
  if (name === 'liblexiglow.so') return require('../target/host/lexiglow.node');
  return original.call(this, name, parent, main);
};
