import { previewRows, preparePreview } from '../service/LibraryPageState';
import { historyWords } from '../service/HomePageState';
import { BookImportTask } from '../service/BookImportTask';
import { WorkspaceHome } from './WorkspaceHome';
import { ExperienceService } from '../service/ExperienceService';
import { PracticeRecommendation, SentenceMemory } from '../model/ExperienceModels';
import { ReadingRecommendation } from '../model/ArticleModels';
import { ArticleService } from '../service/ArticleService';
import { LexiNoteBridgeService } from '../service/LexiNoteBridgeService';
import { recommendPractice } from '../utils/ExperienceUtils';
import { WordExperiencePanel } from '../components/WordExperiencePanel';
import { SentenceCollectionPage } from './SentenceCollectionPage';
import { SentenceRecallPage } from './SentenceRecallPage';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { accessibility } from '@kit.AccessibilityKit';
import { deviceInfo, pasteboard } from '@kit.BasicServicesKit';
import { KeyCode } from '@kit.InputKit';
import { LengthMetrics, UIUtils, uiMaterial } from '@kit.ArkUI';
import { AppSnapshot, Word, WordProgress, WordBook, ReviewRecord, ReviewResult, StudySession, StudyItem, UserSettings, DaySummary, WordEnrichment, DataExport, DictionaryBook } from '../model/AppModels';
import { LearningService } from '../service/LearningService';
import { AudioService } from '../service/AudioService';
import { PronunciationPresenter } from '../service/PronunciationPresenter';
import { AudioFlowService } from '../service/AudioFlowService';
import { HapticService } from '../service/HapticService';
import { LiveStudyService, StudyLiveState } from '../service/LiveStudyService';
import { FormService } from '../service/FormService';
import { ReminderService } from '../service/ReminderService';
import { TransferService } from '../service/TransferService';
import { AlphabetWordList } from '../components/AlphabetWordList';
import { ImmersiveDock } from '../components/ImmersiveDock';
import { PrimaryNavigation } from '../components/PrimaryNavigation';
import { dailyPlanProgress, isDailyPlanComplete } from '../utils/DailyPlanUtils';
import { strengthName } from '../utils/MemoryUtils';
import { dateKey } from '../utils/TimeUtils';
import { MeaningChallengePage } from './MeaningChallengePage';
import { LearnedWordsPage } from './LearnedWordsPage';
import { AudioFlowPage } from './AudioFlowPage';
import { QuietReviewPage } from './QuietReviewPage';
import { MistakeBookPage } from './MistakeBookPage';
import { ArticleLibraryPage } from './ArticleLibraryPage';
import { ArticlePage } from './ArticlePage';
import { ClozeChallengePage } from './ClozeChallengePage';
import { ReadAlongPanel } from '../components/ReadAlongPanel';
import { BooksPage } from './BooksPage';
import { StatisticsPage } from './StatisticsPage';
import { ProfilePage } from './ProfilePage';
import { ChoiceChip, PageAction, PageHeading, SmallStat } from '../components/PageControls';
import { SpellingChallengePage } from './SpellingChallengePage';
import { ConstellationPage } from './ConstellationPage';
import { SharedWordsPage } from './SharedWordsPage';
import { WordKnowledgeCard } from '../components/WordKnowledgeCard';
import { HomeConstellationCard as ConstellationHomeCard } from '../components/HomeConstellationCard';
import { spellingHint, spellingMatches } from '../utils/SpellingUtils';
import { bottomContentOffset } from '../utils/SafeAreaUtils';
import { AdaptiveWindowState, adaptiveWindowState, INTEGRATED_TITLE_HEIGHT, WORKSPACE_TITLE_HEIGHT } from '../utils/AdaptiveWindow';
import { PAGE_MAX_WIDTH, primaryPageMaxWidth, dashboardUsesColumns, pageHorizontalPadding, primaryNavigationRailWidth, responsiveColumnCount, responsiveCardWidth, usesWorkspace, usesSplitStudy, wordListColumnCount } from '../utils/ResponsiveLayout';
import { destinationTransitionKind, primaryTabEntrySpec, stageTransitionSpec } from '../utils/PageTransitions';

interface HeaderOptions { title: string; action: () => void; }
interface LearningToolOptions { name: string; embedded: boolean; }

/** lg breakpoint (>= 840vp): tablet landscape / 2in1 / folded-wide; two-column layouts. */
const BREAKPOINT_LG: number = 840;
/** md breakpoint (>= 600vp): tablet portrait / unfolded; wider single column. */
const BREAKPOINT_MD: number = 600;

