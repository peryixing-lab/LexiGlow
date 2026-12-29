import { deviceInfo } from '@kit.BasicServicesKit';
import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { acceptPrivacyPolicy, privacyConsentState, PrivacyConsentState } from '../entryability/PrivacyGate';
import { POLICY_BLOCKS, POLICY_DATES, POLICY_SOURCES, POLICY_TITLE, PolicyBlock } from './PrivacyPolicyText';

@Entry
@ComponentV2
struct PrivacyConsent {
  @Local policyUpdated: boolean = false;
  @Local busy: boolean = false;
  @Local feedback: string = '';
  @Local reading: boolean = false;
  @Local dialogFailed: boolean = false;

  private readonly stackedTitle: boolean = deviceInfo.apiAvailable('26.0.1');
  private readonly headerInset: number = this.stackedTitle ? 82 : 18;
  private readonly privacyMaterial: uiMaterial.ImmersiveMaterial | undefined =
    uiMaterial.isImmersiveMaterialSupported() ? new uiMaterial.ImmersiveMaterial({
      style: uiMaterial.ImmersiveStyle.ULTRA_THICK,
      interactive: true,
      applyShadow: true,
      lightEffect: { color: Color.White }
    }) : undefined;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    this.policyUpdated = privacyConsentState(context) === PrivacyConsentState.PolicyUpdated;
  }

  private async showConsent(): Promise<void> {
    try {
      await this.getUIContext().getPromptAction().openCustomDialog({
        builder: (): void => { this.consentCard(); },
        alignment: DialogAlignment.Center,
        autoCancel: false,
        maskColor: '#66000000',
        systemMaterial: this.privacyMaterial,
        onWillDismiss: (action: DismissDialogAction): void => {
          if (action.reason === DismissReason.PRESS_BACK) { this.onBackPress(); }
        }
      });
    } catch {
      this.dialogFailed = true;
    }
  }

  private async choose(agree: boolean): Promise<void> {
    if (this.busy) { return; }
    this.busy = true;
    this.feedback = '';
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      if (agree) {
        await acceptPrivacyPolicy(context);
      } else {
        await context.terminateSelf();
      }
    } catch {
      this.busy = false;
      this.feedback = agree ? '未能保存选择，请重试。' : '退出失败，请重试。';
    }
  }

  onBackPress(): boolean {
    if (this.reading) {
      this.reading = false;
      return true;
    }
    this.choose(false);
    return true;
  }

  @Builder
  consentCard() {
    Scroll() {
      Column({ space: 16 }) {
        Image($r('app.media.ciying_icon')).width(52).height(52).borderRadius(13)
        Text(this.policyUpdated ? '我们更新了隐私政策' : '词萤隐私保护提示')
          .fontSize(21).fontWeight(FontWeight.Bold).fontColor($r('sys.color.font_primary'))
          .textAlign(TextAlign.Center)
        Text('词萤在本机保存学习进度和阅读记录。使用跟读功能时，应用会在你授权后录音，供你在本机回放。')
          .width('100%').fontSize(16).fontColor($r('sys.color.font_secondary'))
        Text(this.policyUpdated ? '请重新阅读《词萤隐私政策》，确认同意后继续使用。' :
          '请阅读以下政策，了解我们如何使用和保护你的信息。')
          .width('100%').fontSize(16).fontColor($r('sys.color.font_secondary'))
        Button('查看《词萤隐私政策》', { buttonStyle: ButtonStyleMode.TEXTUAL })
          .fontSize(16).enabled(!this.busy)
          .onClick((): void => { this.reading = true; })
        if (this.feedback) {
          Text(this.feedback).fontSize(14).fontColor($r('sys.color.font_primary'))
            .copyOption(CopyOptions.LocalDevice)
        }
        Row({ space: 12 }) {
          Button('不同意并退出', { buttonStyle: ButtonStyleMode.NORMAL })
            .fontSize(15).layoutWeight(1).height(46).enabled(!this.busy)
            .onClick((): void => { this.choose(false); })
          Button('同意并继续', { buttonStyle: ButtonStyleMode.EMPHASIZED })
            .fontSize(15).layoutWeight(1).height(46).enabled(!this.busy)
            .onClick((): void => { this.choose(true); })
        }.width('100%')
      }
      .width('100%').padding(22)
    }
    .width('100%').scrollBar(BarState.Auto)
  }

  private policyOptions(): SheetOptions {
    const options: SheetOptions = {
      title: { title: POLICY_TITLE },
      preferType: SheetType.CENTER,
      height: '78%',
      detents: ['78%', '90%'],
      dragBar: true,
      showClose: true,
      enableOutsideInteractive: false,
      systemMaterial: this.privacyMaterial
    };
    if (deviceInfo.apiAvailable('26.0.1')) {
      options.titleBarHoverMode = SheetTitleBarHoverMode.STACK;
    }
    return options;
  }

  @Builder
  policyReader() {
    Stack({ alignContent: Alignment.Top }) {
      Scroll() {
        this.policyText()
      }
      .width('100%').height('100%').scrollBar(BarState.Auto)
      .nestedScroll({ scrollForward: NestedScrollMode.PARENT_FIRST, scrollBackward: NestedScrollMode.SELF_FIRST })

      // Fade the scrolling text only. The native sheet title and its material stay visible.
      Column()
        .width('100%').height(this.headerInset)
        .linearGradient({ angle: 180, colors: [
          [Color.Black, 0], [Color.Black, this.stackedTitle ? 0.63 : 0], [Color.Transparent, 1]
        ] })
        .blendMode(BlendMode.DST_OUT, BlendApplyType.OFFSCREEN)
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%').height('100%')
    .blendMode(BlendMode.SRC_OVER, BlendApplyType.OFFSCREEN)
  }

  @Builder
  policyText() {
    Column({ space: 12 }) {
      Text(POLICY_DATES).fontSize(14).fontColor($r('sys.color.font_secondary'))
      ForEach(POLICY_BLOCKS, (block: PolicyBlock) => {
        if (block.kind === 'heading') {
          Text(block.text).fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor($r('sys.color.font_primary')).margin({ top: 12 })
        } else if (block.kind === 'subheading') {
          Text(block.text).fontSize(17).fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary')).margin({ top: 4 })
        } else {
          Text(block.text).fontSize(16).lineSpacing(LengthMetrics.vp(5))
            .fontColor($r('sys.color.font_primary')).copyOption(CopyOptions.LocalDevice)
        }
      }, (block: PolicyBlock): string => block.text)
      Divider().margin({ top: 8 })
      Text(POLICY_SOURCES).fontSize(14).lineSpacing(LengthMetrics.vp(4))
        .fontColor($r('sys.color.font_secondary')).copyOption(CopyOptions.LocalDevice)
      Button('返回确认', { buttonStyle: ButtonStyleMode.NORMAL })
        .width('100%').margin({ top: 8 })
        .onClick((): void => { this.reading = false; })
    }
    .alignItems(HorizontalAlign.Start).width('100%').padding({ left: 22, right: 22, top: this.headerInset, bottom: 28 })
  }

  build() {
    Stack() {
      if (this.dialogFailed) {
        Button('重新打开隐私确认弹窗').onClick((): void => {
          this.dialogFailed = false;
          this.showConsent();
        })
      }
    }
    .width('100%').height('100%')
    .background($r('sys.color.background_secondary'))
    .onAppear((): void => { this.showConsent(); })
    .bindSheet($$this.reading, this.policyReader, this.policyOptions())
  }
}
