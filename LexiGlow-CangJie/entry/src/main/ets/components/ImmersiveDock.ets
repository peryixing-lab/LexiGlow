import { accessibility } from '@kit.AccessibilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { CommonModifier, uiMaterial } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { AdaptiveWindowState, adaptiveWindowState } from '../utils/AdaptiveWindow';
import { primaryNavigationRailWidth, usesWorkspace } from '../utils/ResponsiveLayout';

/** Native adaptive Tabs modifier so 26.0.1 sidebar attributes are skipped on 26.0.0. */
class AdaptiveTabsModifier implements AttributeModifier<TabsAttribute> {
  private readonly enabled: boolean;
  private readonly workspace: boolean;
  private readonly immersive: boolean;
  private readonly onSidebarChange: (sidebar: boolean) => void;

  constructor(enabled: boolean, workspace: boolean, immersive: boolean,
    onSidebarChange: (sidebar: boolean) => void) {
    this.enabled = enabled;
    this.workspace = workspace;
    this.immersive = immersive;
    this.onSidebarChange = onSidebarChange;
  }

  applyNormalAttribute(instance: TabsAttribute): void {
    if (!this.enabled) { return; }
    try {
      if (!deviceInfo.apiAvailable('26.0.1')) { return; }
      if (this.workspace) {
        instance.barStyle(TabBarStyle.BOTTOM);
        return;
      }
      instance
        .barStyle(TabBarStyle.SIDEBAR_ADAPTABLE)
        .barDisplayModeBreakpoint({
          sm: TabBarDisplayMode.BOTTOM_TABBAR,
          md: TabBarDisplayMode.BOTTOM_TABBAR,
          lg: TabBarDisplayMode.SIDEBAR
        })
        .onBarDisplayModeChange((mode: TabBarDisplayMode) => {
          this.onSidebarChange(mode === TabBarDisplayMode.SIDEBAR);
        })
        .sidebarPosition(BarPosition.Start)
        .sidebarDisplayStyle(TabsSidebarDisplayStyle.DISPLACE)
        .sidebarWidth(104)
        .minSidebarWidth(88)
        .maxSidebarWidth(116)
        .sidebarSelectedIconColor($r('app.color.brand_ink'))
        .sidebarUnselectedIconColor($r('app.color.text_secondary'))
        .sidebarSelectedTextColor($r('app.color.brand_ink'))
        .sidebarUnselectedTextColor($r('app.color.text_secondary'))
        .sidebarSelectedBoardColor($r('app.color.soft_surface'))
        .sidebarBackgroundColor(this.immersive ? Color.Transparent : $r('app.color.surface'))
        .sidebarBackgroundBlurStyle(this.immersive ? BlurStyle.COMPONENT_ULTRA_THIN : BlurStyle.NONE)
        .sidebarDivider(undefined);
    } catch {}
  }
}

