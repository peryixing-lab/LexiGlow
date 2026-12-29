import { hapTasks, OhosHapContext, OhosPluginId } from '@ohos/hvigor-ohos-plugin';
import { hvigor, HvigorNode, HvigorPlugin } from '@ohos/hvigor';
import { execFileSync } from 'child_process';
import { resolve } from 'path';

const lexicore: HvigorPlugin = {
  pluginId: 'lexiglow.lexicore',
  apply(node: HvigorNode) {
    // Only active targets have a PreBuild task after node evaluation.
    hvigor.nodesEvaluated(() => {
      const context = node.getContext(OhosPluginId.OHOS_HAP_PLUGIN) as OhosHapContext;
      const targets: string[] = [];
      context.targets(target => targets.push(target.getTargetName() + '@PreBuild'));
      if (targets.length === 0) { return; }
      node.registerTask({
        name: 'compileLexiCore',
        postDependencies: targets,
        run() {
          const root = resolve(node.getNodePath(), '..');
          execFileSync('/bin/bash', ['tools/native.sh', 'ohos'], { cwd: root, stdio: 'inherit' });
        }
      });
    });
  }
};

export default {
  system: hapTasks,
  plugins: [lexicore]
};
