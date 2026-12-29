import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { window } from '@kit.ArkUI';
import { POLICY_BLOCKS, POLICY_DATES, POLICY_SOURCES, POLICY_TITLE, PolicyBlock } from '../pages/PrivacyPolicyText';

const CONSENT_EVENT: string = 'privacyPolicyAccepted';
const VERSION_KEY: string = 'acceptedVersion';

const STORE_OPTIONS: preferences.Options = { name: 'privacy_consent' };

// Compare the public policy as displayed, independent of app builds and visual styling.
// Legacy date-only records require confirmation once. Only explicit acceptance saves this snapshot.
function policySnapshot(): string {
  const paragraphs = POLICY_BLOCKS.map((block: PolicyBlock): string => block.text);
  return JSON.stringify([POLICY_TITLE, POLICY_DATES, POLICY_SOURCES].concat(paragraphs));
}

export enum PrivacyConsentState {
  FirstVisit,
  PolicyUpdated,
  Accepted
}

export function privacyConsentState(context: common.UIAbilityContext): PrivacyConsentState {
  try {
    const saved = preferences.getPreferencesSync(context, STORE_OPTIONS).getSync(VERSION_KEY, '');
    if (typeof saved === 'string' && saved.trim().length > 0) {
      return saved === policySnapshot() ? PrivacyConsentState.Accepted : PrivacyConsentState.PolicyUpdated;
    }
  } catch {
    // Never infer consent or an update from a missing or unreadable record.
  }
  return PrivacyConsentState.FirstVisit;
}

export async function acceptPrivacyPolicy(context: common.UIAbilityContext): Promise<void> {
  let store: preferences.Preferences | undefined;
  try {
    store = preferences.getPreferencesSync(context, STORE_OPTIONS);
    store.putSync(VERSION_KEY, policySnapshot());
    await store.flush();
  } catch {
    // A failed flush must not leave a positive result in the process cache.
    try { store?.deleteSync(VERSION_KEY); } catch {}
    throw new Error('Unable to save privacy consent');
  }
  context.eventHub.emit(CONSENT_EVENT);
}

export class PrivacyGate {
  private pendingLaunch?: () => void;
  private listener?: () => void;

  get waiting(): boolean {
    return this.pendingLaunch !== undefined;
  }

  start(context: common.UIAbilityContext, launch: () => void): void {
    // While the dialog is open, keep only the most recent launch request.
    if (this.waiting) {
      this.pendingLaunch = launch;
      return;
    }
    if (privacyConsentState(context) === PrivacyConsentState.Accepted) {
      launch();
    } else {
      this.pendingLaunch = launch;
    }
  }

  show(context: common.UIAbilityContext, stage: window.WindowStage, resume: () => void): void {
    this.detach(context);
    this.listener = (): void => {
      const launch = this.pendingLaunch;
      if (!launch) { return; }
      this.detach(context);
      this.pendingLaunch = undefined;
      launch();
      resume();
    };
    context.eventHub.on(CONSENT_EVENT, this.listener);
    // Replacing this window's content after consent leaves no privacy page on the back stack.
    stage.loadContent('pages/PrivacyConsent').catch((): void => {
      this.detach(context);
      context.terminateSelf().catch((): void => {});
    });
  }

  detach(context: common.UIAbilityContext): void {
    if (this.listener) {
      context.eventHub.off(CONSENT_EVENT, this.listener);
      this.listener = undefined;
    }
  }
}
