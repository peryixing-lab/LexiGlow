import { PrivacyGate } from './PrivacyGate';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import { AudioService } from '../service/AudioService';
import { AudioFlowService } from '../service/AudioFlowService';
import { SharedWordService } from '../service/SharedWordService';
import { LiveStudyService } from '../service/LiveStudyService';
import { AdaptiveWindowController } from '../utils/AdaptiveWindow';
import { parseLaunchUri, resolveLaunchRoute } from '../utils/LaunchRouteUtils';

export default class EntryAbility extends UIAbility {
  private readonly privacy = new PrivacyGate();
  private mainWindow: window.Window | undefined = undefined;
  private windowController: AdaptiveWindowController | undefined = undefined;
  private foldListening: boolean = false;
  private readonly foldListener = (status: display.FoldStatus): void => {
    const half = status === display.FoldStatus.FOLD_STATUS_HALF_FOLDED ||
      status === display.FoldStatus.FOLD_STATUS_HALF_FOLDED_WITH_SECOND_HALF_FOLDED ||
      status === display.FoldStatus.FOLD_STATUS_HALF_FOLDED_WITH_SECOND_EXPANDED;
    const previous = AppStorage.get<boolean>('lexiglowHalfFolded') || false;
    AppStorage.setOrCreate('lexiglowHalfFolded', half);
    if (half && !previous) { this.context.eventHub.emit('halfFolded'); }
  };
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.privacy.start(this.context, (): void => this.startApplication(want, launchParam));
  }

  private startApplication(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    AudioService.getInstance().initialize(this.context);
    this.captureRoute(want, false);
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (error) { hilog.warn(0x0000, 'Ciying', 'Could not apply system theme'); }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    if (this.privacy.waiting) {
      this.privacy.start(this.context, (): void => this.startApplication(want, launchParam));
      return;
    }
    this.captureRoute(want, true);
  }

  private captureRoute(want: Want, notify: boolean): void {
    SharedWordService.captureWant(want).then((captured: boolean) => {
      if (!captured) { return; }
      AppStorage.setOrCreate('launchRoute', 'shared');
      this.context.eventHub.emit('openRoute', 'shared', 0);
    }).catch(() => {});
    const rawUri = typeof want.uri === 'string' ? want.uri : '';
    const parameterRoute = typeof want.parameters?.route === 'string' ? want.parameters.route as string : '';
    const route = resolveLaunchRoute(rawUri, parameterRoute);
    const parsedUri = rawUri.length > 0 && typeof parseLaunchUri === 'function' ? parseLaunchUri(rawUri) : undefined;
    const wordId = route === 'todayPlan' ? 0 : (parsedUri && parsedUri.wordId > 0 ? parsedUri.wordId : Number(want.parameters?.wordId || 0));
    if (!route || route === 'shared') { return; }
    if (parsedUri && parsedUri.spelling) {
      AppStorage.setOrCreate('launchSpelling', parsedUri.spelling);
    }
    if (parsedUri && parsedUri.articleId !== 0) {
      AppStorage.setOrCreate('launchArticleId', parsedUri.articleId);
    }
    if (route === 'sharedArticle' && typeof want.parameters?.lexiglowSharedArticle === 'string') {
      AppStorage.setOrCreate('lexiglowSharedArticleTitle', String(want.parameters?.lexiglowSharedTitle || '知萤联动笔记'));
      AppStorage.setOrCreate('lexiglowSharedArticleBody', want.parameters.lexiglowSharedArticle as string);
    }
    AppStorage.setOrCreate('launchRoute', route);
    AppStorage.setOrCreate('launchWordId', wordId);
    if (notify) { this.context.eventHub.emit('openRoute', route, wordId); }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    if (this.privacy.waiting) {
      this.privacy.show(this.context, windowStage, (): void => {
        this.loadHome(windowStage);
        this.onForeground();
      });
      return;
    }
    this.loadHome(windowStage);
  }

  private loadHome(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) { hilog.error(0x0000, 'Ciying', 'Page load failed, code %{public}d', err.code); }
      else {
        this.mainWindow = windowStage.getMainWindowSync();
        this.windowController = new AdaptiveWindowController(this.mainWindow);
        this.windowController.start();
        this.syncWindowBackground();
        try {
          if (display.isFoldable()) {
            display.on('foldStatusChange', this.foldListener);
            this.foldListening = true;
            this.foldListener(display.getFoldStatus());
          }
        } catch {}
      }
    });
  }

  onConfigurationUpdate(configuration: Configuration): void {
    this.syncWindowBackground(configuration.colorMode);
  }

  private syncWindowBackground(colorMode: ConfigurationConstant.ColorMode | undefined = this.context.config.colorMode): void {
    if (!this.mainWindow) { return; }
    this.windowController?.syncTitleTheme(colorMode);
    try {
      // System bars and exposed safe-area pixels use the same themed backing as the page.
      const color = this.context.resourceManager.getColorByNameSync('background');
      this.mainWindow.setWindowBackgroundColor(`#${(color >>> 0).toString(16).padStart(8, '0')}`);
    } catch {
      hilog.warn(0x0000, 'Ciying', 'Window background update failed');
    }
  }

  private stopFoldListener(): void {
    if (!this.foldListening) { return; }
    try {
      display.off('foldStatusChange', this.foldListener);
      this.foldListening = false;
    } catch (error) { hilog.warn(0x0000, 'Ciying', 'Could not remove fold listener'); }
  }

  onWindowStageDestroy(): void {
    this.privacy.detach(this.context);
    if (this.privacy.waiting) { return; }
    this.windowController?.stop();
    this.windowController = undefined;
    this.mainWindow = undefined;
    this.stopFoldListener();
  }

  onForeground(): void {
    if (this.privacy.waiting) { return; }
    this.context.eventHub.emit('appVisibility', true);
  }
  onBackground(): void {
    if (this.privacy.waiting) { return; }
    this.context.eventHub.emit('appVisibility', false);
    AudioService.getInstance().stopForeground();
  }
  onDestroy(): void {
    if (this.privacy.waiting) { return; }
    this.windowController?.stop();
    this.mainWindow = undefined;
    this.stopFoldListener();
    LiveStudyService.getInstance().stop();
    AudioFlowService.getInstance().release();
    AudioService.getInstance().destroy();
  }
}
