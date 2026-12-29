import lexiCoreTest from './LexiCore.test';
import abilityTest from './Ability.test';
import platformNativeTest from './PlatformNative.test';

export default function testsuite() {
  abilityTest();
  lexiCoreTest();
  platformNativeTest();
}