@Entry
@ComponentV2
struct Index {
  @Local snapshot: AppSnapshot = new AppSnapshot();
  @Local ready: boolean = false;
  @Local error: string = '';
  @Local busy: boolean = false;
  @Local recallDueIds: string[] = [];
  @Local recallIds: string[] = [];
  @Local recallVisible: boolean = false;
  @Local tab: number = 0;
  @Local workspaceTool: string = '';
  @Local primaryVisible: boolean = true;
  @Local viewportWidth: number = 0;
  @Local viewportHeight: number = 0;
  @Local wordListWidth: number = 0;
  @Local windowState: AdaptiveWindowState = adaptiveWindowState();
  @Local titleCollapsed: boolean[] = [false, false, false, false];
  @Local welcomeStep: number = 0;
  @Local welcomeDirection: number = 1;
  @Local tabEntryOpacity: number[] = [1, 1, 1, 1];
  @Local tabEntryOffsetX: number[] = [0, 0, 0, 0];
  @Local tabEntryOffsetY: number[] = [0, 0, 0, 0];
  private preparedTabEntry: number = -1;
  @Local reduceMotion: boolean = true;
  @Local immersiveSupported: boolean = false;
  @Local api2601Supported: boolean = false;
  @Local selectedBook: string = 'cet4';
  @Local selectedTarget: number = 10;
  @Local foundation: string = 'beginner';
  @Local session: StudySession = new StudySession();
  @Local answerVisible: boolean = false;
  @Local undoAvailable: boolean = false;
  @Local lastJudgedWord: string = '';
  @Local detailVisible: boolean = false;
  @Local mistakesVisible: boolean = false;
  @Local articlesVisible: boolean = false;
  @Local learnedVisible: boolean = false;
  @Local recommendation: PracticeRecommendation = new PracticeRecommendation();
  @Local readingPick: ReadingRecommendation = new ReadingRecommendation();
  @Local preferredIds: number[] = [];
  @Local articleSourceKey: string = '';
  @Local experienceError: string = '';
  private experienceVersion: number = 0;
  @Local articleId: number = 0;
  @Local restoreSkipped: number = 0;
  @Local answerOpacity: number = 0;
  @Local currentWord: Word = new Word();
  @Local currentProgress: WordProgress = new WordProgress();
  @Local enrichment: WordEnrichment = new WordEnrichment();
  @Local activityWords: Word[] = [];
  @Local sharedText: string = '';
  @Local nightAvailable: boolean = false;
  @Local spellingAnswer: string = '';
  @Local spellingFeedback: string = '';
  @Local pronunciationMessage: string = '';
  @Local quickRemaining: number = 180;
  @Local spellingEditing: boolean = false;
  private splitBeforeKeyboard: boolean = false;
  @Local history: ReviewRecord[] = [];
  @Local words: Word[] = [];
  @Local workspaceQuery: string = '';
  @Local searchText: string = '';
  @Local listTitle: string = '';
  @Local listBookId: string = '';
  @Local listFilter: string = 'all';
  @Local loadingWords: boolean = false;
  @Local reminderHour: string = '21';
  @Local reminderMinute: string = '00';
  @Local reminderStatusText: string = '';
  @Local reminderFeedback: string = '';
  @Local backupDate: string = '';
  @Local backupLearned: number = 0;
  @Local backupBooks: number = 0;
  @Local backupRecords: number = 0;
  @Local restoreFeedback: string = '';
  private pendingBackup?: DataExport;
  private restoring: boolean = false;
  @Local importName: string = '我的词书';
  @Local importText: string = '';
  @Local importProgress: string = '';
  @Local pendingWords: Word[] = [];
  @Local detailBookId: string = '';
  @Local renameText: string = '';
  @Local editIndex: number = -1;
  @Local editId: number = 0;
  @Local editHeadword: string = '';
  @Local editPhonetic: string = '';
  @Local editMeaning: string = '';
  @Local editExample: string = '';
  @Local editTranslation: string = '';
  private readonly tabScrollers: Scroller[] = [new Scroller(), new Scroller(), new Scroller(), new Scroller()];
  private readonly primaryTabsController: TabsController = new TabsController();
  private readonly welcomeScroller: Scroller = new Scroller();
  private animationReduceListening: boolean = false;
  private readonly animationReduceListener = (enabled: boolean): void => {
    if (this.active) {
      this.reduceMotion = enabled;
      if (enabled) { this.resetPrimaryTabEntry(); }
      this.pathStack.disableAnimation(enabled);
    }
  };
  private readonly titleButtonMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
    interactive: true
  });
  private openingStudy: boolean = false;
  @Local summaryWords: Word[] = [];
  private pathStack: NavPathStack = new NavPathStack();
  private preloadedRoutes: Set<string> = new Set<string>();
  private service: LearningService = LearningService.getInstance();
  private startedAt: number = Date.now();
  private searchTimer: number = -1;
  private searchVersion: number = 0;
  private quickTimer: number = -1;
  private homeTimer: number = -1;
  private currentDay: string = dateKey();
  private refreshVersion: number = 0;
  private reminderMutation: boolean = false;
  private activityOpening: boolean = false;
  private recalledMs: number = 0;
  private wordLoadVersion: number = 0;
  private studyNavigationVersion: number = 0;
  private appForeground: boolean = true;
  private active: boolean = false;
  private autoPronunciationNotice: string = '';
  private readonly pronunciation: PronunciationPresenter = new PronunciationPresenter();
  private studyWordBeforeDetail?: Word;
  private studyProgressBeforeDetail?: WordProgress;
  private studyEnrichmentBeforeDetail?: WordEnrichment;
  private foldListener: () => void = (): void => {
    if (this.appForeground && this.ready && this.snapshot.settings.onboarded && this.pathStack.size() === 0) { this.openActivity('Desk'); }
  };
  private visibilityListener: (visible: boolean) => void = (visible: boolean): void => {
    this.appForeground = visible;
    if (!visible) { this.stopQuickTimer(); this.pronunciation.cancel(); }
    else {
      this.nightAvailable = new Date().getHours() >= 21;
      if (this.ready) { this.refresh().catch(() => {}); }
      if (this.session.mode === 'quick' && this.pathStack.getAllPathName().slice(-1)[0] === 'Learn') { this.startQuickTimer(); }
    }
  };
  private routeListener: (route: string, wordId: number) => void = (route: string, wordId: number): void => {
    this.handleRoute(route, wordId);
  };

  aboutToAppear(): void {
    this.active = true;
    this.api2601Supported = this.detectApi2601();
    try {
      this.immersiveSupported = uiMaterial.isImmersiveMaterialSupported();
    } catch { this.immersiveSupported = false; }
    try {
      this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
      this.pathStack.disableAnimation(this.reduceMotion);
      accessibility.onAnimationReduceStateChange(this.animationReduceListener);
      this.animationReduceListening = true;
    } catch { this.reduceMotion = true; this.pathStack.disableAnimation(true); }
    this.context().eventHub.on('openRoute', this.routeListener);
    this.context().eventHub.on('halfFolded', this.foldListener);
    this.context().eventHub.on('appVisibility', this.visibilityListener);
    this.homeTimer = setInterval(() => {
      this.nightAvailable = new Date().getHours() >= 21;
      const day = dateKey();
      if (day !== this.currentDay && this.ready) {
        this.currentDay = day;
        this.refresh().catch(() => {});
      }
    }, 60000);
    this.initialize();
  }

  aboutToDisappear(): void {
    if (BookImportTask.cancel(this)) { this.busy = false; }
    this.active = false;
    this.refreshVersion++;
    if (this.animationReduceListening) {
      try { accessibility.offAnimationReduceStateChange(this.animationReduceListener); } catch {}
      this.animationReduceListening = false;
    }
    this.pronunciation.cancel();
    this.wordLoadVersion++;
    this.studyNavigationVersion++;
    this.context().eventHub.off('openRoute', this.routeListener);
    this.context().eventHub.off('halfFolded', this.foldListener);
    this.context().eventHub.off('appVisibility', this.visibilityListener);
    this.stopQuickTimer();
    if (this.homeTimer >= 0) { clearInterval(this.homeTimer); }
    if (this.searchTimer >= 0) { clearTimeout(this.searchTimer); }
    if (!AudioFlowService.getInstance().isActive()) { AudioService.getInstance().release(); }
  }

  onPageShow(): void {
    if (this.ready) { this.refresh().catch(() => {}); }
  }

  onBackPress(): boolean {
    if (!this.workspaceTool || this.pathStack.size() > 0) { return false; }
    this.closeWorkspaceTool();
    return true;
  }

  dispatchInitialRoute(): void {
    const route = AppStorage.get<string>('launchRoute') || '';
    const wordId = AppStorage.get<number>('launchWordId') || 0;
    if (route) { this.handleRoute(route, wordId); }
  }

  private detectApi2601(): boolean {
    try {
      return deviceInfo.apiAvailable('26.0.1');
    } catch {
      return false;
    }
  }

  preloadCommonRoutes(): void {
    if (!this.api2601Supported || !this.ready || !this.snapshot.settings.onboarded) {
      return;
    }
    try {
      if (!deviceInfo.apiAvailable('26.0.1')) { return; }
      if (typeof this.pathStack.preloadPath !== 'function') { return; }
    } catch { return; }
    const candidates: string[] = ['PracticeLibrary', 'TodayPlan', 'Articles', 'LearnedWords'];
    for (const name of candidates) {
      if (this.preloadedRoutes.has(name)) { continue; }
      this.preloadedRoutes.add(name);
      try {
        if (deviceInfo.apiAvailable('26.0.1')) {
          this.pathStack.preloadPath(new NavPathInfo(name, ''), {
            onDestroy: () => { this.preloadedRoutes.delete(name); }
          }).catch(() => { this.preloadedRoutes.delete(name); });
        }
      } catch {
        this.preloadedRoutes.delete(name);
      }
    }
  }

  context(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  toast(message: string): void {
    try { this.getUIContext().getPromptAction().showToast({ message: message, duration: 2400 }); }
    catch (_) { console.warn('词萤提示未显示，当前窗口可能已关闭'); }
  }

  async initialize(): Promise<void> {
    this.error = '';
    try {
      await this.service.initialize(this.context());
      await this.refresh();
      this.reminderHour = `${this.snapshot.settings.reminderHour}`;
      this.reminderMinute = this.snapshot.settings.reminderMinute.toString().padStart(2, '0');
      this.applyTheme();
      ReminderService.cleanupLegacyTests(this.context()).catch(() => {});
      this.ready = true;
      this.nightAvailable = new Date().getHours() >= 21;
      this.dispatchInitialRoute();
      if (AppStorage.get<boolean>('lexiglowHalfFolded') && this.pathStack.size() === 0) { this.foldListener(); }
    } catch (err) {
      this.error = '本地词库暂时没能打开，请重试。你的学习记录会保留。';
    }
  }

  private todayNewCount(snapshot: AppSnapshot = this.snapshot): number {
    return snapshot.stats.days.find((day: DaySummary) => day.date === dateKey())?.newCount || 0;
  }

  async refresh(): Promise<void> {
    if (this.restoring) { return; }
    const version = ++this.refreshVersion;
    const snapshot = await this.service.getSnapshot();
    if (version !== this.refreshVersion || this.reminderMutation) { return; }
    this.snapshot = snapshot;
    if (this.pathStack.getAllPathName().slice(-1)[0] !== 'Learn') { this.refreshExperience(); }
    FormService.update(snapshot, this.context()).catch(() => {});
    try {
      await ReminderService.syncDailyProgress(this.context(), snapshot.settings, this.todayNewCount(snapshot));
    } catch (error) {
      if (this.active && version === this.refreshVersion) {
        this.reminderFeedback = '学习记录已保存，提醒状态暂未同步。' + (error as Error).message;
      }
    }
  }

  private async refreshExperience(): Promise<void> {
    const version = ++this.experienceVersion;
    try {
      const attempts = await ExperienceService.getInstance().attempts();
      const session = this.service.getSession();
      const records = await this.service.getSessionHistory(historyWords(session));
      const recommendation = recommendPractice(attempts, session, records);
      const readings = await ArticleService.getInstance().recommendations();
      const memories = await ExperienceService.getInstance().recallRecommendations();
      if (version !== this.experienceVersion) { return; }
      this.recallDueIds = memories.map((memory: SentenceMemory): string => memory.id);
      this.recommendation = recommendation; this.readingPick = readings[0] || new ReadingRecommendation(); this.experienceError = '';
    } catch { if (version === this.experienceVersion) { this.experienceError = '学习建议暂未载入，点此重试'; } }
  }

  private openReading(id: number, key: string = ''): void {
    this.articleId = id; this.articleSourceKey = key;
    this.pathStack.pushPathByName('Article', id);
  }

  private async openSentenceRecall(ids: string[] = []): Promise<void> {
    try {
      await AudioFlowService.getInstance().stop();
      this.recallIds = ids.slice();
      this.pathStack.pushPathByName('SentenceRecall', '');
    } catch { this.toast('原句回忆暂时无法打开，请重试。'); }
  }

  private async openRecommendedPractice(): Promise<void> {
    const mode = this.recommendation.mode;
    if (!mode) { this.openPrimaryRoute('Articles'); return; }
    this.preferredIds = this.recommendation.wordIds.slice();
    try {
      await AudioFlowService.getInstance().stop();
      this.pathStack.pushPathByName(mode === 'meaning' ? 'MeaningChallenge' : mode === 'dictation' ? 'Dictation' :
        mode === 'cloze' ? 'Cloze' : 'Spelling', 'recommended');
    } catch { this.toast('练习暂时无法打开，请重试。'); }
  }

  private startToday(): void {
    if (this.todayComplete()) { this.openPrimaryRoute('Articles'); return; }
    const session = this.service.getSession();
    this.beginStudy(session.index < session.items.length ? session.mode : 'today');
  }

  applyTheme(): void {
    const mode = this.snapshot.settings.themeMode;
    try {
      this.context().getApplicationContext().setColorMode(mode === 'dark' ?
        ConfigurationConstant.ColorMode.COLOR_MODE_DARK : mode === 'light' ?
        ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT : ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (error) { this.toast('暂时无法切换主题，请稍后重试'); }
  }

  handleRoute(route: string, wordId: number): void {
    if (!this.ready || !this.snapshot.settings.onboarded || this.restoring) { return; }
    if (BookImportTask.cancel(this)) { this.busy = false; }
    AppStorage.setOrCreate('launchRoute', '');
    this.wordLoadVersion++;
    this.studyNavigationVersion++;
    this.studyWordBeforeDetail = undefined;
    this.studyProgressBeforeDetail = undefined;
    this.studyEnrichmentBeforeDetail = undefined;
    this.stopQuickTimer();
    LiveStudyService.getInstance().stop();
    this.pathStack.clear();
    this.workspaceTool = '';
    if (route === 'todayPlan') {
      this.tab = 0;
      this.pathStack.pushPathByName('TodayPlan', '');
    }
    else if (route === 'word') { this.openWord(wordId || this.snapshot.dailyWord.id); }
    else if (route === 'lookupWord') {
      const spelling = AppStorage.get<string>('launchSpelling') || '';
      AppStorage.setOrCreate('launchSpelling', '');
      if (spelling) { this.openWordBySpelling(spelling); }
    }
    else if (route === 'article') {
      const targetArticleId = AppStorage.get<number>('launchArticleId') || wordId;
      AppStorage.setOrCreate('launchArticleId', 0);
      if (targetArticleId !== 0) { this.openReading(targetArticleId); }
    }
    else if (route === 'mistakes') { this.pathStack.pushPathByName('Mistakes', ''); }
    else if (route === 'sentences') { this.pathStack.pushPathByName('Sentences', ''); }
    else if (route === 'sharedArticle') {
      const title = AppStorage.get<string>('lexiglowSharedArticleTitle') || '知萤联动笔记';
      const body = AppStorage.get<string>('lexiglowSharedArticleBody') || '';
      AppStorage.setOrCreate('lexiglowSharedArticleTitle', '');
      AppStorage.setOrCreate('lexiglowSharedArticleBody', '');
      if (body) { this.saveAndOpenSharedArticle(title, body); }
    }
    else if (route === 'shared') {
      this.sharedText = AppStorage.get<string>('lexiglowSharedText') || '';
      if (this.sharedText) { this.pathStack.pushPathByName('SharedWords', ''); }
    }
    else if (route === 'audioFlow') { this.openActivity('AudioFlow'); }
    else if (route === 'night' || route === 'desk') { this.openActivity(route === 'night' ? 'Night' : 'Desk'); }
    else if (route === 'spelling' || route === 'constellation') {
      this.pathStack.pushPathByName(route === 'spelling' ? 'Spelling' : 'Constellation', '');
    }
    else if (route === 'review' || route === 'quick' || route === 'today') { this.beginStudy(route); }
  }

  private routeTransition(name: string): NavigationSystemTransitionType {
    destinationTransitionKind(name, this.viewportWidth, deviceInfo.deviceType);
    return NavigationSystemTransitionType.DEFAULT;
  }

  private welcomeTransition(): TransitionEffect {
    if (this.reduceMotion) { return TransitionEffect.IDENTITY; }
    const spec = stageTransitionSpec(this.viewportWidth, deviceInfo.deviceType);
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.combine(TransitionEffect.translate({ x: this.welcomeDirection * spec.stepOffsetX }))
        .animation({ duration: spec.stepDuration, curve: Curve.Friction }),
      TransitionEffect.IDENTITY
    );
  }

  private loadingExitTransition(): TransitionEffect {
    if (this.reduceMotion) { return TransitionEffect.IDENTITY; }
    const spec = stageTransitionSpec(this.viewportWidth, deviceInfo.deviceType);
    return TransitionEffect.asymmetric(
      TransitionEffect.IDENTITY,
      TransitionEffect.OPACITY.animation({ duration: spec.exitDuration, curve: Curve.Sharp })
    );
  }

  private stageEntryTransition(): TransitionEffect {
    if (this.reduceMotion) { return TransitionEffect.IDENTITY; }
    const spec = stageTransitionSpec(this.viewportWidth, deviceInfo.deviceType);
    return TransitionEffect.asymmetric(
      TransitionEffect.OPACITY.animation({ duration: spec.enterDuration, curve: Curve.Friction }),
      TransitionEffect.OPACITY.animation({ duration: spec.exitDuration, curve: Curve.Sharp })
    );
  }

  private setWelcomeStep(step: number): void {
    if (this.busy || step < 0 || step > 3 || step === this.welcomeStep) { return; }
    this.welcomeDirection = step > this.welcomeStep ? 1 : -1;
    this.welcomeScroller.scrollTo({ xOffset: 0, yOffset: 0, animation: false });
    this.welcomeStep = step;
  }

  async finishOnboarding(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      const settings = this.copySettings();
      settings.currentBookId = this.selectedBook;
      settings.dailyNewTarget = this.selectedTarget;
      settings.foundation = this.foundation;
      settings.learningMode = this.foundation === 'sprint' ? 'exam' : 'normal';
      settings.onboarded = true;
      await this.service.updateSettings(settings);
      await this.refresh();
      if (AppStorage.get<string>('launchRoute')) { this.dispatchInitialRoute(); }
      else { this.preloadCommonRoutes(); await this.beginStudy('onboarding'); }
    } catch (err) { this.toast('设置没有保存成功，请再试一次。'); }
    this.busy = false;
  }

  async beginStudy(mode: string): Promise<void> {
    if (!this.ready || this.openingStudy) { return; }
    this.openingStudy = true;
    const navigationVersion = ++this.studyNavigationVersion;
    try {
      await AudioFlowService.getInstance().stop();
      if (navigationVersion !== this.studyNavigationVersion) { this.openingStudy = false; return; }
      const session = await this.service.startSession(mode);
      if (navigationVersion !== this.studyNavigationVersion) { this.openingStudy = false; return; }
      this.session = session;
      this.answerVisible = false;
      if (this.session.items.length === 0) {
        this.toast(mode === 'review' ? '今天暂时没有到期词，可以学几个新词。' : '这本词书已经学完，可以换一本或稍后复习。');
        this.openingStudy = false;
        return;
      }
      await this.loadStudyWord();
      if (navigationVersion !== this.studyNavigationVersion) { this.openingStudy = false; return; }
      this.pathStack.pushPathByName('Learn', mode);
      if (mode === 'quick') { this.startQuickTimer(); this.updateLiveStudy(true); }
    } catch (err) { this.toast('学习队列没能载入，请重试。'); }
    this.openingStudy = false;
  }

  async loadStudyWord(): Promise<void> {
    if (this.session.index < this.session.items.length) {
      const version = ++this.wordLoadVersion;
      const word = this.session.items[this.session.index].word;
      const progress = await this.service.getProgress(word.id);
      const enrichment = await this.service.getWordEnrichment(word.id);
      if (version !== this.wordLoadVersion) { return; }
      this.currentWord = word;
      this.currentProgress = progress;
      this.enrichment = enrichment;
      this.spellingAnswer = '';
      this.spellingFeedback = '';
      this.pronunciationMessage = '';
      this.pronunciation.cancel();
      this.answerVisible = false;
      this.answerOpacity = 0;
      this.startedAt = Date.now();
      this.recalledMs = 0;
      if (this.snapshot.settings.autoPronounce) {
        this.autoPronounceWord(word, version);
      }
    }
  }

  showAnswer(): void {
    if (this.answerVisible || this.busy) { return; }
    this.answerVisible = true;
    this.recalledMs = Math.max(0, Date.now() - this.startedAt);
    HapticService.pulse(this.snapshot.settings.hapticsEnabled);
    if (this.reduceMotion) {
      this.answerOpacity = 1;
    } else {
      const spec = stageTransitionSpec(this.viewportWidth, deviceInfo.deviceType);
      this.getUIContext().animateTo({ duration: spec.revealDuration, curve: Curve.Friction }, () => { this.answerOpacity = 1; });
    }
  }

  async judge(result: ReviewResult): Promise<void> {
    if (this.busy || !this.answerVisible || this.currentWord.id !== this.session.items[this.session.index]?.word.id) { return; }
    this.busy = true;
    const navigationVersion = this.studyNavigationVersion;
    try {
      const judgedWord = this.currentWord.word;
      const session = await this.service.record(result, this.recalledMs);
      this.undoAvailable = this.service.canUndo(); this.lastJudgedWord = judgedWord;
      await this.refresh().catch(() => {});
      if (navigationVersion !== this.studyNavigationVersion) { this.busy = false; return; }
      this.session = session;
    } catch (err) {
      if (navigationVersion !== this.studyNavigationVersion) { this.busy = false; return; }
      this.toast('这一词还没有保存，请再点一次。'); this.busy = false; return;
    }
    this.answerVisible = false;
    HapticService.pulse(this.snapshot.settings.hapticsEnabled, result === ReviewResult.KNOW ? 20 : 12);
    this.updateLiveStudy(false);
    if (navigationVersion !== this.studyNavigationVersion) { this.busy = false; return; }
    if (this.session.index >= this.session.items.length) {
      this.stopQuickTimer();
      LiveStudyService.getInstance().stop();
      HapticService.complete(this.snapshot.settings.hapticsEnabled);
      AudioService.getInstance().stop();
      this.pathStack.replacePathByName('Summary', this.session.mode);
    } else {
      await this.loadStudyWord().catch(() => { this.toast('下一词暂时没能载入，可以返回后继续。'); });
    }
    this.busy = false;
  }

  async undoJudgment(): Promise<void> {
    if (this.busy || !this.undoAvailable) { return; }
    this.busy = true;
    const version = this.studyNavigationVersion;
    try {
      const session = await this.service.undoLast();
      if (version !== this.studyNavigationVersion) { return; }
      this.session = session; this.undoAvailable = false;
      if (this.pathStack.getAllPathName().slice(-1)[0] === 'Summary') {
        this.pathStack.replacePathByName('Learn', session.mode);
      }
      await this.loadStudyWord(); await this.refresh();
      if (session.mode === 'quick') { this.startQuickTimer(); }
      this.updateLiveStudy(false);
      this.toast('已撤销，按真实回忆重新判断。');
    } catch (error) { this.toast((error as Error).message || '撤销暂未完成，请重试'); }
    finally { this.busy = false; }
  }

  private invalidateUndo(): void {
    this.undoAvailable = false;
    this.service.invalidateUndo().catch(() => {});
  }

  async leaveStudy(): Promise<void> {
    this.invalidateUndo();
    this.wordLoadVersion++;
    this.studyNavigationVersion++;
    this.stopQuickTimer();
    LiveStudyService.getInstance().stop();
    AudioService.getInstance().stop();
    this.pathStack.pop();
    await this.refresh().catch(() => {});
  }

  private async openPractice(name: string): Promise<void> {
    try {
      await AudioFlowService.getInstance().stop();
      AudioService.getInstance().stop(); this.pathStack.pushPathByName(name, '');
    } catch (_) { this.toast('请稍后再打开练习。'); }
  }

  private async openActivity(name: string): Promise<void> {
    if (this.activityOpening || !this.ready) { return; }
    this.activityOpening = true;
    try {
      if (name === 'AudioFlow') {
        this.activityWords = AudioFlowService.getInstance().isActive() ? [] : await this.service.getAudioWords(30);
      } else {
        await AudioFlowService.getInstance().stop();
        AudioService.getInstance().stop();
        this.activityWords = name === 'Night' ? await this.service.getNightWords(5) : await this.service.getDeskWords(30);
      }
      this.pathStack.pushPathByName(name, '');
    } catch { this.toast('单词暂时没能载入，请重试。'); }
    finally { this.activityOpening = false; }
  }

  private async openRelatedWord(id: number): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    if (this.pathStack.getAllPathName().indexOf('Learn') >= 0 && !this.studyWordBeforeDetail) {
      this.studyWordBeforeDetail = this.currentWord;
      this.studyProgressBeforeDetail = this.currentProgress;
      this.studyEnrichmentBeforeDetail = this.enrichment;
    }
    if (this.pathStack.getAllPathName().slice(-1)[0] === 'WordDetail') { this.pathStack.pop(); }
    await this.openWord(id);
    this.busy = false;
  }

  private microSpellingActive(): boolean {
    return this.snapshot.settings.spellingRecall && this.currentProgress.strength >= 75 &&
      this.session.items[this.session.index]?.type === 'review' && /^[a-z]{3,30}$/i.test(this.currentWord.word);
  }

  private checkMicroSpelling(): void {
    this.spellingFeedback = spellingMatches(this.currentWord.word, this.spellingAnswer) ? '拼对了。' : '再看一眼拼写，按真实回忆选择。';
    this.getUIContext().getFocusController().clearFocus();
    this.spellingEditing = false;
    this.showAnswer();
  }

  private liveState(): StudyLiveState {
    const state = new StudyLiveState();
    state.startedAt = this.session.startedAt;
    state.completed = this.session.index;
    state.total = this.session.items.length;
    return state;
  }

  private updateLiveStudy(start: boolean): void {
    if (this.session.mode !== 'quick') { return; }
    if (start) { LiveStudyService.getInstance().start(this.liveState()); }
    else { LiveStudyService.getInstance().update(this.liveState()); }
  }

  private stopQuickTimer(): void {
    if (this.quickTimer >= 0) { clearInterval(this.quickTimer); this.quickTimer = -1; }
  }

  private startQuickTimer(): void {
    this.stopQuickTimer();
    // A resumed quick session receives its remaining time; saved judgments remain durable.
    const update = (): void => {
      this.quickRemaining = Math.max(0, 180 - Math.floor((Date.now() - this.session.startedAt) / 1000));
      if (this.quickRemaining === 0 && !this.busy) {
        this.stopQuickTimer();
        LiveStudyService.getInstance().stop();
        AudioService.getInstance().stop();
        if (this.pathStack.getAllPathName().slice(-1)[0] === 'Learn') {
          this.pathStack.replacePathByName('Summary', 'quick');
        }
      }
    };
    update();
    if (this.quickRemaining > 0) { this.quickTimer = setInterval(update, 1000); }
  }

  async leaveSummary(): Promise<void> {
    this.invalidateUndo();
    try {
      await this.service.clearSession();
      this.summaryWords = [];
      this.pathStack.clear();
      await this.refresh();
    } catch (err) { this.toast('请再试一次。'); }
  }

  // Refresh membership on writes. Popping WordDetail must preserve the list and its scroll position.
  private refreshFilteredWords(filter: string): void {
    if (this.listFilter === filter && this.pathStack.getAllPathName().indexOf('WordList') >= 0) {
      this.search();
    }
  }

  async toggleFavorite(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      await this.service.setFavorite(this.currentWord.id, !this.currentProgress.favorite);
      this.refreshFilteredWords('favorites');
      this.currentProgress = await this.service.getProgress(this.currentWord.id);
      await this.refresh();
    } catch (err) { this.toast('收藏没有保存成功。'); }
    this.busy = false;
  }

  async toggleNewWord(): Promise<void> {
    try {
      await this.service.setNewWord(this.currentWord.id, !this.currentProgress.isNewWord);
      this.refreshFilteredWords('new');
      this.currentProgress = await this.service.getProgress(this.currentWord.id);
      await this.refresh();
    } catch (err) { this.toast('生词本没有保存成功。'); }
  }

  async pronounce(text: string): Promise<void> {
    const wordId = this.currentWord.id;
    const version = this.wordLoadVersion;
    const route = this.pathStack.getAllPathName().slice(-1)[0] || '';
    await this.pronunciation.play(text, this.getUIContext(),
      (): boolean => this.active && this.appForeground && version === this.wordLoadVersion &&
        wordId === this.currentWord.id && text === this.currentWord.word &&
        route === (this.pathStack.getAllPathName().slice(-1)[0] || ''),
      (_state: string, message: string): void => { this.pronunciationMessage = message; });
  }

  private async autoPronounceWord(word: Word, version: number): Promise<void> {
    try { await AudioService.getInstance().speak(word.word); }
    catch (error) {
      if (!this.active || !this.appForeground || version !== this.wordLoadVersion || word.id !== this.currentWord.id) { return; }
      const message = `${(error as Error).message || '自动朗读失败。'} 可使用单词旁的发音按钮重试。`;
      this.pronunciationMessage = message;
      if (this.autoPronunciationNotice !== message) { this.autoPronunciationNotice = message; this.toast(message); }
    }
  }

  async copyWord(): Promise<void> {
    try {
      await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.currentWord.word));
      this.toast('单词已复制');
    } catch (err) { this.toast('暂时无法复制'); }
  }

  async openWord(id: number, bookId: string = ''): Promise<void> {
    const version = ++this.wordLoadVersion;
    try {
      const word = bookId ? await this.service.getBookWord(bookId, id) : await this.service.getWord(id);
      const progress = await this.service.getProgress(id);
      const history = await this.service.getHistory(id);
      const enrichment = await this.service.getWordEnrichment(id);
      if (version !== this.wordLoadVersion) { return; }
      this.detailBookId = bookId;
      this.currentWord = word;
      this.currentProgress = progress;
      this.history = history;
      this.enrichment = enrichment;
      this.pathStack.pushPathByName('WordDetail', id);
    } catch (err) {
      if (version !== this.wordLoadVersion) { return; }
      if (this.studyWordBeforeDetail && this.studyProgressBeforeDetail && this.studyEnrichmentBeforeDetail) {
        this.currentWord = this.studyWordBeforeDetail; this.currentProgress = this.studyProgressBeforeDetail;
        this.enrichment = this.studyEnrichmentBeforeDetail;
        this.studyWordBeforeDetail = undefined; this.studyProgressBeforeDetail = undefined; this.studyEnrichmentBeforeDetail = undefined;
      }
      this.toast('这个单词暂时无法打开。');
    }
  }

  async openWordBySpelling(spelling: string): Promise<void> {
    const clean = (spelling || '').trim().toLowerCase().replace(/’/g, "'");
    if (!clean) { return; }
    try {
      const matched = await this.service.findWordBySpelling(clean);
      if (matched) {
        await this.openWord(matched.id);
        return;
      }
      this.sharedText = clean;
      this.pathStack.pushPathByName('SharedWords', '');
    } catch {
      this.toast('这个单词暂时无法打开。');
    }
  }

  async saveAndOpenSharedArticle(title: string, rawBody: string): Promise<void> {
    try {
      const extracted = LexiNoteBridgeService.extractArticleFromMarkdown(rawBody, title);
      const id = await ArticleService.getInstance().save(extracted.title, extracted.body);
      await this.refreshExperience();
      this.openReading(id);
      this.toast(`已导入伴读文章《${extracted.title}》`);
    } catch (err) {
      this.toast((err as Error).message || '文章暂时无法导入，请检查篇幅或数量上限');
    }
  }

  async shareCurrentWordToLexiNote(): Promise<void> {
    if (!this.currentWord || !this.currentWord.word) { return; }
    try {
      const md = LexiNoteBridgeService.buildWordNoteMarkdown(this.currentWord, this.currentProgress, this.enrichment);
      await LexiNoteBridgeService.shareMarkdownToLexiNote(this.context(), this.currentWord.word, md);
    } catch {
      this.toast('暂时无法打开系统分享面板');
    }
  }

  async openList(title: string, bookId: string, filter: string, query: string = ''): Promise<void> {
    this.listTitle = title;
    this.listBookId = bookId;
    this.renameText = title;
    this.listFilter = filter;
    this.searchText = query.trim();
    this.pathStack.pushPathByName('WordList', bookId);
    await this.search();
  }

  scheduleSearch(value: string): void {
    this.searchText = value;
    this.searchVersion++;
    this.loadingWords = true;
    if (this.searchTimer >= 0) { clearTimeout(this.searchTimer); }
    this.searchTimer = setTimeout(() => { this.search(); }, 180);
  }

  async search(): Promise<void> {
    if (this.searchTimer >= 0) { clearTimeout(this.searchTimer); this.searchTimer = -1; }
    const version = ++this.searchVersion;
    this.loadingWords = true;
    try {
      const result = await this.service.getWords(this.listBookId, this.listFilter, this.searchText);
      if (version === this.searchVersion) { this.words = result; }
    } catch (err) {
      if (version === this.searchVersion) {
        this.words = [];
        this.toast('搜索暂时不可用，请重试。');
      }
    }
    if (version === this.searchVersion) { this.loadingWords = false; }
  }

  copySettings(): UserSettings {
    return JSON.parse(JSON.stringify(this.snapshot.settings)) as UserSettings;
  }

  async setBook(bookId: string): Promise<void> {
    const settings = this.copySettings();
    settings.currentBookId = bookId;
    try {
      await this.service.clearSession();
      await this.service.updateSettings(settings);
      await this.refresh();
      this.toast('已切换词书，掌握进度会保留');
    } catch (err) { this.toast('切换没有完成，请再试一次。'); }
  }

  async saveTarget(target: number): Promise<void> {
    const settings = this.copySettings();
    settings.dailyNewTarget = target;
    await this.saveSettings(settings);
  }

  async saveSettings(settings: UserSettings): Promise<boolean> {
    this.refreshVersion++;
    try {
      await this.service.updateSettings(settings);
      const snapshot = JSON.parse(JSON.stringify(this.snapshot)) as AppSnapshot;
      snapshot.settings = settings; this.snapshot = snapshot;
      await this.refresh().catch(() => {});
      this.applyTheme(); return true;
    } catch (err) { this.toast('设置没有保存成功，请重试。'); return false; }
  }

  async changeTheme(theme: string): Promise<void> {
    const settings = this.copySettings(); settings.themeMode = theme; await this.saveSettings(settings);
  }

  async changeAutoPronounce(enabled: boolean): Promise<void> {
    const settings = this.copySettings();
    settings.autoPronounce = enabled;
    settings.autoPronounceConfigured = true;
    await this.saveSettings(settings);
  }

  async saveReminder(enabled: boolean): Promise<void> {
    if (this.busy) { return; }
    const hour = Number(this.reminderHour); const minute = Number(this.reminderMinute);
    if (enabled && (!/^\d{1,2}$/.test(this.reminderHour) || !/^\d{1,2}$/.test(this.reminderMinute) ||
      !Number.isInteger(hour) || hour < 0 || hour > 23 || !Number.isInteger(minute) || minute < 0 || minute > 59)) {
      this.toast('请填写有效的时间：小时 0–23，分钟 0–59。'); return;
    }
    this.busy = true;
    this.reminderMutation = true;
    this.refreshVersion++;
    const previousSettings = this.copySettings();
    try {
      await ReminderService.configure(this.context(), enabled, hour, minute,
        this.todayNewCount(), this.snapshot.settings.dailyNewTarget);
      const settings = this.copySettings();
      settings.reminderEnabled = enabled; settings.reminderHour = hour; settings.reminderMinute = minute;
      const saved = await this.saveSettings(settings);
      if (!saved) {
        await ReminderService.configure(this.context(), previousSettings.reminderEnabled,
          previousSettings.reminderHour, previousSettings.reminderMinute,
          this.todayNewCount(), previousSettings.dailyNewTarget);
        throw new Error('提醒偏好未保存，已恢复原提醒设置。');
      }
      this.reminderMutation = false;
      await this.refresh().catch(() => {});
      this.reminderFeedback = enabled ? (this.todayNewCount() >= this.snapshot.settings.dailyNewTarget ?
        '今天的目标已完成，今天不再提醒；明天继续按设定时间判断。' : '每日提醒已开启，未完成当天目标时才会提醒。') : '每日学习提醒已关闭。';
      this.toast(enabled ? '学习提醒已开启' : '学习提醒已关闭');
      await this.refreshReminderStatus();
    } catch (err) {
      this.reminderFeedback = (err as Error).message || '提醒未能设置，请检查通知权限和设备支持。';
      this.toast(this.reminderFeedback);
    }
    this.reminderMutation = false;
    this.busy = false;
  }

  async refreshReminderStatus(): Promise<void> {
    try {
      const status = await ReminderService.status(this.context());
      if (!this.active) { return; }
      this.reminderStatusText = status.notificationEnabled ?
        `系统通知已允许 · ${status.dailyReminderId >= 0 ? (status.dailySkippedToday ? '今天不再提醒，明天继续' : '每日提醒已登记') : '每日提醒未登记'}` :
        '系统通知未允许，请在系统设置中开启词萤通知。';
    } catch (err) {
      if (this.active) { this.reminderStatusText = (err as Error).message || '暂时无法读取提醒状态。'; }
    }
  }

  async prepareImport(name: string, words: Word[]): Promise<void> {
    const task = BookImportTask.current(this);
    const resolved = await this.service.resolveImportWords(words, task);
    task?.check();
    const pending = await preparePreview(resolved, task);
    task?.check();
    this.importName = name;
    this.pendingWords = pending;
    this.pathStack.pushPathByName('ImportPreview', '');
  }

  async importFile(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const task = BookImportTask.begin(this, (text: string) => { this.importProgress = text; });
    try {
      const book = await TransferService.importFile(this.context(), task);
      task.check();
      if (book.words.length > 0) { await this.prepareImport(book.name, book.words); }
    } catch (err) {
      const message = (err as Error).message || '';
      if (BookImportTask.current(this) === task && !message.startsWith('已取消')) {
        this.toast(message || '导入未完成，请检查文件格式。');
      }
    } finally {
      if (task.finish(this)) { this.busy = false; }
    }
  }

  async importPasted(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    const task = BookImportTask.begin(this, (text: string) => { this.importProgress = text; });
    try {
      const book = await TransferService.parseAsync(this.importText, this.importName, task);
      task.check();
      await this.prepareImport(book.name, book.words);
    } catch (err) {
      if (BookImportTask.current(this) === task) { this.toast((err as Error).message || '请检查单词列表格式。'); }
    } finally {
      if (task.finish(this)) { this.busy = false; }
    }
  }

  unresolvedCount(): number {
    return Number(previewRows(this.pendingWords)[0]);
  }

  previewWords(): Word[] {
    return previewRows(this.pendingWords).slice(1).map((row: string) => this.pendingWords[Number(row)]);
  }

  async confirmImport(): Promise<void> {
    if (this.busy) { return; }
    if (this.unresolvedCount() > 0) { this.toast('还有单词没有释义，点开补充后再导入。'); return; }
    this.busy = true;
    try {
      const count = await this.service.importWords(this.importName, this.pendingWords);
      this.pendingWords = []; this.importText = ''; await this.refresh();
      this.pathStack.clear(); this.tab = 1; this.toast(`已导入 ${count} 个词`);
    } catch (err) { this.toast((err as Error).message || '导入未完成，请重试。'); }
    this.busy = false;
  }

  async renameBook(): Promise<void> {
    if (this.busy) { return; } this.busy = true;
    try {
      await this.service.renameBook(this.listBookId, this.renameText);
      this.listTitle = this.renameText.trim(); await this.refresh(); this.toast('词书名称已保存');
    } catch (err) { this.toast((err as Error).message || '名称没有保存成功。'); }
    this.busy = false;
  }

  editWord(word: Word, index: number = -1): void {
    this.editIndex = index; this.editId = word.id;
    this.editHeadword = word.word; this.editPhonetic = word.phonetic; this.editMeaning = word.meaning;
    this.editExample = word.example; this.editTranslation = word.translation;
    this.pathStack.pushPathByName('EditWord', '');
  }

  async saveEditedWord(): Promise<void> {
    if (this.busy) { return; }
    if (!this.editHeadword.trim() || !this.editMeaning.trim()) {
      this.toast('请填写单词和释义。'); return;
    }
    const task = this.editIndex >= 0 ? BookImportTask.begin(this, () => {}) : undefined;
    this.busy = true;
    const word = new Word(); word.id = this.editId;
    word.word = this.editHeadword.trim(); word.phonetic = this.editPhonetic.trim(); word.meaning = this.editMeaning.trim();
    word.example = this.editExample.trim(); word.translation = this.editTranslation.trim();
    try {
      if (task) {
        const next = this.pendingWords.slice();
        next[this.editIndex] = word;
        await preparePreview(next, task, this.editIndex);
        task.check();
        this.pendingWords = next;
      } else {
        this.currentWord = await this.service.updateBookWord(this.detailBookId, this.editId, word);
        this.editId = this.currentWord.id;
        this.currentProgress = await this.service.getProgress(this.currentWord.id);
        this.history = await this.service.getHistory(this.currentWord.id);
        await this.search();
        await this.refresh();
      }
      this.pathStack.pop(); this.toast('单词内容已保存');
    } catch (err) {
      if (!task || BookImportTask.current(this) === task) { this.toast((err as Error).message || '内容没有保存成功。'); }
    } finally {
      if (!task || task.finish(this)) { this.busy = false; }
    }
  }

  async exportBook(format: string): Promise<void> {
    if (!this.listBookId || this.busy) { return; } this.busy = true;
    try {
      const words = await this.service.exportBook(this.listBookId);
      const path = await TransferService.exportBookFile(this.context(), this.listTitle, words, format);
      if (path) { this.toast('词书已导出'); }
    } catch (err) {
      const message = (err as Error).message || '';
      if (!message.startsWith('已取消')) { this.toast(message || '导出未完成，请重试。'); }
    }
    this.busy = false;
  }

  async exportData(): Promise<void> {
    if (this.busy) { return; } this.busy = true;
    try {
      const path = await TransferService.exportFile(this.context(), await this.service.exportParts());
      if (path) { this.toast('学习数据已导出'); }
    } catch (err) {
      const message = (err as Error).message || '';
      if (!message.startsWith('已取消')) { this.toast(message || '导出未完成，可以稍后重试。'); }
    }
    this.busy = false;
  }

  async selectBackup(): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    try {
      const backup = await TransferService.importBackup(this.context());
      this.pendingBackup = backup;
      this.backupDate = new Date(backup.exportedAt).toLocaleString();
      this.backupLearned = backup.progress.filter((item: WordProgress) => item.reviewCount > 0).length;
      this.backupBooks = backup.books.filter((book: DictionaryBook) => book.category === 'custom').length;
      this.backupRecords = backup.records.length;
      this.restoreFeedback = '';
      this.pathStack.pushPathByName('RestoreBackup', '');
    } catch (error) {
      const message = (error as Error).message || '备份读取失败，请重新选择。';
      if (!message.startsWith('已取消')) { this.toast(message); }
    } finally { this.busy = false; }
  }

  async confirmRestore(): Promise<void> {
    if (this.busy || !this.pendingBackup) { return; }
    this.busy = true;
    this.restoring = true;
    this.refreshVersion++;
    this.restoreFeedback = '正在恢复，请稍候…';
    this.pronunciation.cancel();
    this.stopQuickTimer();
    try {
      this.restoreSkipped = await this.service.restoreData(this.pendingBackup);
    } catch (error) {
      this.restoreFeedback = '恢复未完成，本机原有数据已保留。' + (error as Error).message;
      this.restoring = false;
      this.busy = false;
      return;
    }
    // Persistence has committed. A subsequent UI or reminder refresh cannot undo that success.
    this.pendingBackup = undefined;
    this.session = this.service.getSession();
    this.words = []; this.history = []; this.summaryWords = [];
    this.studyWordBeforeDetail = undefined; this.studyProgressBeforeDetail = undefined;
    this.studyEnrichmentBeforeDetail = undefined;
    this.wordLoadVersion++; this.studyNavigationVersion++;
    this.pathStack.clear(); this.tab = 3;
    this.restoring = false;
    try {
      await this.refresh();
      this.applyTheme();
      this.toast(this.restoreSkipped > 0 ? `学习进度已恢复，${this.restoreSkipped} 个词头未匹配，已跳过。` : '学习进度已恢复');
    } catch (_) { this.toast('学习进度已恢复，请重新打开页面查看。'); }
    this.busy = false;
  }

  activeBookName(): string {
    const book = this.snapshot.books.find((book: WordBook) => book.id === this.snapshot.settings.currentBookId);
    return book ? book.name : '核心词汇';
  }

  progressValue(): number {
    return dailyPlanProgress(this.snapshot.plan);
  }

  todayComplete(): boolean {
    return isDailyPlanComplete(this.snapshot.plan);
  }

  todayActionLabel(): string {
    if (this.todayComplete()) { return '今日计划完成，读一小篇  →'; }
    const session = this.service.getSession();
    return session.index < session.items.length ? '继续上次的学习  →' : '开始今天的学习  →';
  }

  strengthName(strength: number): string {
    return strengthName(strength);
  }

  resultName(result: number): string { return result === 2 ? '认识' : result === 1 ? '模糊' : '不认识'; }

  isWide(): boolean { return this.viewportWidth >= BREAKPOINT_LG; }

  isMedium(): boolean { return this.viewportWidth >= BREAKPOINT_MD; }

  useWorkspace(): boolean { return usesWorkspace(this.viewportWidth, deviceInfo.deviceType); }

  private isLearningTool(name: string): boolean {
    return name === 'PracticeLibrary' || name === 'Articles' || name === 'Sentences' || name === 'Mistakes';
  }

  private openPrimaryRoute(name: string): void {
    if (this.busy) { return; }
    if (name === 'PracticeLibrary') { this.preferredIds = []; }
    if (this.useWorkspace() && this.pathStack.size() === 0 && this.isLearningTool(name)) {
      if (name === this.workspaceTool) { return; }
      if (name === 'PracticeLibrary' || this.workspaceTool === 'Sentences') { this.refreshExperience(); }
      this.workspaceTool = name;
      return;
    }
    this.pathStack.pushPathByName(name, '');
  }

  private closeWorkspaceTool(): void {
    if (this.workspaceTool === 'Sentences') { this.refreshExperience(); }
    this.workspaceTool = '';
  }

  private workspaceAction(action: string): void {
    if (this.pathStack.size() > 0 || this.busy) { return; }
    if (this.isLearningTool(action)) { this.openPrimaryRoute(action); return; }
    switch (action) {
      case 'Search':
        this.openList('搜索词典', '', 'all', this.workspaceQuery);
        this.workspaceQuery = '';
        break;
      case 'Today': this.startToday(); break;
      case 'Review': this.beginStudy('review'); break;
      case 'Word': this.openWord(this.snapshot.dailyWord.id); break;
      case 'Pronounce':
        AudioService.getInstance().speak(this.snapshot.dailyWord.word)
          .catch((error: Error) => { this.toast(error.message || '暂时无法播放发音'); });
        break;
      case 'Spelling':
      case 'Dictation':
      case 'MeaningChallenge':
      case 'Cloze':
        this.preferredIds = [];
        this.openPractice(action);
        break;
      case 'Recommended': this.openRecommendedPractice(); break;
      case 'Recall': this.openSentenceRecall(); break;
      case 'Retry': this.refreshExperience(); break;
      case 'Read':
        if (this.readingPick.article.id !== 0) { this.openReading(this.readingPick.article.id); }
        else { this.openPrimaryRoute('Articles'); }
        break;
      case 'Constellation': this.pathStack.pushPathByName(action, ''); break;
    }
  }

  private titleAction(index: number): void {
    if (index === 1) { this.pathStack.pushPathByName('Import', ''); }
    else if (index === 2) { this.exportData(); }
    else if (index === 3) {
      this.changeTheme(this.context().config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? 'light' : 'dark');
    } else if (this.useWorkspace()) { this.beginStudy('quick'); }
    else { this.openList('搜索词典', '', 'all'); }
  }

  private splitStudy(): boolean {
    // A soft keyboard resizes the window. Keep the focused input mounted until editing ends.
    if (this.spellingEditing && this.viewportWidth >= 840) { return this.splitBeforeKeyboard; }
    return usesSplitStudy(this.viewportWidth, this.viewportHeight, deviceInfo.deviceType);
  }

  private resetPrimaryTabEntry(): void {
    this.preparedTabEntry = -1;
    this.tabEntryOpacity = [1, 1, 1, 1];
    this.tabEntryOffsetX = [0, 0, 0, 0];
    this.tabEntryOffsetY = [0, 0, 0, 0];
  }

  preparePrimaryTabEntry(fromIndex: number, toIndex: number): void {
    if (this.reduceMotion || toIndex < 0 || toIndex >= 4 || fromIndex === toIndex) {
      this.resetPrimaryTabEntry();
      return;
    }
    if (this.preparedTabEntry === toIndex) {
      return;
    }
    const spec = primaryTabEntrySpec(this.viewportWidth, deviceInfo.deviceType, fromIndex, toIndex);
    if (spec.duration <= 0) {
      this.resetPrimaryTabEntry();
      return;
    }
    const startOpacity: number[] = [1, 1, 1, 1];
    const startOffsetX: number[] = [0, 0, 0, 0];
    const startOffsetY: number[] = [0, 0, 0, 0];
    startOpacity[toIndex] = 0;
    startOffsetX[toIndex] = spec.offsetX;
    startOffsetY[toIndex] = spec.offsetY;
    this.tabEntryOpacity = startOpacity;
    this.tabEntryOffsetX = startOffsetX;
    this.tabEntryOffsetY = startOffsetY;
    this.preparedTabEntry = toIndex;
    try { UIUtils.flushUIUpdates(); } catch {}
  }

  private playPrimaryTabEntry(fromIndex: number, toIndex: number): void {
    if (this.reduceMotion || toIndex < 0 || toIndex >= 4 || fromIndex === toIndex) {
      this.resetPrimaryTabEntry();
      return;
    }
    const spec = primaryTabEntrySpec(this.viewportWidth, deviceInfo.deviceType, fromIndex, toIndex);
    if (spec.duration <= 0) {
      this.resetPrimaryTabEntry();
      return;
    }
    if (this.preparedTabEntry !== toIndex) {
      this.preparePrimaryTabEntry(fromIndex, toIndex);
    } else {
      try { UIUtils.flushUIUpdates(); } catch {}
    }
    this.preparedTabEntry = -1;
    try {
      this.getUIContext().animateTo({ duration: spec.duration, curve: Curve.Friction }, () => {
        this.tabEntryOpacity = [1, 1, 1, 1];
        this.tabEntryOffsetX = [0, 0, 0, 0];
        this.tabEntryOffsetY = [0, 0, 0, 0];
      });
    } catch {
      this.resetPrimaryTabEntry();
    }
  }

  switchWorkspaceTab(index: number): void {
    if (this.pathStack.size() > 0 || index < 0 || index >= 4) { return; }
    if (index === this.tab) { this.closeWorkspaceTool(); return; }
    this.preparePrimaryTabEntry(this.tab, index);
    this.primaryTabsController.changeIndex(index);
  }

  selectTab(index: number): void {
    if (index === this.tab) { return; }
    const previous: number = this.tab;
    this.workspaceTool = '';
    this.tab = index;
    this.playPrimaryTabEntry(previous, index);
    this.refresh().catch(() => {});
  }

  mainPaneWidth(): number {
    // Hidden Tabs can report stale Scroll sizes; derive the pane from the current navigation layout.
    return Math.max(0, this.viewportWidth - primaryNavigationRailWidth(this.viewportWidth, deviceInfo.deviceType));
  }

  mainPagePadding(): number {
    return this.isMedium() ? pageHorizontalPadding(this.mainPaneWidth()) : 24;
  }

  mainContentWidth(index: number = 0): number {
    const paneWidth = this.mainPaneWidth();
    return Math.max(0, Math.min(primaryPageMaxWidth(index), paneWidth) - this.mainPagePadding() * 2);
  }

  useDashboardColumns(): boolean { return dashboardUsesColumns(this.mainContentWidth(2)); }

  useHomeColumns(): boolean { return this.mainContentWidth() >= 720; }

  compactMainPage(): boolean { return this.isMedium() && this.viewportHeight < 600; }

  primaryTitleHeight(): number {
    if (!this.useWorkspace()) { return 56; }
    return this.windowState.titleButtonInset > 0 ? WORKSPACE_TITLE_HEIGHT : 76;
  }

  private titleRightPadding(minimum: number): number {
    return Math.max(minimum, this.windowState.titleButtonInset + 12);
  }

  private workspaceSearchWidth(index: number): number {
    const extra = this.titleRightPadding(this.mainTitlePadding()) - this.mainTitlePadding();
    return Math.min(380, (this.mainContentWidth(index) - extra) * 0.4);
  }

  mainTitlePadding(): number {
    return this.mainPagePadding() + Math.max(0, (this.mainPaneWidth() - PAGE_MAX_WIDTH) / 2);
  }

  /** Exact gap-aware widths prevent a wrapped half-width card in small windows. */
  cardGridWidth(gap: number = 16, minimumWidth: number = 300, maximumColumns: number = 2): number | string {
    const width = this.mainContentWidth();
    return width > 0 ? responsiveCardWidth(width,
      responsiveColumnCount(width, minimumWidth, maximumColumns, gap), gap) : '100%';
  }

  usesLargeWordList(): boolean {
    return deviceInfo.deviceType === 'tablet' || deviceInfo.deviceType === '2in1';
  }

  wordListColumns(): number {
    if (!this.usesLargeWordList()) { return this.isWide() ? 2 : 1; }
    const width = Math.min(this.wordListWidth || this.viewportWidth, PAGE_MAX_WIDTH);
    return wordListColumnCount(Math.max(0, width - 48), 12);
  }

  handleStudyKey(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) { return false; }
    if (this.busy) { return false; }
    if (event.keyCode === KeyCode.KEYCODE_ESCAPE) { this.leaveStudy(); return true; }
    if (this.spellingEditing) { return false; }
    if (event.keyCode === KeyCode.KEYCODE_P || event.keyCode === KeyCode.KEYCODE_R) { this.pronounce(this.currentWord.word); return true; }
    if (event.keyCode === KeyCode.KEYCODE_S) { this.toggleFavorite(); return true; }
    if (event.keyCode === KeyCode.KEYCODE_SPACE || event.keyCode === KeyCode.KEYCODE_ENTER) {
      if (!this.answerVisible && this.session.index < this.session.items.length) { this.showAnswer(); return true; }
      return false;
    }
    if (!this.answerVisible) { return false; }
    if (event.keyCode === KeyCode.KEYCODE_1 || event.keyCode === KeyCode.KEYCODE_J) { this.judge(ReviewResult.FORGET); return true; }
    if (event.keyCode === KeyCode.KEYCODE_2 || event.keyCode === KeyCode.KEYCODE_K) { this.judge(ReviewResult.FUZZY); return true; }
    if (event.keyCode === KeyCode.KEYCODE_3 || event.keyCode === KeyCode.KEYCODE_L) { this.judge(ReviewResult.KNOW); return true; }
    return false;
  }

  completedCount(type: string): number {
    return this.session.items.slice(0, this.session.index).filter((item: StudyItem) => item.type === type).length;
  }

  @Builder
  BackHeader($$: HeaderOptions) {
    Row({ space: 12 }) {
      Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(22).fontColor([$r('app.color.text_primary')])
      }.width(40).height(40).padding(0)
        .systemMaterial(this.immersiveSupported ? this.titleButtonMaterial : undefined).accessibilityText('返回').onClick($$.action)
      Text($$.title).fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).layoutWeight(1)
        .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
    }.width('100%').height('100%').padding({ left: 20, right: 20 }).expandSafeArea([SafeAreaType.SYSTEM])
  }

  @Builder
  Welcome() {
    Scroll(this.welcomeScroller) {
    Row() {
      Column({ space: 24 }) {
        Row() {
          Text('LexiGlow').fontSize(13).letterSpacing(3).fontColor($r('app.color.text_secondary'))
          Blank()
          Text(`${this.welcomeStep + 1} / 4`).fontSize(13).fontColor($r('app.color.text_secondary'))
        }.width('100%').padding({ right: this.windowState.titleButtonInset })
        ForEach([this.welcomeStep], (step: number) => {
          Column({ space: 24 }) {
            this.WelcomeStep(step)
          }.width('100%').transition(this.welcomeTransition())
        }, (step: number) => `${step}`)
        if (this.welcomeStep > 0) {
          Button('上一步').fontSize(14).backgroundColor(Color.Transparent).fontColor($r('app.color.text_secondary'))
            .onClick(() => { this.setWelcomeStep(this.welcomeStep - 1); })
        }
      }.padding(26).width('100%').constraintSize({ maxWidth: 620 })
    }.width('100%').justifyContent(FlexAlign.Center)
    }.width('100%').height('100%').scrollBar(BarState.Off)
  }

  @Builder
  WelcomeStep(step: number) {
    if (step === 0) {
      Column({ space: 24 }) {
        Image($r('app.media.ciying_icon')).width(112).height(112).borderRadius(30)
        Text('词萤').fontSize(42).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text('让单词一点一点亮起来').fontSize(21).fontColor($r('app.color.text_primary'))
        Text('每天一点光，慢慢记住更多词。\n从 3 个词开始，也是一份进步。')
          .fontSize(16).fontColor($r('app.color.text_secondary')).lineHeight(29).textAlign(TextAlign.Center)
      }.width('100%').padding({ top: 50, bottom: 48 })
      PageAction({ busy: this.busy, label: '开始点亮第一个词  →', action: () => { this.setWelcomeStep(1); }, primary: true })
      Text('无需注册 · 学习记录保存在本机').fontSize(13).fontColor($r('app.color.text_secondary'))
    } else if (step === 1) {
      PageHeading({ compact: this.compactMainPage(), title: '你想向哪里出发？', subtitle: '选一本词书，之后随时可以换。' })
      ForEach(this.snapshot.books.filter((book: WordBook) => !book.id.startsWith('custom')), (book: WordBook) => {
        Button({ type: ButtonType.Normal }) {
          Row() {
            Column({ space: 5 }) {
              Text(book.name).fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text(`${book.totalCount} 个词`).fontSize(13).fontColor(this.selectedBook === book.id ? $r('app.color.glow_secondary') : $r('app.color.text_secondary'))
            }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            Text(this.selectedBook === book.id ? '●' : '○').fontSize(22).fontColor($r('app.color.text_primary'))
          }.width('100%').padding(20)
        }.width('100%').borderRadius(20).backgroundColor(this.selectedBook === book.id ?
          $r('app.color.glow') : $r('app.color.surface')).onClick(() => { this.selectedBook = book.id; })
      }, (book: WordBook) => JSON.stringify(book))
      PageAction({ busy: this.busy, label: '继续', action: () => { this.setWelcomeStep(2); }, primary: true })
    } else if (step === 2) {
      PageHeading({ compact: this.compactMainPage(), title: '从你现在的节奏开始', subtitle: '选择起点，会为你推荐下一步的每日目标。' })
      this.FoundationOption('beginner', '刚开始', '先熟悉核心词，每次只学一点。')
      this.FoundationOption('regular', '有一点基础', '新词和复习，保持一个舒服的比例。')
      this.FoundationOption('sprint', '正在冲刺', '优先稳住到期词，再认识新词。')
      PageAction({ busy: this.busy, label: '继续', action: () => { this.setWelcomeStep(3); }, primary: true })
    } else {
      PageHeading({ compact: this.compactMainPage(), title: '每天留一点时间给自己', subtitle: '先定一个小目标，之后可在“我的”中调整。' })
      Row({ space: 8 }) {
        ForEach([10, 20, 30, 50], (target: number) => {
          ChoiceChip({ label: `${target} 词`, selected: this.selectedTarget === target, action: () => { this.selectedTarget = target; } })
        }, (target: number) => `${target}`)
      }.width('100%')
      Column({ space: 12 }) {
        Text(`约 ${Math.ceil(this.selectedTarget * 0.4)} 分钟 / 天`).fontSize(26).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text('提醒默认关闭。体验之后，可以在“我的”里选一个适合你的时间。')
          .fontSize(15).fontColor($r('app.color.text_secondary')).lineHeight(25)
      }.padding(24).width('100%').alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.surface')).borderRadius(24)
      PageAction({ busy: this.busy, label: '先体验 3 个词  →', action: () => { this.finishOnboarding(); }, primary: true })
      Text('先回忆，再看答案。忘记也是学习的一部分。').fontSize(13).fontColor($r('app.color.text_secondary'))
    }
  }

  @Builder
  FoundationOption(value: string, title: string, subtitle: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 9 }) {
        Text(title).fontSize(20).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text(subtitle).fontSize(14).fontColor(this.foundation === value ? $r('app.color.glow_secondary') : $r('app.color.text_secondary')).lineHeight(23)
      }.width('100%').padding(24).alignItems(HorizontalAlign.Start)
    }.width('100%').borderRadius(22).backgroundColor(this.foundation === value ?
      $r('app.color.glow') : $r('app.color.surface')).onClick(() => {
        if (this.foundation !== value) {
          this.foundation = value;
          this.selectedTarget = value === 'beginner' ? 10 : value === 'sprint' ? 30 : 20;
        }
      })
  }

  @Builder
  HomeDueCard() {
    if (this.snapshot.dueCount > 0) {
      Row({ space: 15 }) {
        Column({ space: 6 }) {
          Text('该和老朋友见面了').fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text(this.snapshot.plan.backlogCount > 100 ?
            `${this.snapshot.dueCount} 个到期词 · 今天先复习 ${Math.max(0, this.snapshot.plan.reviewTarget - this.snapshot.plan.reviewDone)} 个` :
            `${this.snapshot.dueCount} 个到期词 · 分几次完成也可以`).fontSize(13).fontColor($r('app.color.text_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Button('复习 →').height(46).fontSize(14).backgroundColor($r('app.color.brand_ink'))
          .fontColor($r('app.color.inverse_text')).onClick(() => { this.beginStudy('review'); })
      }.padding(22).borderRadius(24).backgroundColor($r('app.color.surface')).width('100%')
    }
  }

  @Builder
  HomePlanCard() {
    Column({ space: this.compactMainPage() ? 14 : 18 }) {
      Row() {
        Text('今日计划').fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Blank()
        Text(this.activeBookName()).fontSize(12).fontColor($r('app.color.glow_secondary')).maxLines(1)
      }.width('100%')
      Row({ space: 8 }) {
        Text(`${this.snapshot.plan.newDone + this.snapshot.plan.reviewDone}`).fontSize(this.compactMainPage() ? 46 : 54).fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
        Text(`/ ${this.snapshot.plan.newTarget + this.snapshot.plan.reviewTarget}`).fontSize(23)
          .fontColor($r('app.color.glow_secondary')).margin({ top: 18 })
        Blank()
        Text('一点点\n亮起来').fontSize(13).lineHeight(21).fontColor($r('app.color.glow_secondary'))
      }.width('100%')
      Progress({ value: this.progressValue(), total: 100, type: ProgressType.Linear })
        .color($r('app.color.brand_ink')).backgroundColor($r('app.color.glow_track')).style({ strokeWidth: 6 })
      Row() {
        Text(`新词 ${this.snapshot.plan.newDone}/${this.snapshot.plan.newTarget} · 复习 ${this.snapshot.plan.reviewDone}/${this.snapshot.plan.reviewTarget} 次`)
          .fontSize(13).fontColor($r('app.color.glow_secondary'))
        Blank()
        Text(`约 ${this.snapshot.plan.estimatedMinutes} 分钟`).fontSize(13).fontColor($r('app.color.glow_secondary'))
      }.width('100%')
      PageAction({ busy: this.busy, label: this.todayActionLabel(), action: () => { this.startToday(); }, primary: true })
    }.padding(this.compactMainPage() ? 20 : 24).width('100%').backgroundColor($r('app.color.glow')).borderRadius(28)
  }

  @Builder
  TodayPlanPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 22 }) {
            PageHeading({ compact: this.compactMainPage(), title: '今天，按自己的节奏来。', subtitle: `${dateKey()} · 查看今天的新词与复习目标` })
            this.HomePlanCard()
          }.padding(24).width('100%').constraintSize({ maxWidth: 680 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .contentEndOffset(bottomContentOffset(this.getUIContext()))
        .align(this.isMedium() ? Alignment.Top : Alignment.Center).scrollBar(BarState.Off)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  HomeQuickCards() {
    Flex({
      direction: FlexDirection.Row,
      alignItems: ItemAlign.Stretch,
      space: { main: LengthMetrics.vp(12) }
    }) {
      Button({ type: ButtonType.Normal }) {
        Column({ space: 9 }) {
          Text('↗').fontSize(26).fontColor($r('app.color.text_primary'))
          Text('3 分钟速学').fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text('等车、排队，刚刚好').fontSize(12).fontColor($r('app.color.text_secondary'))
        }.padding(22).width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).backgroundColor($r('app.color.surface')).borderRadius(24).onClick(() => { this.beginStudy('quick'); })
      Button({ type: ButtonType.Normal }) {
        Column({ space: 9 }) {
          Text('✦').fontSize(26).fontColor($r('app.color.success'))
          Text('每日一词').fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text(this.snapshot.dailyWord.word).fontSize(13).fontColor($r('app.color.text_secondary')).maxLines(1)
          if (this.useHomeColumns()) {
            Text(this.snapshot.dailyWord.meaning).fontSize(13).lineHeight(21)
              .fontColor($r('app.color.text_secondary')).maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }.padding(22).width('100%').alignItems(HorizontalAlign.Start)
      }.layoutWeight(1).backgroundColor($r('app.color.surface')).borderRadius(24)
        .onClick(() => { this.openWord(this.snapshot.dailyWord.id); })
    }.width('100%')
  }

  @Builder
  HomeChallengeCard() {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 14 }) {
        Text('译').fontSize(26).fontWeight(FontWeight.Medium).fontColor($r('app.color.success'))
        Column({ space: 7 }) {
          Text('中文释义挑战').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text('从已学单词中出题，写出一个意思就过关').fontSize(12).lineHeight(20)
            .fontColor($r('app.color.text_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text('→').fontSize(22).fontColor($r('app.color.text_primary'))
      }.padding(22).width('100%')
    }.width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
      .onClick(() => { this.pathStack.pushPathByName('MeaningChallenge', ''); })
  }

  @Builder
  HomeConstellationCard() {
    ConstellationHomeCard({ learnedCount: this.snapshot.stats.totalLearned,
      onOpen: () => { this.pathStack.pushPathByName('Constellation', ''); } })
  }

  @Builder
  HomeSceneCard() {
    Column({ space: 12 }) {
      Text('换一种方式记住它').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      PageAction({ busy: this.busy, label: '听词磨耳朵  ·  闭眼回忆', action: () => { this.openActivity('AudioFlow'); }, primary: false })
      PageAction({ busy: this.busy, label: '错题本 · 集中巩固', action: () => { this.openPrimaryRoute('Mistakes'); }, primary: false })
      PageAction({ busy: this.busy, label: '语境填空 · 在句子里用词', action: () => { this.openPractice('Cloze'); }, primary: false })
      PageAction({ busy: this.busy, label: '听音写词 · 5 词 90 秒', action: () => { this.openPractice('Dictation'); }, primary: false })
      PageAction({ busy: this.busy, label: '拼写速记  ·  5 词 90 秒', action: () => {
        AudioFlowService.getInstance().stop().then(() => { this.pathStack.pushPathByName('Spelling', ''); })
          .catch(() => { this.toast('听词暂未停止，请稍后再打开拼写速记。'); });
      }, primary: false })
      PageAction({ busy: this.busy, label: '书桌伴读  ·  静音翻页时钟', action: () => { this.openActivity('Desk'); }, primary: false })
      if (this.nightAvailable) {
        PageAction({ busy: this.busy, label: '晚间 30 秒过电影', action: () => { this.openActivity('Night'); }, primary: false })
      }
    }.padding(22).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  HomeOverviewCard() {
    Column({ space: 18 }) {
      Text('积累的一点光').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Row({ space: 12 }) {
        SmallStat({ value: `${this.snapshot.stats.totalLearned}`, label: '已学单词' })
        SmallStat({ value: `${this.snapshot.stats.mastered}`, label: '已掌握' })
        SmallStat({ value: `${this.snapshot.stats.streak}`, label: '连续学习天' })
      }.width('100%')
    }.width('100%').padding(this.compactMainPage() ? 20 : 24)
      .alignItems(HorizontalAlign.Start).backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  HomeNextStepCard() {
    Column({ space: 14 }) {
      Text(this.recommendation.mode ? '可选的一小步' : '按自己的节奏来').fontSize(18).fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).width('100%')
      if (this.recommendation.mode) {
        Text(this.recommendation.reason).fontSize(14).lineHeight(24).fontColor($r('app.color.text_secondary')).width('100%')
        PageAction({ busy: this.busy, label: this.recommendation.title, action: () => { this.openRecommendedPractice(); }, primary: false })
      }
      if (this.recallDueIds.length > 0) {
        PageAction({ busy: this.busy, label: `可选 · 回忆之前收藏的 ${this.recallDueIds.length} 条原句`,
          action: () => { this.openSentenceRecall(); }, primary: false })
      }
      PageAction({ busy: this.busy, label: '专项练习 · 自己选一种方式', action: () => { this.openPrimaryRoute('PracticeLibrary'); }, primary: false })
      if (this.experienceError) { Button(this.experienceError).fontColor($r('app.color.text_secondary')).onClick(() => { this.refreshExperience(); }) }
    }.padding(22).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  HomeReadingCard() {
    Column({ space: 12 }) {
      Text('今日读得懂').fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      Text(this.readingPick.article.title || '把学过的词，放回生活里').fontSize(21).lineHeight(30)
        .fontColor($r('app.color.text_primary')).width('100%')
      Text(this.readingPick.article.id !== 0 ? `${this.readingPick.article.level} · ${this.readingPick.article.topic} · 约 ${this.readingPick.article.readingMinutes} 分钟` : '离线短文 · 点词收藏原句 · 读后回忆')
        .fontSize(14).lineHeight(24).fontColor($r('app.color.text_secondary')).width('100%')
      if (this.readingPick.reason) {
        Text(this.readingPick.reason).fontSize(13).lineHeight(22).fontColor($r('app.color.text_secondary')).width('100%')
      }
      PageAction({ busy: this.busy, label: this.readingPick.paragraphIndex > 0 && !this.readingPick.completed ? '接着上次读 →' : '读一小篇 →',
        action: () => { if (this.readingPick.article.id !== 0) { this.openReading(this.readingPick.article.id); }
          else { this.pathStack.pushPathByName('Articles', ''); } }, primary: false })
    }.padding(22).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  PracticeLibraryPage() {
    Scroll() {
      Column({ space: 18 }) {
        Text('换一种方式，再记牢一些。').fontSize(25).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text('独立练习不会增加今日背词任务。按自己的需要选择，也可以随时结束。').fontSize(14).lineHeight(24)
          .fontColor($r('app.color.text_secondary'))
        this.HomeChallengeCard()
        this.HomeSceneCard()
      }.padding({ top: 76, bottom: 40, left: 24, right: 24 }).width('100%').constraintSize({ maxWidth: 800 })
    }.width('100%').height('100%').align(Alignment.Top).backgroundColor($r('app.color.background'))
  }

  @Builder
  Home() {
    Column({ space: this.compactMainPage() ? 14 : 18 }) {
      PageHeading({ compact: this.compactMainPage(), id: 'tab-heading-0', title: '今天，也只学一点点。', subtitle: this.snapshot.stats.streak > 0 ?
        `连续学习 ${this.snapshot.stats.streak} 天 · 每一次回忆都在积累` : '欢迎回来。今天从几个词开始就好。' })
      if (this.useHomeColumns()) {
        Row({ space: 24 }) {
          Column({ space: 18 }) {
            this.HomePlanCard()
            this.HomeOverviewCard()
            this.HomeConstellationCard()
          }.layoutWeight(1.15).alignItems(HorizontalAlign.Start)
          Column({ space: 18 }) {
            this.HomeQuickCards()
            this.HomeNextStepCard()
            this.HomeReadingCard()
            Text(`本周进入掌握阶段 +${this.snapshot.stats.weekMastered} 词`).fontSize(13).fontColor($r('app.color.success'))
              .width('100%')
          }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        this.HomePlanCard()
        this.HomeQuickCards()
        this.HomeNextStepCard()
        this.HomeConstellationCard()
        this.HomeReadingCard()
        Text(`本周进入掌握阶段 +${this.snapshot.stats.weekMastered} 词`).fontSize(13).fontColor($r('app.color.success'))
          .width('100%').margin({ bottom: 6 })
      }
    }.width('100%')
  }

  @Builder
  StudyPrompt() {
    Text(this.session.items[this.session.index]?.type === 'review' ? '再次见面' : '认识一个新词')
      .fontSize(13).letterSpacing(2).fontColor($r('app.color.text_secondary'))
    Text(this.microSpellingActive() && !this.answerVisible ? spellingHint(this.currentWord.word) : this.currentWord.word)
      .maxFontSize(this.isWide() ? 52 : 40).minFontSize(24).fontWeight(FontWeight.Medium).fontFamily('serif')
      .fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center).maxLines(2)
      .gesture(LongPressGesture().onAction(() => { this.copyWord(); }))
    Row({ space: 12 }) {
      Text(this.currentWord.phonetic).constraintSize({ maxWidth: '75%' }).fontSize(16).fontColor($r('app.color.text_secondary'))
      Button('♪').width(48).height(48).fontSize(24).backgroundColor($r('app.color.soft_surface'))
        .fontColor($r('app.color.text_primary')).accessibilityText('播放英文发音').onClick(() => { this.pronounce(this.currentWord.word); })
    }
    if (this.pronunciationMessage) {
      Text(this.pronunciationMessage).fontSize(13).lineHeight(22)
        .fontColor($r('app.color.text_secondary')).width('100%')
    }
  }

  @Builder
  StudyRecall() {
    if (this.answerVisible) {
      Column({ space: 20 }) {
        if (this.spellingFeedback) { Text(this.spellingFeedback).fontSize(15).fontColor($r('app.color.success')) }
        Text(this.currentWord.meaning).fontSize(22).fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary')).lineHeight(32).width('100%')
        WordKnowledgeCard({ enrichment: this.enrichment, autoExpand: this.currentProgress.consecutiveFailures >= 2,
          onOpenWord: (id: number) => { this.openRelatedWord(id); } })
        if (this.currentWord.example) {
          Divider().color($r('app.color.divider'))
          Text(this.currentWord.example).fontSize(18).fontColor($r('app.color.text_primary')).lineHeight(29).width('100%')
          Text(this.currentWord.translation).fontSize(15).fontColor($r('app.color.text_secondary')).lineHeight(25).width('100%')
        }
      }.padding(26).width('100%').backgroundColor($r('app.color.surface')).borderRadius(26)
        .opacity(this.answerOpacity).translate({ y: (1 - this.answerOpacity) * 8 })
    } else {
      if (this.microSpellingActive()) {
        Text(this.currentWord.meaning).fontSize(20).lineHeight(31).fontColor($r('app.color.text_primary'))
        TextInput({ text: this.spellingAnswer, placeholder: '中间字母，或完整单词' }).height(56).maxLength(30)
          .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
          .onChange((value: string) => { this.spellingAnswer = value; })
          .onFocus(() => { this.splitBeforeKeyboard = this.splitStudy(); this.spellingEditing = true; }).onBlur(() => { this.spellingEditing = false; })
          .onSubmit(() => { this.checkMicroSpelling(); })
        Button('检查拼写').height(48).backgroundColor($r('app.color.soft_surface')).fontColor($r('app.color.text_primary'))
          .onClick(() => { this.checkMicroSpelling(); })
      } else {
        Text('先想一想，它的意思是什么？').fontSize(16).fontColor($r('app.color.text_secondary')).margin({ top: this.splitStudy() ? 0 : 36 })
        WordExperiencePanel({ wordId: this.currentWord.id, compact: true })
      }
    }
    if (this.currentProgress.lastResponseMs > 3500 || this.currentProgress.consecutiveFailures >= 2) {
      Text('这个词值得慢慢巩固，可以借助搭配和辨析。').fontSize(12).lineHeight(22).fontColor($r('app.color.text_secondary'))
    }
  }

  @Builder
  StudyControls() {
    Column({ space: 14 }) {
      if (this.undoAvailable) {
        Button(`已判断 ${this.lastJudgedWord} · 撤销`).height(40).width('100%')
          .backgroundColor($r('app.color.soft_surface')).fontColor($r('app.color.text_primary'))
          .enabled(!this.busy).onClick(() => { this.undoJudgment(); })
      }
      if (this.answerVisible) {
        Row({ space: 9 }) {
          this.Judgment('不认识', '早点再见一次', ReviewResult.FORGET)
          this.Judgment('模糊', '再巩固一下', ReviewResult.FUZZY)
          this.Judgment('认识', '能回忆核心意思', ReviewResult.KNOW)
        }.width('100%')
      } else { PageAction({ busy: this.busy, label: '显示释义', action: () => { this.showAnswer(); }, primary: true }); }
      if (this.viewportHeight >= 480) {
        Text(this.isWide() ? '空格/Enter 释义 · 1/J 不认识 · 2/K 模糊 · 3/L 认识 · P/R 发音 · S 收藏 · Esc 返回' :
          '忘记也没关系，我们会安排下次见面。').fontSize(12).fontColor($r('app.color.text_secondary'))
      }
    }.padding({ left: this.splitStudy() ? 0 : 24, right: this.splitStudy() ? 0 : 24,
      bottom: Math.max(16, this.windowState.bottomInset), top: this.viewportHeight < 480 ? 6 : 12 })
      .width('100%').constraintSize({ maxWidth: 640 })
  }

  @Builder
  StudyColumns() {
    Row({ space: 24 }) {
      Scroll() {
        Column({ space: 24 }) {
          this.StudyPrompt()
        }.width('100%').padding(24)
      }.layoutWeight(0.9).height('100%').align(Alignment.Center).scrollBar(BarState.Auto)
        .backgroundColor($r('app.color.glow')).borderRadius(28).clip(true)
      Column() {
        Scroll() {
          Column({ space: 18 }) {
            this.StudyRecall()
          }.width('100%').padding({ top: 12, bottom: 12 })
        }.width('100%').layoutWeight(1).scrollBar(BarState.Auto)
          .align(Alignment.Center)
        this.StudyControls()
      }.layoutWeight(1.1).height('100%')
    }.width('100%').constraintSize({ maxWidth: 1200 }).layoutWeight(1)
      .padding({ left: 26, right: 26, top: 20, bottom: 16 })
  }

  @Builder
  LearnPage() {
    Column() {
      Row() {
        Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([$r('app.color.text_primary')])
        }.width(48).height(48).padding(0).systemMaterial(this.immersiveSupported ? this.titleButtonMaterial : undefined)
          .accessibilityText('保存进度并返回').onClick(() => { this.leaveStudy(); })
        Text(`${Math.min(this.session.index + 1, this.session.items.length)} / ${this.session.items.length}`)
          .fontSize(15).fontColor($r('app.color.text_secondary')).layoutWeight(1).textAlign(TextAlign.Center)
        Button(this.currentProgress.favorite ? '★' : '☆').width(48).height(48).fontSize(25)
          .backgroundColor(Color.Transparent).fontColor($r('app.color.text_primary'))
          .accessibilityText(this.currentProgress.favorite ? '取消收藏' : '收藏单词').onClick(() => { this.toggleFavorite(); })
      }.padding({ left: 14, right: this.titleRightPadding(14) }).width('100%')
        .height(this.windowState.titleButtonInset > 0 ? INTEGRATED_TITLE_HEIGHT : 48)
        .constraintSize({ maxWidth: this.splitStudy() ? 1200 : '100%' })
      Progress({ value: this.session.index, total: Math.max(1, this.session.items.length), type: ProgressType.Linear })
        .color($r('app.color.success')).backgroundColor($r('app.color.soft_surface')).style({ strokeWidth: 3 })
        .padding({ left: 26, right: 26 }).constraintSize({ maxWidth: this.splitStudy() ? 1200 : '100%' })
      if (this.session.mode === 'quick') {
        Text(`3 分钟速学 · 还有 ${Math.floor(this.quickRemaining / 60)}:${(this.quickRemaining % 60).toString().padStart(2, '0')}`)
          .fontSize(13).fontColor($r('app.color.text_secondary')).margin({ top: 10 })
      }
      if (this.splitStudy()) {
        this.StudyColumns()
      } else {
        Scroll() {
          Row() {
            Column({ space: 24 }) {
              this.StudyPrompt()
              this.StudyRecall()
            }.width('100%').padding({ left: 26, right: 26, top: this.viewportHeight < 480 ? 12 : 46, bottom: 24 })
              .constraintSize({ maxWidth: 640 })
          }.width('100%').justifyContent(FlexAlign.Center)
        }.width('100%').layoutWeight(1).scrollBar(BarState.Auto)
        this.StudyControls()
      }
    }.width('100%').height('100%').backgroundColor($r('app.color.background'))
      .focusable(true).defaultFocus(true).onKeyEvent((event: KeyEvent): boolean => { return this.handleStudyKey(event); })
  }

  @Builder
  Judgment(title: string, subtitle: string, result: ReviewResult) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 7 }) {
        Text(title).fontSize(17).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Text(subtitle).fontSize(10).fontColor($r('app.color.text_secondary'))
      }.padding({ top: 18, bottom: 18 }).width('100%')
    }.layoutWeight(1).borderRadius(18).backgroundColor(result === ReviewResult.KNOW ?
      $r('app.color.glow') : $r('app.color.surface')).enabled(!this.busy).onClick(() => { this.judge(result); })
  }

  @Builder
  SummaryPage() {
    Scroll() {
      Row() {
        Column({ space: 24 }) {
          if (this.undoAvailable) { PageAction({ busy: this.busy, label: `刚才的 ${this.lastJudgedWord} 点错了？撤销`, action: () => { this.undoJudgment(); }, primary: false }) }
          Text('✦').fontSize(60).fontColor($r('app.color.success')).margin({ top: 40 })
          Text(this.usesLargeWordList() ? '这一轮完成了，休息一下吧。' : '这一轮完成了，可以安心收起手机。').fontSize(27).fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary')).textAlign(TextAlign.Center)
          Text(`学习新词 ${this.completedCount('new')} 个 · 复习 ${this.completedCount('review')} 次\n每次判断，都在安排下一次更好的相遇。`)
            .fontSize(15).lineHeight(25).textAlign(TextAlign.Center).fontColor($r('app.color.text_secondary'))
          Column({ space: 14 }) {
            Text('再看一眼，今天遇见的词').fontSize(15).fontColor($r('app.color.text_secondary')).width('100%')
            ForEach(this.session.items.slice(Math.max(0, this.session.index - 3), this.session.index), (item: StudyItem) => {
              Row({ space: 12 }) {
                Text(item.word.word).fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).layoutWeight(1)
                Text(item.word.meaning).fontSize(13).fontColor($r('app.color.text_secondary')).maxLines(2).width('50%')
              }.width('100%')
            }, (item: StudyItem) => `${item.word.id}`)
          }.padding(24).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
          PageAction({ busy: this.busy, label: '回到首页', action: () => { this.leaveSummary(); }, primary: true })
          if (this.recommendation.mode) {
            Text(this.recommendation.reason).fontSize(14).lineHeight(24).fontColor($r('app.color.text_secondary'))
            PageAction({ busy: this.busy, label: `可选 · ${this.recommendation.title}`, action: () => { this.openRecommendedPractice(); }, primary: false })
          } else {
            PageAction({ busy: this.busy, label: '可选 · 读一篇短文', action: () => { this.pathStack.pushPathByName('Articles', ''); }, primary: false })
          }
        }.padding(26).width('100%').constraintSize({ maxWidth: 620 })
      }.width('100%').justifyContent(FlexAlign.Center)
    }.width('100%').height('100%').scrollBar(BarState.Off).backgroundColor($r('app.color.background'))
      .contentStartOffset(this.windowState.titleButtonInset > 0 ? INTEGRATED_TITLE_HEIGHT : 0)
  }

  @Builder
  WordSearchField() {
    TextInput({ text: this.searchText, placeholder: '输入英文单词或中文释义' })
      .height(this.useWorkspace() ? 44 : 52).fontSize(16).enterKeyType(EnterKeyType.Search)
      .backgroundColor($r('app.color.surface')).fontColor($r('app.color.text_primary')).borderRadius(18)
      .onChange((value: string) => { this.scheduleSearch(value); })
      .onSubmit(() => { this.search(); })
  }

  @Builder
  WordListHeader() {
    Column({ space: 10 }) {
      if (!this.useWorkspace()) { this.WordSearchField() }
      if (this.listBookId.startsWith('custom')) {
        Row({ space: 8 }) {
          TextInput({ text: this.renameText, placeholder: '自定义词书名称' }).height(44).layoutWeight(1)
            .backgroundColor($r('app.color.surface')).fontColor($r('app.color.text_primary'))
            .onChange((value: string) => { this.renameText = value; })
          Button('改名').height(44).backgroundColor($r('app.color.brand_ink')).fontColor($r('app.color.inverse_text'))
            .enabled(!this.busy).onClick(() => { this.renameBook(); })
        }.width('100%')
      }
      if (this.listBookId) {
        Row({ space: 8 }) {
          ChoiceChip({ label: '导出 JSON', selected: false, action: () => { this.exportBook('json'); } })
          ChoiceChip({ label: '导出 CSV', selected: false, action: () => { this.exportBook('csv'); } })
          ChoiceChip({ label: '导出 TXT', selected: false, action: () => { this.exportBook('txt'); } })
        }.width('100%')
      }
      if (this.loadingWords) {
        Text('正在查找…').fontSize(14).fontColor($r('app.color.text_secondary')).padding(20)
      }
      if (!this.loadingWords) {
        Text(`${this.words.length} 个结果 · 右侧字母可快速跳转`).fontSize(13)
          .fontColor($r('app.color.text_secondary')).padding({ bottom: 12 }).width('100%')
      }
    }.width('100%')
  }

  @Builder
  WordListPage() {
    Row() {
      AlphabetWordList({ words: this.words, columns: this.wordListColumns(), loading: this.loadingWords,
        contentStartOffset: this.useWorkspace() ? 0 : 66, contentEndOffset: bottomContentOffset(this.getUIContext()),
        header: () => { this.WordListHeader(); },
        onOpenWord: (id: number) => { this.openWord(id, this.listBookId); } })
        .constraintSize({ maxWidth: this.usesLargeWordList() ? PAGE_MAX_WIDTH : 1040 })
        .onAreaChange((_old: Area, area: Area) => { this.wordListWidth = Number(area.width); })
    }.width('100%').height('100%').justifyContent(FlexAlign.Center)
      .padding({ left: 24, right: 16, top: this.useWorkspace() ? 66 : 0 }).backgroundColor($r('app.color.background'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  WordMeaningCard() {
    Column({ space: 18 }) {
      Text(this.currentWord.meaning).fontSize(22).fontColor($r('app.color.text_primary')).lineHeight(32).width('100%')
      WordKnowledgeCard({ enrichment: this.enrichment, autoExpand: this.currentProgress.consecutiveFailures >= 2,
        onOpenWord: (id: number) => { this.openRelatedWord(id); } })
      if (this.currentWord.example) {
        Divider().color($r('app.color.divider'))
        Text(this.currentWord.example).fontSize(18).fontColor($r('app.color.text_primary')).lineHeight(28).width('100%')
        Text(this.currentWord.translation).fontSize(15).fontColor($r('app.color.text_secondary')).lineHeight(25).width('100%')
      }
    }.padding(24).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  WordStrengthCard() {
    Column({ space: 14 }) {
      Row() {
        Text('记忆强度').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Text(`${this.strengthName(this.currentProgress.strength)} · ${this.currentProgress.strength}`)
          .fontSize(14).fontColor($r('app.color.success'))
      }.width('100%')
      Progress({ value: this.currentProgress.strength, total: 100, type: ProgressType.Linear })
        .color($r('app.color.success')).backgroundColor($r('app.color.soft_surface')).style({ strokeWidth: 7 })
      Text(this.currentProgress.reviewCount > 0 ? `下次见面：${new Date(this.currentProgress.nextReviewAt).toLocaleString()}` :
        '还没有学习记录，下一次学习会开始安排复习。').fontSize(12).lineHeight(21).fontColor($r('app.color.text_secondary')).width('100%')
    }.padding(24).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  WordHistoryCard() {
    Column({ space: 14 }) {
      Text('最近 5 次回忆').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
      ForEach(this.history, (record: ReviewRecord) => {
        Row() {
          Text(new Date(record.reviewAt).toLocaleDateString()).fontSize(13).fontColor($r('app.color.text_secondary')).layoutWeight(1)
          Text(this.resultName(record.result)).fontSize(14).fontColor($r('app.color.text_primary'))
          Text(`${(record.responseMs / 1000).toFixed(1)} 秒`).fontSize(12).fontColor($r('app.color.text_secondary')).margin({ left: 10 })
        }.width('100%')
      }, (record: ReviewRecord) => `${record.id}`)
      Text(this.history.length === 0 ? '还没有记录，从第一次回忆开始。' :
        this.history.filter((record: ReviewRecord) => record.result === 0).length >= 2 ?
          '最近几次不太稳定。试着把它放进例句里，下次再见一次。' : '回忆正在累积。先想意思，再看释义，会记得更牢。')
        .fontSize(13).lineHeight(23).fontColor($r('app.color.text_secondary')).width('100%')
    }.padding(24).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  WordHeading() {
    Row() {
      Text(this.currentWord.word).fontSize(this.isWide() ? 46 : 35).fontFamily('serif').fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(2)
        .gesture(LongPressGesture().onAction(() => { this.copyWord(); }))
      Button('♪').height(48).width(48).fontSize(23).backgroundColor($r('app.color.surface'))
        .fontColor($r('app.color.text_primary')).accessibilityText('播放发音').onClick(() => { this.pronounce(this.currentWord.word); })
    }.width('100%')
    Text(this.currentWord.phonetic).fontSize(16).fontColor($r('app.color.text_secondary')).width('100%')
    if (this.pronunciationMessage) {
      Text(this.pronunciationMessage).fontSize(13).lineHeight(22)
        .fontColor($r('app.color.text_secondary')).width('100%')
    }
  }

  @Builder
  MeaningAndActions() {
    this.WordMeaningCard()
    Row({ space: 10 }) {
      ChoiceChip({ label: this.currentProgress.favorite ? '★ 已收藏' : '☆ 收藏', selected: this.currentProgress.favorite, action: () => { this.toggleFavorite(); } })
      ChoiceChip({ label: this.currentProgress.isNewWord ? '已加入生词本' : '+ 生词本', selected: this.currentProgress.isNewWord, action: () => { this.toggleNewWord(); } })
      ChoiceChip({ label: '沉淀到知萤', selected: false, action: () => { this.shareCurrentWordToLexiNote(); } })
    }.width('100%')
  }

  @Builder
  DetailPractice() {
    WordExperiencePanel({ wordId: this.currentWord.id, onSource: (id: number, key: string) => { this.openReading(id, key); } })
  }

  @Builder
  DetailRecording() {
    ReadAlongPanel({ word: this.currentWord.word, visible: this.detailVisible })
    if (this.detailBookId.startsWith('custom')) {
      PageAction({ busy: this.busy, label: '编辑这个单词', action: () => { this.editWord(this.currentWord); }, primary: false })
    }
  }

  @Builder
  WordDetailPage() {
    Column() {
      Scroll() {
        Column({ space: 22 }) {
          if (this.usesLargeWordList()) {
            // Keep recording and note editors mounted when a free window crosses the breakpoint.
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween, alignItems: ItemAlign.Start,
              space: { cross: LengthMetrics.vp(22) } }) {
              Column({ space: 22 }) {
                this.WordHeading()
                this.MeaningAndActions()
                this.DetailRecording()
              }.width(this.isWide() ? 'calc(54% - 12vp)' : '100%').alignItems(HorizontalAlign.Start)
              Column({ space: 22 }) {
                this.WordStrengthCard()
                this.WordHistoryCard()
                this.DetailPractice()
              }.width(this.isWide() ? 'calc(46% - 12vp)' : '100%').alignItems(HorizontalAlign.Start)
            }.width('100%')
          } else {
            this.WordHeading()
            this.DetailPractice()
            this.DetailRecording()
            if (this.isWide()) {
              Row({ space: 24 }) {
                Column({ space: 22 }) {
                  this.MeaningAndActions()
                }.layoutWeight(1.15).alignItems(HorizontalAlign.Start)
                Column({ space: 22 }) {
                  this.WordStrengthCard()
                  this.WordHistoryCard()
                }.layoutWeight(1).alignItems(HorizontalAlign.Start)
              }.width('100%').alignItems(VerticalAlign.Top)
            } else {
              this.MeaningAndActions()
              this.WordStrengthCard()
              this.WordHistoryCard()
            }
          }
        }.padding(24).width('100%').constraintSize({ maxWidth: this.isWide() ? (this.useWorkspace() ? 1200 : 1040) : 680 })
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center).scrollBar(BarState.Off)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  RemindersPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 22 }) {
            PageHeading({ compact: this.compactMainPage(), title: '在你喜欢的时间，轻轻提醒。', subtitle: `当天新学单词不足 ${this.snapshot.settings.dailyNewTarget} 个时，在你指定的时间提醒。提醒默认关闭。` })
          Row({ space: 14 }) {
            TextInput({ text: this.reminderHour, placeholder: '21' }).type(InputType.Number).layoutWeight(1)
              .fontSize(28).height(70).textAlign(TextAlign.Center).backgroundColor($r('app.color.surface'))
              .fontColor($r('app.color.text_primary')).onChange((value: string) => { this.reminderHour = value; })
            Text(':').fontSize(28).fontColor($r('app.color.text_primary'))
            TextInput({ text: this.reminderMinute, placeholder: '00' }).type(InputType.Number).layoutWeight(1)
              .fontSize(28).height(70).textAlign(TextAlign.Center).backgroundColor($r('app.color.surface'))
              .fontColor($r('app.color.text_primary')).onChange((value: string) => { this.reminderMinute = value; })
          }.width('100%')
          PageAction({ busy: this.busy, label: '开启 / 更新每日提醒', action: () => { this.saveReminder(true); }, primary: true })
          PageAction({ busy: this.busy, label: '关闭学习提醒', action: () => { this.saveReminder(false); }, primary: false })
          if (this.reminderStatusText) {
            Text(this.reminderStatusText).fontSize(13).lineHeight(22).fontColor($r('app.color.text_secondary')).width('100%')
          }
          if (this.reminderFeedback) {
            Text(this.reminderFeedback).fontSize(14).lineHeight(24).fontColor($r('app.color.text_primary')).width('100%')
          }
          Text(`今天已新学 ${this.todayNewCount()} / ${this.snapshot.settings.dailyNewTarget} 个单词。\n达到目标后，今天不再提醒；明天继续。`)
            .fontSize(14).lineHeight(25).fontColor($r('app.color.text_secondary')).width('100%')
          }.padding(26).width('100%').constraintSize({ maxWidth: 620 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center)
    }.width('100%').height('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  ImportPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 18 }) {
            PageHeading({ compact: this.compactMainPage(), title: '把遇见的单词，留在这里。', subtitle: this.importProgress || '读取 DOCX、TXT、JSON 或 CSV，确认内容后再导入。' })
          PageAction({ busy: this.busy, label: '选择词库文件', action: () => { this.importFile(); }, primary: true })
          Text('也可以直接粘贴').fontSize(16).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary')).width('100%')
          TextInput({ text: this.importName, placeholder: '词书名称' }).height(48).backgroundColor($r('app.color.surface'))
            .fontColor($r('app.color.text_primary')).onChange((value: string) => { if (this.importName !== value && BookImportTask.cancel(this)) { this.busy = false; } this.importName = value; })
          TextArea({ text: this.importText, placeholder: 'word,phonetic,meaning,example,translation\nshine,/ʃaɪn/,v. 发光,Stars shine.,星星发光。' })
            .fontSize(14).height(230).backgroundColor($r('app.color.surface')).fontColor($r('app.color.text_primary'))
            .onChange((value: string) => { if (this.importText !== value && BookImportTask.cancel(this)) { this.busy = false; } this.importText = value; })
          PageAction({ busy: this.busy, label: '导入粘贴内容', action: () => { this.importPasted(); }, primary: false })
          Text('DOCX / TXT 支持一行一词、单词加中文释义，或五列表格。只有单词时，会匹配本地词典；没找到的可以在预览中补充。\nJSON / CSV 支持 word、meaning，以及 phonetic、example、translation。请导入有使用权的内容。')
            .fontSize(13).fontColor($r('app.color.text_secondary')).lineHeight(23).width('100%')
          }.padding(24).width('100%').constraintSize({ maxWidth: 680 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  ImportPreviewPage() {
    Row() {
      Column({ space: 14 }) {
        TextInput({ text: this.importName, placeholder: '词书名称' }).height(48)
          .backgroundColor($r('app.color.surface')).fontColor($r('app.color.text_primary'))
          .margin({ left: 24, right: 24 }).onChange((value: string) => { this.importName = value; })
        Text(`识别 ${this.pendingWords.length} 个词 · ${this.unresolvedCount()} 个需要补充释义`)
          .fontSize(14).fontColor($r('app.color.text_secondary')).width('100%').padding({ left: 24, right: 24 })
        List({ space: 9 }) {
          ForEach(this.previewWords(), (word: Word) => {
            ListItem() {
              Row() {
                Column({ space: 6 }) {
                  Text(word.word).fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
                  Text(word.meaning || '点开补充中文释义').fontSize(13).fontColor($r('app.color.text_secondary')).maxLines(2)
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Text('编辑 ›').fontSize(13).fontColor($r('app.color.text_secondary'))
              }.width('100%').padding(20).backgroundColor($r('app.color.surface')).borderRadius(18)
                .onClick(() => { this.editWord(word, this.pendingWords.indexOf(word)); })
            }
          }, (word: Word) => JSON.stringify(word))
          ListItem() {
            Text('点开词条可修改内容；有待补释义时优先显示这些词，最多显示 100 条。').fontSize(12)
              .fontColor($r('app.color.text_secondary')).lineHeight(22).padding(12)
          }
        }.layoutWeight(1).width('100%').padding({ left: 24, right: 24 }).scrollBar(BarState.Off)
        Column() { PageAction({ busy: this.busy, label: `导入 ${this.pendingWords.length} 个词`, action: () => { this.confirmImport(); }, primary: true }); }
          .width('100%').padding({ left: 24, right: 24, top: 8, bottom: 20 })
      }.padding({ top: 56 }).height('100%').width('100%').constraintSize({ maxWidth: 760 })
    }.width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor($r('app.color.background'))
  }

  @Builder
  EditWordPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 16 }) {
          Text('单词').fontSize(14).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ text: this.editHeadword, placeholder: '英文单词' }).height(52)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
            .onChange((value: string) => { this.editHeadword = value; })
          Text('中文释义').fontSize(14).fontColor($r('app.color.text_secondary')).width('100%')
          TextArea({ text: this.editMeaning, placeholder: '词性和含义' }).height(110)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
            .onChange((value: string) => { this.editMeaning = value; })
          Text('音标（可选）').fontSize(14).fontColor($r('app.color.text_secondary')).width('100%')
          TextInput({ text: this.editPhonetic, placeholder: '/.../' }).height(52)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
            .onChange((value: string) => { this.editPhonetic = value; })
          Text('例句与译文（可选）').fontSize(14).fontColor($r('app.color.text_secondary')).width('100%')
          TextArea({ text: this.editExample, placeholder: '英文例句' }).height(95)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
            .onChange((value: string) => { this.editExample = value; })
          TextArea({ text: this.editTranslation, placeholder: '例句译文' }).height(95)
            .fontColor($r('app.color.text_primary')).backgroundColor($r('app.color.surface'))
            .onChange((value: string) => { this.editTranslation = value; })
          PageAction({ busy: this.busy, label: '保存内容', action: () => { this.saveEditedWord(); }, primary: true })
          }.padding(24).width('100%').constraintSize({ maxWidth: 680 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  RestoreBackupPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 22 }) {
            PageHeading({ compact: this.compactMainPage(), title: '在这台设备，接着学。', subtitle: '确认以下备份后，将替换本机的学习数据。' })
            Column({ space: 12 }) {
              Text('备份时间：' + this.backupDate).fontSize(15).fontColor($r('app.color.text_secondary'))
              Text(`${this.backupLearned} 个已学单词 · ${this.backupBooks} 本自定义词书`).fontSize(21)
                .fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
              Text(`${this.backupRecords} 条回忆记录`).fontSize(15).fontColor($r('app.color.text_secondary'))
            }.width('100%').alignItems(HorizontalAlign.Start).padding(22)
              .backgroundColor($r('app.color.surface')).borderRadius(24)
            Text(`本机当前已学 ${this.snapshot.stats.totalLearned} 个单词。恢复会覆盖本机自定义词书、学习进度、收藏、生词本、统计和学习设置，不会合并。恢复前会自动保留本机安全副本；失败将还原。`)
              .fontSize(16).lineHeight(28).fontColor($r('app.color.text_primary')).width('100%')
            Text(this.pendingBackup && this.pendingBackup.version >= 5 ? '本备份还会替换文章、原句、阅读位置、逐词练习、原句回忆成绩和待补充词。' :
              this.pendingBackup && this.pendingBackup.version >= 4 ? '此旧版备份会替换文章、原句、阅读位置和逐词练习；原句目标需重新确认，回忆成绩清空，待补充词保留。' :
                '旧版备份保留本机文章、原句、阅读位置和待补充词；逐词练习与原句回忆成绩将清空。').fontSize(14).lineHeight(24).fontColor($r('app.color.text_secondary'))
            Text('提醒开关、提醒时间和通知授权保留本机设置，不从备份迁移。语音包需在这台设备上单独准备。')
              .fontSize(14).lineHeight(25).fontColor($r('app.color.text_secondary')).width('100%')
            if (this.restoreFeedback) {
              Text(this.restoreFeedback).fontSize(14).lineHeight(24).fontColor($r('app.color.text_secondary')).width('100%')
            }
            PageAction({ busy: this.busy, label: '先导出本机备份', action: () => { this.exportData(); }, primary: false })
            PageAction({ busy: this.busy, label: '确认覆盖并恢复', action: () => { this.confirmRestore(); }, primary: true })
            PageAction({ busy: this.busy, label: '取消', action: () => { this.leaveRoute('RestoreBackup'); }, primary: false })
          }.padding(26).width('100%').constraintSize({ maxWidth: 680 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56).contentEndOffset(24)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  PrivacyPage() {
    Column() {
      Scroll() {
        Row() {
          Column({ space: 24 }) {
          PageHeading({ compact: this.compactMainPage(), title: '你的记忆，留在你的设备。', subtitle: '本版本无需账号，学习和英语朗读均可离线使用。' })
          Text('单词、学习进度和回忆记录保存在应用本机数据库；目标、外观等偏好保存在本机数据库。应用不包含广告、行为追踪或云端 AI 请求。')
            .fontSize(16).lineHeight(29).fontColor($r('app.color.text_primary')).width('100%')
          Text('文件选择仅在你主动导入或导出时打开。提醒权限仅在主动开启提醒时申请。朗读通过华为 Core Speech Kit 使用设备上的离线音色；未安装时，由你主动下载语音包，下载需要联网。语音包准备完成后，英语单词和中文释义在本机离线合成。')
            .fontSize(16).lineHeight(29).fontColor($r('app.color.text_primary')).width('100%')
          Text('应用不会自动下载语音包，也不将学习内容上传到云端合成。语音资源由华为系统语音服务管理。')
            .fontSize(14).lineHeight(26).fontColor($r('app.color.text_secondary')).width('100%')
          Text('卸载应用可能删除本机记录。更换设备前，在「我的」导出学习数据，将 JSON 文件传到另一台设备，再选择「从备份恢复进度」。恢复前会展示备份信息，确认后覆盖该设备的学习数据；无需账号或云端同步。')
            .fontSize(14).lineHeight(26).fontColor($r('app.color.text_secondary')).width('100%')
          PageAction({ busy: this.busy, label: '导出我的学习数据', action: () => { this.exportData(); }, primary: false })
          PageAction({ busy: this.busy, label: '从备份恢复进度', action: () => { this.selectBackup(); }, primary: false })
          }.padding(26).width('100%').constraintSize({ maxWidth: 680 })
        }.width('100%').justifyContent(FlexAlign.Center)
      }.layoutWeight(1).width('100%').contentStartOffset(56)
        .align(this.isMedium() ? Alignment.Top : Alignment.Center)
    }.height('100%').width('100%').backgroundColor($r('app.color.background'))
  }

  @Builder
  LearningToolContent($$: LearningToolOptions) {
    if ($$.name === 'PracticeLibrary') {
      this.PracticeLibraryPage()
    } else if ($$.name === 'Sentences') {
      SentenceCollectionPage({ onWord: (id: number) => { this.openWord(id); },
        onSource: (id: number, key: string) => { this.openReading(id, key); },
        onRecall: (ids: string[]) => { this.openSentenceRecall(ids); } })
    } else if ($$.name === 'Mistakes') {
      MistakeBookPage({ visible: $$.embedded ? this.primaryVisible : this.mistakesVisible,
        onOpenWord: (id: number) => { this.openWord(id); }, onPractice: () => { this.beginStudy('mistake'); } })
    } else if ($$.name === 'Articles') {
      ArticleLibraryPage({ visible: $$.embedded ? this.primaryVisible : this.articlesVisible,
        onOpenArticle: (id: number) => { this.openReading(id); } })
    }
  }

  @Builder
  RouteBuilder(name: string) {
    NavDestination() {
      if (name === 'Learn') { this.LearnPage(); }
      else if (this.isLearningTool(name)) { this.LearningToolContent({ name: name, embedded: false }); }
      else if (name === 'SentenceRecall') { SentenceRecallPage({ sentenceIds: this.recallIds, visible: this.recallVisible,
        onSource: (id: number, key: string) => { this.openReading(id, key); },
        onDone: () => { this.pathStack.pop(); this.refreshExperience(); } }) }
      else if (name === 'TodayPlan') { this.TodayPlanPage(); }
      else if (name === 'Summary') { this.SummaryPage(); }
      else if (name === 'WordList') { this.WordListPage(); }
      else if (name === 'WordDetail') { this.WordDetailPage(); }
      else if (name === 'Reminders') { this.RemindersPage(); }
      else if (name === 'Import') { this.ImportPage(); }
      else if (name === 'ImportPreview') { this.ImportPreviewPage(); }
      else if (name === 'RestoreBackup') { this.RestoreBackupPage(); }
      else if (name === 'EditWord') { this.EditWordPage(); }
      else if (name === 'Spelling' || name === 'Dictation') { SpellingChallengePage({ preferredIds: this.preferredIds, initialMode: name === 'Dictation' ? 'dictation' : 'spelling' }) }
      else if (name === 'Cloze') { ClozeChallengePage({ preferredIds: this.preferredIds, onLearn: () => { this.pathStack.pop(); this.beginStudy('today'); }, onLearnedWords: () => { this.returnToLearnedWords(); } }) }
      else if (name === 'Article') { ArticlePage({ articleId: this.articleId, sourceKey: this.articleSourceKey,
        onOpenMemories: () => { this.pathStack.pushPathByName('Sentences', ''); } }) }
      else if (name === 'AudioFlow') { AudioFlowPage({ words: this.activityWords, onBack: () => { this.pathStack.pop(); } }) }
      else if (name === 'Night' || name === 'Desk') {
        QuietReviewPage({ words: this.activityWords, mode: name === 'Night' ? 'night' : 'desk',
          onBack: () => { this.pathStack.pop(); } })
      }
      else if (name === 'Constellation') { ConstellationPage({ onOpenWord: (id: number) => { this.openWord(id); } }) }
      else if (name === 'SharedWords') {
        SharedWordsPage({ text: this.sharedText, onDone: () => { this.pathStack.pop(); this.refresh(); },
          onImport: (text: string) => { this.importText = text; this.importName = '分享收词'; this.pathStack.pushPathByName('Import', ''); } })
      }
      else if (name === 'MeaningChallenge') {
        MeaningChallengePage({ preferredIds: this.preferredIds,
          onLearn: () => { this.pathStack.pop(); this.beginStudy('today'); },
          onLearnedWords: () => { this.returnToLearnedWords(); }
        })
      }
      else if (name === 'LearnedWords') {
        LearnedWordsPage({
          visible: this.learnedVisible,
          onOpenWord: (id: number, bookId: string) => { this.openWord(id, bookId); },
          onChallenge: () => { this.pathStack.pushPathByName('MeaningChallenge', ''); }
        })
      }
      else { this.PrivacyPage(); }
    }.hideTitleBar(name === 'Learn' || name === 'Summary').hideBackButton(true)
      .title({ builder: () => { this.RouteTitleBar(name); }, height: 56 }, {
        barStyle: BarStyle.STACK,
        scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR }
      })
      .backgroundColor($r('app.color.background'))
      .systemTransition(this.routeTransition(name))
      .onShown(() => {
        if (name === 'SentenceRecall') { this.recallVisible = true; }
        if (name === 'Summary' || name === 'PracticeLibrary') { this.refreshExperience(); }
        if (name === 'WordDetail') { this.detailVisible = true; }
        if (name === 'Mistakes') { this.mistakesVisible = true; }
        if (name === 'Articles') { this.articlesVisible = true; }
        if (name === 'LearnedWords') { this.learnedVisible = true; }
        if (name === 'Reminders') { this.refreshReminderStatus(); }
        if (name === 'TodayPlan') { this.refresh().catch(() => {}); }
      })
      .onHidden(() => {
        if ((name === 'Import' || name === 'EditWord') && !this.pathStack.getAllPathName().includes(name) && BookImportTask.cancel(this)) {
          this.busy = false;
        }
        if (name === 'SentenceRecall') { this.recallVisible = false; }
        if (['MeaningChallenge', 'Spelling', 'Dictation', 'Cloze', 'Article', 'SentenceRecall', 'Sentences'].indexOf(name) >= 0) { this.refreshExperience(); }
        if (name === 'WordDetail') { this.detailVisible = false; }
        if (name === 'Mistakes') { this.mistakesVisible = false; }
        if (name === 'Articles') { this.articlesVisible = false; }
        if (name === 'LearnedWords') { this.learnedVisible = false; }
        if (name === 'Learn' && this.pathStack.getAllPathName().slice(-1)[0] !== 'Summary') { this.invalidateUndo(); }
        if (name === 'Learn' || name === 'WordDetail') { this.pronunciation.cancel(); }
      })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .onBackPressed(() => {
        if ((name === 'Import' || name === 'EditWord') && BookImportTask.cancel(this)) { this.busy = false; }
        if (this.restoring) { return true; }
        if (name === 'Learn') { this.leaveStudy(); return true; }
        if (name === 'Summary') { this.leaveSummary(); return true; }
        if (name === 'WordDetail') { this.leaveRoute(name); return true; }
        return false;
      })
  }

  private updateTitleCollapse(index: number): void {
    let collapsed = this.tabScrollers[index].currentOffset().yOffset > 100;
    try {
      const utils = this.getUIContext().getComponentUtils();
      const heading = utils.getRectangleById(`tab-heading-${index}`);
      const title = utils.getRectangleById(`tab-title-${index}`);
      if (heading.size.height > 0 && title.size.height > 0) {
        // Both rectangles use window pixel coordinates; no vp/px mixing.
        collapsed = heading.windowOffset.y + heading.size.height <= title.windowOffset.y + title.size.height;
      }
    } catch {}
    if (this.titleCollapsed[index] !== collapsed) {
      const states = this.titleCollapsed.slice(); states[index] = collapsed; this.titleCollapsed = states;
    }
  }

  @Builder
  WorkspaceTitle(index: number) {
    Row({ space: 14 }) {
      if (this.workspaceTool && this.tab === index) {
        Text(this.workspaceTool === 'Articles' ? '文章阅读' : this.routeTitle(this.workspaceTool)).fontSize(25)
          .fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).maxLines(1).layoutWeight(1)
      } else {
        Column({ space: 4 }) {
          Text(['今日学习', '我的词库', '学习统计', '我的设置'][index]).fontSize(25)
            .fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary')).maxLines(1)
          Text([this.snapshot.plan.date, '共 ' + this.snapshot.books.length + ' 本词书',
            '本周新掌握 ' + this.snapshot.stats.weekMastered + ' 词', '学习偏好与数据管理'][index])
            .fontSize(13).fontColor($r('app.color.text_secondary')).maxLines(1)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }
      Row() {
        Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(19).fontColor([$r('app.color.text_secondary')])
        }.width(44).height(44).padding(0).accessibilityText('搜索词典')
          .onClick(() => { this.workspaceAction('Search'); })
        TextInput({ text: this.workspaceQuery, placeholder: '查单词或中文释义' })
          .fontSize(15).layoutWeight(1).height(44).backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 12 }).fontColor($r('app.color.text_primary'))
          .placeholderColor($r('app.color.text_secondary')).enterKeyType(EnterKeyType.Search)
          .onChange((value: string) => { this.workspaceQuery = value; })
          .onSubmit(() => { this.workspaceAction('Search'); })
      }.width(this.workspaceSearchWidth(index)).height(44)
        .backgroundColor($r('app.color.surface')).borderRadius(22)
      if (!this.workspaceTool || this.tab !== index) {
        Button(['3 分钟速学', '＋ 导入词书', '导出学习数据', '切换深浅色'][index])
          .height(44).fontSize(15).backgroundColor($r('app.color.brand_ink')).fontColor($r('app.color.inverse_text'))
          .enabled(!this.busy).hoverEffect(HoverEffect.Highlight).onClick(() => { this.titleAction(index); })
      }
    }.width('100%').height('100%').padding({ left: this.mainTitlePadding(), right: this.titleRightPadding(this.mainTitlePadding()) })
  }

  @Builder
  PrimaryTitleBar(index: number) {
    Row({ space: 12 }) {
      Text(this.titleCollapsed[index] ? ['今日学习', '词库', '学习统计', '我的设置'][index] : 'LexiGlow')
        .fontSize(this.titleCollapsed[index] ? 18 : 24).fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary')).layoutWeight(1).maxLines(1)
      Button({ type: ButtonType.Circle, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        if (index === 0) {
          SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(22).fontColor([$r('app.color.brand_ink')])
        } else {
          Text(index === 1 ? '+' : index === 2 ? '↗' : '◐')
            .fontSize(24).fontColor($r('app.color.brand_ink'))
        }
      }.width(40).height(40).padding(0).systemMaterial(this.immersiveSupported ? this.titleButtonMaterial : undefined)
        .accessibilityText(index === 1 ? '导入自定义词书' :
          index === 2 ? '导出学习数据' :
            index === 3 ? '切换深浅色' : '搜索单词')
        .onClick(() => { this.titleAction(index); })
    }.width('100%').height('100%').padding({ left: this.mainTitlePadding(), right: this.titleRightPadding(this.mainTitlePadding()) })
      .expandSafeArea([SafeAreaType.SYSTEM])
      .id(`tab-title-${index}`)
  }

  routeTitle(name: string): string {
    if (name === 'TodayPlan') { return '今日学习计划'; }
    if (name === 'WordList') { return this.listTitle; }
    if (name === 'WordDetail') { return '单词详情'; }
    if (name === 'Reminders') { return '学习提醒'; }
    if (name === 'Import') { return '导入自定义词书'; }
    if (name === 'ImportPreview') { return '确认导入内容'; }
    if (name === 'RestoreBackup') { return '恢复学习进度'; }
    if (name === 'EditWord') { return this.editIndex >= 0 ? '补充 / 修改导入单词' : '编辑自定义词条'; }
    if (name === 'MeaningChallenge') { return '中文释义挑战'; }
    if (name === 'LearnedWords') { return '已学单词'; }
    if (name === 'Spelling') { return '拼写速记'; }
    if (name === 'Dictation') { return '听音写词'; }
    if (name === 'Cloze') { return '语境填空'; }
    if (name === 'Mistakes') { return '错题本'; }
    if (name === 'PracticeLibrary') { return '专项练习'; }
    if (name === 'Sentences') { return '我的原句'; }
    if (name === 'SentenceRecall') { return '原句回忆'; }
    if (name === 'Articles') { return '阅读'; }
    if (name === 'Article') { return '阅读文章'; }
    if (name === 'AudioFlow') { return '听词磨耳朵'; }
    if (name === 'Night') { return '晚间复盘'; }
    if (name === 'Desk') { return '书桌伴读'; }
    if (name === 'Constellation') { return '词汇星图'; }
    if (name === 'SharedWords') { return '收词预览'; }
    return '数据与隐私';
  }

  @Builder
  RouteTitleBar(name: string) {
    if (name === 'WordList' && this.useWorkspace()) {
      Row() {
        Column() {
          this.BackHeader({ title: this.listTitle, action: () => { this.leaveRoute(name); } })
        }.layoutWeight(1)
        Column() { this.WordSearchField() }.width('46%').constraintSize({ maxWidth: 520 })
      }.width('100%').height('100%').padding({ right: this.titleRightPadding(24) })
    } else {
      Row() {
        this.BackHeader({ title: this.routeTitle(name), action: () => { this.leaveRoute(name); } })
      }.width('100%').height('100%').padding({ right: this.windowState.titleButtonInset })
    }
  }

  private leaveRoute(name: string): void {
    if ((name === 'Import' || name === 'EditWord') && BookImportTask.cancel(this)) { this.busy = false; }
    if (this.restoring) { return; }
    if (name === 'RestoreBackup') { this.pendingBackup = undefined; }
    this.pathStack.pop();
    if (name === 'WordDetail') {
      if (this.studyWordBeforeDetail && this.studyProgressBeforeDetail && this.studyEnrichmentBeforeDetail) {
        this.currentWord = this.studyWordBeforeDetail;
        this.currentProgress = this.studyProgressBeforeDetail;
        this.enrichment = this.studyEnrichmentBeforeDetail;
        this.studyWordBeforeDetail = undefined;
        this.studyProgressBeforeDetail = undefined;
        this.studyEnrichmentBeforeDetail = undefined;
        const id = this.currentWord.id;
        this.service.getProgress(id).then((progress: WordProgress) => {
          if (this.currentWord.id === id) { this.currentProgress = progress; }
        }).catch(() => {});
        if (this.session.mode === 'quick') { this.startQuickTimer(); }
      }
    }
  }

  private returnToLearnedWords(): void {
    if (this.pathStack.getAllPathName().indexOf('LearnedWords') >= 0) {
      this.pathStack.popToName('LearnedWords');
    } else {
      this.pathStack.replacePathByName('LearnedWords', '');
    }
  }

  @Builder
  PrimaryTabScroll(index: number) {
    Scroll(this.tabScrollers[index]) {
      Column() {
        if (index === 0) {
          if (this.useWorkspace()) {
            WorkspaceHome({ snapshot: this.snapshot, contentWidth: this.mainContentWidth(), busy: this.busy,
              bookName: this.activeBookName(), actionLabel: this.todayActionLabel(), reading: this.readingPick,
              recommendation: this.recommendation, recallCount: this.recallDueIds.length, experienceError: this.experienceError,
              onAction: (action: string) => { this.workspaceAction(action); } })
          } else { this.Home(); }
        }
        else if (index === 1) {
          BooksPage({ snapshot: this.snapshot, busy: this.busy, compact: this.compactMainPage(),
            workspace: this.useWorkspace(), twoColumns: this.useHomeColumns(), bookWidth: this.cardGridWidth(12, this.useWorkspace() ? 280 : 320, 3),
            searchWidth: this.cardGridWidth(12, 300, 2),
            onOpen: (route: string) => { this.openPrimaryRoute(route); },
            onSelectBook: (id: string) => { this.setBook(id); },
            onOpenList: (title: string, id: string, filter: string) => { this.openList(title, id, filter); } })
        } else if (index === 2) {
          StatisticsPage({ snapshot: this.snapshot, busy: this.busy, compact: this.compactMainPage(),
            workspace: this.useWorkspace(), twoColumns: this.useDashboardColumns(),
            onOpen: (route: string) => { this.openPrimaryRoute(route); } })
        } else {
          ProfilePage({ settings: this.snapshot.settings, busy: this.busy, compact: this.compactMainPage(),
            workspace: this.useWorkspace(), twoColumns: this.useDashboardColumns(),
            onOpen: (route: string) => { this.pathStack.pushPathByName(route, ''); },
            onTarget: (target: number) => { this.saveTarget(target); },
            onTheme: (theme: string) => { this.changeTheme(theme); },
            onPronounce: (value: boolean) => { this.changeAutoPronounce(value); },
            onSpelling: (value: boolean) => {
              const settings = this.copySettings(); settings.spellingRecall = value; this.saveSettings(settings);
            },
            onHaptics: (value: boolean) => {
              const settings = this.copySettings(); settings.hapticsEnabled = value; this.saveSettings(settings);
            },
            onExport: () => { this.exportData(); }, onRestore: () => { this.selectBackup(); } })
        }
      }
        .padding({ left: this.mainPagePadding(), right: this.mainPagePadding(),
          top: this.useWorkspace() ? 12 : this.compactMainPage() ? 16 : 24, bottom: this.useWorkspace() || this.isWide() ? 32 : 116 }).width('100%')
        .constraintSize({ maxWidth: primaryPageMaxWidth(index) })
        .opacity(this.tabEntryOpacity[index])
        .translate({ x: this.tabEntryOffsetX[index], y: this.tabEntryOffsetY[index] })
    }.width('100%').height('100%').contentStartOffset(this.primaryTitleHeight())
      .visibility(this.workspaceTool && this.tab === index ? Visibility.None : Visibility.Visible)
      .contentEndOffset(bottomContentOffset(this.getUIContext()))
      .align(this.isMedium() ? Alignment.Top : Alignment.Center)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .scrollBar(this.useWorkspace() ? BarState.Auto : BarState.Off)
      .onDidScroll((_x: number, _y: number, _state: ScrollState) => { if (!this.useWorkspace()) { this.updateTitleCollapse(index); } })
  }

  @Builder
  PrimaryTabContent(index: number) {
    Navigation() {
      this.PrimaryTabScroll(index)
      if (this.workspaceTool && this.tab === index) {
        Column() {
          this.LearningToolContent({ name: this.workspaceTool, embedded: true })
        }.width('100%').height('100%')
          .padding({ top: this.primaryTitleHeight() - 56, bottom: this.useWorkspace() ? 0 : 76 })
      }
    }.mode(NavigationMode.Stack).hideBackButton(true).hideToolBar(true)
      .title({ builder: () => {
        if (this.useWorkspace()) { this.WorkspaceTitle(index); }
        else if (this.workspaceTool && this.tab === index) {
          this.BackHeader({ title: this.routeTitle(this.workspaceTool), action: () => { this.closeWorkspaceTool(); } })
        } else { this.PrimaryTitleBar(index); }
      }, height: this.primaryTitleHeight() }, {
        barStyle: BarStyle.STACK,
        scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR }
      })
      .width('100%').height('100%').backgroundColor($r('app.color.background'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Stack() {
      if (this.error) {
        Column({ space: 22 }) {
          Text('词萤').fontSize(34).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
          Text(this.error).fontSize(16).lineHeight(26).fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center)
          PageAction({ busy: this.busy, label: '重试', action: () => { this.initialize(); }, primary: true })
        }.padding(36).width('100%').constraintSize({ maxWidth: 520 })
      } else if (!this.ready) {
        Column({ space: 18 }) {
          Image($r('app.media.ciying_icon')).width(88).height(88).borderRadius(20)
          Text('让单词一点一点亮起来').fontSize(18).fontColor($r('app.color.text_primary'))
          LoadingProgress().width(28).height(28).color($r('app.color.success'))
        }.transition(this.loadingExitTransition())
      } else {
        Navigation(this.pathStack) {
          if (!this.snapshot.settings.onboarded) { this.Welcome(); }
          else {
            Row() {
              if (this.useWorkspace()) {
                PrimaryNavigation({ selectedIndex: this.tab, selectedTool: this.workspaceTool, titleHeight: this.primaryTitleHeight(),
                  railWidth: primaryNavigationRailWidth(this.viewportWidth, deviceInfo.deviceType),
                  bookName: this.viewportHeight >= 640 ? this.activeBookName() : '', streak: this.snapshot.stats.streak,
                  reduceMotion: this.reduceMotion,
                  onSelect: (index: number) => {
                    this.switchWorkspaceTab(index);
                  },
                  onOpen: (action: string) => { this.workspaceAction(action); } })
                  .onVisibleAreaChange([0], (visible: boolean) => { this.windowState.setWorkspaceVisible(visible); })
                  .onDisAppear(() => { this.windowState.setWorkspaceVisible(false); })
              }
              ImmersiveDock({
                selectedIndex: this.tab,
                availableWidth: this.viewportWidth,
                tabsController: this.primaryTabsController,
                onWillSelect: (from: number, to: number) => { this.preparePrimaryTabEntry(from, to); },
                onSelect: (index: number) => { this.selectTab(index); },
                homeContent: () => { this.PrimaryTabContent(0); },
                booksContent: () => { this.PrimaryTabContent(1); },
                statisticsContent: () => { this.PrimaryTabContent(2); },
                profileContent: () => { this.PrimaryTabContent(3); }
              }).layoutWeight(1).height('100%')
            }.width('100%').height('100%')
          }
        }.mode(NavigationMode.Stack).hideTitleBar(true)
          .onNavBarStateChange((visible: boolean) => { this.primaryVisible = visible; })
          .hideBackButton(true).hideToolBar(true).navDestination(this.RouteBuilder)
          .configuration(this.api2601Supported ? { recyclePagesOnLowMemory: true } : {})
          .width('100%').height('100%').backgroundColor($r('app.color.background'))
          .transition(this.stageEntryTransition())
          .onAppear(() => {
            this.dispatchInitialRoute();
            if (this.pathStack.size() === 0) { this.preloadCommonRoutes(); }
          })
      }
    }.width('100%').height('100%').background($r('app.color.background'))
      .onAreaChange((_old: Area, area: Area) => {
        this.viewportWidth = Number(area.width);
        this.viewportHeight = Number(area.height);
      })
  }
}
