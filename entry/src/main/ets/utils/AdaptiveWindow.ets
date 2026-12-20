import { ConfigurationConstant } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { AppStorageV2, KeyboardAvoidMode, window } from '@kit.ArkUI';

export const INTEGRATED_TITLE_HEIGHT: number = 64;
export const WORKSPACE_TITLE_HEIGHT: number = 84;

/** Insets belong to the current ability window, never to the physical display. */
@ObservedV2
export class AdaptiveWindowState {
  @Trace titleButtonInset: number = 0;
  @Trace topInset: number = 0;
  @Trace bottomInset: number = 0;
  @Trace keepSystemTop: boolean = deviceInfo.deviceType === '2in1' || deviceInfo.deviceType === 'tablet';
  @Trace isFloating: boolean = false;

  // Native window buttons follow the visible toolbar, including after a resize or a route change.
  private workspaceVisible: boolean = false;
  onTitleHeightChange?: (height: number) => void;

  decorHeight(): number {
    return this.workspaceVisible ? WORKSPACE_TITLE_HEIGHT : INTEGRATED_TITLE_HEIGHT;
  }

  setWorkspaceVisible(visible: boolean): void {
    if (this.workspaceVisible === visible) { return; }
    this.workspaceVisible = visible;
    this.onTitleHeightChange?.(this.decorHeight());
  }
}

export function adaptiveWindowState(): AdaptiveWindowState {
  return AppStorageV2.connect(AdaptiveWindowState, () => new AdaptiveWindowState())!;
}

export class AdaptiveWindowController {
  private mainWindow: window.Window;
  private state: AdaptiveWindowState = adaptiveWindowState();
  private listening: boolean = false;
  private windowStatusListening: boolean = false;
  private titleTheme: ConfigurationConstant.ColorMode | undefined = undefined;
  private originalDecorHeight: number = 0;
  private originalButtons: window.DecorButtonStyle | undefined = undefined;
  private readonly titleRectListener: (rect: window.TitleButtonRect) => void = (rect: window.TitleButtonRect): void => {
    // Unlike AvoidArea, TitleButtonRect already uses vp, including the right margin.
    if (this.originalButtons) {
      this.state.titleButtonInset = rect.width > 0 ? Math.max(0, rect.width + rect.right) : 0;
    }
  };
  private readonly avoidListener: (options: window.AvoidAreaOptions) => void =
    (_options: window.AvoidAreaOptions): void => { this.refreshInsets(); };
  private readonly sizeListener: (size: window.Size) => void =
    (_size: window.Size): void => { this.refreshInsets(); };
  private readonly windowStatusListener: (status: window.WindowStatusType) => void =
    (status: window.WindowStatusType): void => {
      this.state.isFloating = status === window.WindowStatusType.FLOATING;
      if (deviceInfo.deviceType === 'tablet' && !this.originalButtons &&
        (this.state.isFloating || status === window.WindowStatusType.MAXIMIZE)) {
        this.integrateTitle();
      }
    };

  constructor(mainWindow: window.Window) {
    this.mainWindow = mainWindow;
  }

  private integrateTitle(): void {
    if (!this.state.keepSystemTop || !canIUse('SystemCapability.Window.SessionManager') || this.originalButtons) {
      return;
    }
    try {
      // Only take ownership of a visible system strip. Keep the native drag region and all three buttons.
      if (!this.mainWindow.getWindowDecorVisible()) { return; }
      this.originalDecorHeight = this.mainWindow.getWindowDecorHeight();
      this.originalButtons = this.mainWindow.getDecorButtonStyle();
      this.mainWindow.on('windowTitleButtonRectChange', this.titleRectListener);
      this.mainWindow.setWindowDecorHeight(this.state.decorHeight());
      this.state.onTitleHeightChange = (height: number): void => {
        try { this.mainWindow.setWindowDecorHeight(height); } catch { this.restoreTitle(); }
      };
      this.mainWindow.setWindowDecorVisible(false);
      this.titleRectListener(this.mainWindow.getTitleButtonRect());
      this.syncTitleTheme(this.titleTheme);
    } catch {
      this.restoreTitle();
    }
  }

  syncTitleTheme(colorMode: ConfigurationConstant.ColorMode | undefined): void {
    this.titleTheme = colorMode;
    if (!this.originalButtons || colorMode === undefined) { return; }
    try {
      this.mainWindow.setDecorButtonStyle({ colorMode: colorMode });
    } catch { this.restoreTitle(); }
  }

  private restoreTitle(): void {
    const buttons = this.originalButtons;
    if (!buttons) { return; }
    this.originalButtons = undefined;
    this.state.onTitleHeightChange = undefined;
    this.state.titleButtonInset = 0;
    try { this.mainWindow.off('windowTitleButtonRectChange', this.titleRectListener); } catch {}
    try { this.mainWindow.setWindowDecorHeight(this.originalDecorHeight); } catch {}
    try { this.mainWindow.setDecorButtonStyle(buttons); } catch {}
    try { this.mainWindow.setWindowDecorVisible(true); } catch {}
  }

  start(): void {
    if (deviceInfo.deviceType === '2in1') { this.integrateTitle(); }
    try {
      this.mainWindow.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    } catch (error) { console.warn('词萤沿用系统键盘避让模式'); }
    this.refreshInsets();
    this.mainWindow.on('avoidAreaChange', this.avoidListener);
    this.mainWindow.on('windowSizeChange', this.sizeListener);
    this.listening = true;
    if (deviceInfo.deviceType === 'phone' || deviceInfo.deviceType === 'tablet') {
      try {
        this.windowStatusListener(this.mainWindow.getWindowStatus());
      } catch {}
      try {
        this.mainWindow.on('windowStatusDidChange', this.windowStatusListener);
        this.windowStatusListening = true;
      } catch {}
    }
  }

  private refreshInsets(): void {
    try {
      const uiContext = this.mainWindow.getUIContext();
      const system = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const cutout = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      const navigation = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      this.state.topInset = uiContext.px2vp(Math.max(system.topRect.height, cutout.topRect.height));
      this.state.bottomInset = uiContext.px2vp(Math.max(system.bottomRect.height,
        cutout.bottomRect.height, navigation.bottomRect.height));
    } catch {}
  }

  stop(): void {
    this.restoreTitle();
    if (!this.listening) { return; }
    try {
      this.mainWindow.off('avoidAreaChange', this.avoidListener);
      this.mainWindow.off('windowSizeChange', this.sizeListener);
    } catch {}
    if (this.windowStatusListening) {
      try {
        this.mainWindow.off('windowStatusDidChange', this.windowStatusListener);
      } catch {}
      this.windowStatusListening = false;
    }
    this.listening = false;
  }
}