/** Standard ArkUI floating tabs; the system maps the material to device capability. */
@ComponentV2
export struct ImmersiveDock {
  @Param selectedIndex: number = 0;
  @Event onWillSelect: (fromIndex: number, toIndex: number) => void = () => {};
  @Event onSelect: (index: number) => void = () => {};
  @BuilderParam homeContent: () => void = this.emptyContent;
  @BuilderParam booksContent: () => void = this.emptyContent;
  @BuilderParam statisticsContent: () => void = this.emptyContent;
  @BuilderParam profileContent: () => void = this.emptyContent;
  @Local immersiveSupported: boolean = false;
  @Local api2601Supported: boolean = false;
  @Local nativeSidebarActive: boolean = false;
  @Local reduceMotion: boolean = false;
  @Param availableWidth: number = 0;
  @Param tabsController: TabsController = new TabsController();
  @Local windowState: AdaptiveWindowState = adaptiveWindowState();
  private readonly nativeMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    interactive: true
  });
  private readonly dockMaterial: uiMaterial.ImmersiveMaterial = new uiMaterial.ImmersiveMaterial({
    style: uiMaterial.ImmersiveStyle.THIN,
    interactive: true
  });
  private readonly loweredPhoneBar: CommonModifier = new CommonModifier().offset({ y: 8 });
  private readonly loweredTabletBar: CommonModifier = new CommonModifier().offset({ y: 24 });
  private readonly defaultBar: CommonModifier = new CommonModifier().offset({ y: 0 });
  private animationReduceListening: boolean = false;
  private readonly animationReduceListener: (enabled: boolean) => void = (enabled: boolean): void => {
    this.reduceMotion = enabled;
  };

  aboutToAppear(): void {
    this.api2601Supported = this.detectApi2601();
    this.nativeSidebarActive = this.api2601Supported && this.useSidebar();
    try {
      this.immersiveSupported = uiMaterial.isImmersiveMaterialSupported();
    } catch {
      this.immersiveSupported = false;
    }
    try {
      this.reduceMotion = accessibility.isAnimationReduceEnabledSync();
    } catch {
      this.reduceMotion = false;
    }
    try {
      accessibility.onAnimationReduceStateChange(this.animationReduceListener);
      this.animationReduceListening = true;
    } catch {
      this.animationReduceListening = false;
    }
  }

  aboutToDisappear(): void {
    if (this.animationReduceListening) {
      try {
        accessibility.offAnimationReduceStateChange(this.animationReduceListener);
      } catch {}
      this.animationReduceListening = false;
    }
  }

  private detectApi2601(): boolean {
    try {
      return deviceInfo.apiAvailable('26.0.1');
    } catch {
      return false;
    }
  }

  private usesWorkspaceMode(): boolean {
    return usesWorkspace(this.availableWidth, deviceInfo.deviceType);
  }

  private animateTabChange(): boolean {
    // Container swap is immediate on all three ends so title bars and floating dock never shift.
    return false;
  }

  private useSidebar(): boolean {
    return !this.usesWorkspaceMode() && primaryNavigationRailWidth(this.availableWidth, deviceInfo.deviceType) > 0;
  }

  private useLegacySidebar(): boolean {
    return !this.api2601Supported && this.useSidebar();
  }

  private hideBottomDock(): boolean {
    return this.useSidebar() || (this.api2601Supported && !this.usesWorkspaceMode() && this.nativeSidebarActive) ||
      this.usesWorkspaceMode();
  }

  private hideBarHeight(): boolean {
    return this.usesWorkspaceMode() || this.useLegacySidebar();
  }

  private tabsModifier(): AdaptiveTabsModifier {
    return new AdaptiveTabsModifier(
      this.api2601Supported,
      this.usesWorkspaceMode(),
      this.immersiveSupported,
      (sidebar: boolean) => {
        this.nativeSidebarActive = sidebar;
      }
    );
  }

  private bottomDockMargin(): number {
    // Phone floating windows have no bottom system bar to absorb the fullscreen adjustment.
    return (deviceInfo.deviceType === 'phone' && !this.windowState.isFloating) ||
      (deviceInfo.deviceType === 'tablet' && this.windowState.isFloating) ? 4 : 8;
  }

  private dockBarModifier(): CommonModifier {
    // Move only the bottom bar; leave page measurements and system insets intact.
    if (this.hideBottomDock()) { return this.defaultBar; }
    if (deviceInfo.deviceType === 'phone') {
      return this.windowState.isFloating ? this.defaultBar : this.loweredPhoneBar;
    }
    if (deviceInfo.deviceType === 'tablet' && this.windowState.isFloating) { return this.loweredTabletBar; }
    return this.defaultBar;
  }

  private boundedIndex(): number {
    return Math.max(0, Math.min(3, Math.floor(this.selectedIndex)));
  }

  private tabStyle(icon: Resource, label: string): BottomTabBarStyle {
    return new BottomTabBarStyle(icon, label)
      .layoutMode(LayoutMode.VERTICAL)
      .iconStyle({
        selectedColor: $r('app.color.brand_ink'),
        unselectedColor: $r('app.color.text_secondary')
      })
      .labelStyle({
        selectedColor: $r('app.color.brand_ink'),
        unselectedColor: $r('app.color.text_secondary')
      });
  }

  @Builder
  private emptyContent() {
    Column().width('100%').height('100%')
  }

  @Builder
  private dockItem(icon: Resource, label: string, index: number) {
    Column({ space: 3 }) {
      Image(icon).width(22).height(22)
        .fillColor(index === this.boundedIndex() ? $r('app.color.brand_ink') : $r('app.color.text_secondary'))
      Text(label)
        .fontSize(10)
        .fontWeight(index === this.boundedIndex() ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(index === this.boundedIndex() ? $r('app.color.brand_ink') : $r('app.color.text_secondary'))
    }
    .width(60)
    .height(56)
    .justifyContent(FlexAlign.Center)
    .borderRadius(18)
    .backgroundColor(index === this.boundedIndex() ? $r('app.color.soft_surface') : Color.Transparent)
    .animation(this.reduceMotion ? undefined : { duration: 180, curve: Curve.Sharp })
    .focusable(true)
    .hoverEffect(HoverEffect.Highlight)
    .onKeyEvent((event: KeyEvent): boolean => {
      if (event.type === KeyType.Down && (event.keyCode === KeyCode.KEYCODE_ENTER ||
        event.keyCode === KeyCode.KEYCODE_SPACE || event.keyCode === KeyCode.KEYCODE_NUMPAD_ENTER)) {
        this.tabsController.changeIndex(index);
        return true;
      }
      return false;
    })
    .onClick(() => {
      this.tabsController.changeIndex(index);
    })
  }

  @Builder
  private sideDock() {
    Column() {
      Column({ space: 6 }) {
        this.dockItem($r('app.media.dock_home'), '首页', 0)
        this.dockItem($r('app.media.dock_books'), '词库', 1)
        this.dockItem($r('app.media.dock_statistics'), '统计', 2)
        this.dockItem($r('app.media.dock_profile'), '我的', 3)
      }
      .width(76)
      .padding({ top: 10, bottom: 10 })
      .borderRadius(26)
      .backgroundColor(this.immersiveSupported ? Color.Transparent : $r('app.color.surface'))
      .border(this.immersiveSupported ? { width: 0 } : { width: 1, color: $r('app.color.divider') })
      .systemMaterial(this.immersiveSupported ? this.dockMaterial : undefined)
    }
    .width(104)
    .height('100%')
    .padding({
      left: 12,
      top: (this.windowState.keepSystemTop ? 0 : this.windowState.topInset) + 12,
      bottom: this.windowState.bottomInset + 12
    })
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Row() {
      if (this.useLegacySidebar()) {
        this.sideDock()
      }
      Tabs({ barPosition: BarPosition.End, index: this.boundedIndex(), controller: this.tabsController,
        barModifier: this.dockBarModifier() }) {
        TabContent() {
          this.homeContent()
        }.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .tabBar(this.tabStyle($r('app.media.dock_home'), '首页'))
        TabContent() {
          this.booksContent()
        }.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .tabBar(this.tabStyle($r('app.media.dock_books'), '词库'))
        TabContent() {
          this.statisticsContent()
        }.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .tabBar(this.tabStyle($r('app.media.dock_statistics'), '统计'))
        TabContent() {
          this.profileContent()
        }.expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .tabBar(this.tabStyle($r('app.media.dock_profile'), '我的'))
      }
      // The viewport extends under the gesture area; scroll content supplies its own end inset.
      .height(LayoutPolicy.matchParent)
      .layoutWeight(1)
      .ignoreLayoutSafeArea([LayoutSafeAreaType.SYSTEM], this.windowState.keepSystemTop ?
        [LayoutSafeAreaEdge.BOTTOM] : [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM])
      .expandSafeArea([SafeAreaType.SYSTEM])
      .padding({ top: this.windowState.keepSystemTop ? 0 : this.windowState.topInset,
        bottom: this.hideBottomDock() ? 0 : this.windowState.bottomInset })
      // Leave floating width to the native capsule; 100% makes it touch both screen edges.
      .barHeight(this.hideBarHeight() ? 0 : 56)
      .barOverlap(!this.hideBottomDock()).vertical(false)
      .barMode(BarMode.Fixed).scrollable(false)
      .animationMode(AnimationMode.NO_ANIMATION)
      .animationDuration(0)
      .barFloatingStyle(this.hideBottomDock() ? undefined : {
        barBottomMargin: this.bottomDockMargin(),
        systemMaterial: this.immersiveSupported ? this.nativeMaterial : undefined,
        maskColor: Color.Transparent,
        maskHeight: 0
      })
      .attributeModifier(this.tabsModifier())
      .onContentWillChange((currentIndex: number, comingIndex: number): boolean => {
        if (comingIndex !== currentIndex) {
          this.onWillSelect(currentIndex, comingIndex);
        }
        return true;
      })
      .onChange((index: number) => {
        if (index !== this.boundedIndex()) {
          this.onSelect(index);
        }
      })
    }
    .width('100%').height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM])
  }
}
