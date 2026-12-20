import { UserSettings } from '../model/AppModels';
import { PronunciationSettings } from '../components/PronunciationSettings';
import { ChoiceChip, PageAction, PageHeading } from '../components/PageControls';

@ComponentV2
export struct ProfilePage {
  @Param settings: UserSettings = new UserSettings();
  @Param busy: boolean = false;
  @Param workspace: boolean = false;
  @Param compact: boolean = false;
  @Event onOpen: (route: string) => void = () => {};
  @Param twoColumns: boolean = false;
  @Event onTarget: (target: number) => void = () => {};
  @Event onTheme: (theme: string) => void = () => {};
  @Event onPronounce: (enabled: boolean) => void = () => {};
  @Event onSpelling: (enabled: boolean) => void = () => {};
  @Event onHaptics: (enabled: boolean) => void = () => {};
  @Event onExport: () => void = () => {};
  @Event onRestore: () => void = () => {};

  @Builder
  ProfileTargetCard() {
    Column({ space: 16 }) {
      Text('每日新词目标').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Row({ space: 7 }) {
        ForEach([10, 20, 30, 50], (target: number) => {
          ChoiceChip({ label: `${target} 词`, selected: this.settings.dailyNewTarget === target, action: () => { this.onTarget(target); } })
        }, (target: number) => `${target}`)
      }.width('100%')
      Text('每日计划按此目标安排新词，复习单独计算。').fontSize(12).lineHeight(20).fontColor($r('app.color.text_secondary'))
    }.width('100%').padding(22).alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  ProfilePreferenceCard() {
    Column({ space: 16 }) {
      Text('学习偏好').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Row() {
        Text('自动读出单词').fontSize(15).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.settings.autoPronounce })
          .selectedColor($r('app.color.success')).onChange((value: boolean) => { this.onPronounce(value); })
      }.width('100%')
      PronunciationSettings()
      Divider().color($r('app.color.divider'))
      Row() {
        Text('熟词复习先试拼写').fontSize(15).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.settings.spellingRecall })
          .selectedColor($r('app.color.success')).onChange((value: boolean) => {
            this.onSpelling(value);
          })
      }.width('100%')
      Row() {
        Text('轻触反馈').fontSize(15).fontColor($r('app.color.text_primary')).layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.settings.hapticsEnabled })
          .selectedColor($r('app.color.success')).onChange((value: boolean) => {
            this.onHaptics(value);
          })
      }.width('100%')
    }.width('100%').padding(22).alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  ProfileAppearanceCard() {
    Column({ space: 16 }) {
      Text('外观').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Row({ space: 8 }) {
        ChoiceChip({ label: '跟随系统', selected: this.settings.themeMode === 'system', action: () => { this.onTheme('system'); } })
        ChoiceChip({ label: '浅色', selected: this.settings.themeMode === 'light', action: () => { this.onTheme('light'); } })
        ChoiceChip({ label: '深色', selected: this.settings.themeMode === 'dark', action: () => { this.onTheme('dark'); } })
      }.width('100%')
    }.width('100%').padding(22).alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  ProfileActions() {
    Column({ space: 12 }) {
      PageAction({ busy: this.busy, label: '学习提醒  ·  ' + (this.settings.reminderEnabled ? '已开启' : '未开启'), action: () => { this.onOpen('Reminders'); }, primary: false })
      PageAction({ busy: this.busy, label: '导出学习数据', action: () => { this.onExport(); }, primary: false })
      PageAction({ busy: this.busy, label: '从备份恢复进度', action: () => { this.onRestore(); }, primary: false })
      PageAction({ busy: this.busy, label: '数据与隐私', action: () => { this.onOpen('Privacy'); }, primary: false })
    }.width('100%')
  }

  private reminderLabel(): string {
    return this.settings.reminderEnabled ? this.settings.reminderHour.toString().padStart(2, '0') + ':' +
      this.settings.reminderMinute.toString().padStart(2, '0') : '未开启';
  }

  @Builder
  SettingRow(label: string, action: () => void) {
    Button({ type: ButtonType.Normal, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Row({ space: 10 }) {
        Text(label).fontSize(16).fontColor($r('app.color.text_primary')).layoutWeight(1)
        if (label === '学习提醒') {
          Text(this.reminderLabel()).fontSize(14).fontColor($r('app.color.text_secondary'))
        }
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(15).rotate({ angle: 180 })
          .fontColor([$r('app.color.text_secondary')])
      }.width('100%')
    }.width('100%').height(52).padding(0).borderRadius(12).enabled(!this.busy)
      .hoverEffect(HoverEffect.Highlight).onClick(action)
  }

  @Builder
  ProfileDataCard() {
    Column({ space: 16 }) {
      Text('数据与提醒').fontSize(18).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      if (this.workspace) {
        Column() {
          this.SettingRow('学习提醒', () => { this.onOpen('Reminders'); })
          Divider().color($r('app.color.divider'))
          this.SettingRow('导出学习数据', () => { this.onExport(); })
          this.SettingRow('从备份恢复进度', () => { this.onRestore(); })
          Divider().color($r('app.color.divider'))
          this.SettingRow('数据与隐私', () => { this.onOpen('Privacy'); })
        }.width('100%')
      } else { this.ProfileActions(); }
    }.width('100%').padding(22).alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  build() {
    Column({ space: 20 }) {
      if (!this.workspace) {
        PageHeading({ compact: this.compact, id: 'tab-heading-3', title: '按自己的节奏来。', subtitle: '这里的设置，都是为了学得更舒服。' })
      }
      if (this.twoColumns) {
        Row({ space: 20 }) {
          Column({ space: 20 }) {
            this.ProfileTargetCard()
            this.ProfilePreferenceCard()
          }.layoutWeight(1)
          Column({ space: 20 }) {
            this.ProfileAppearanceCard()
            this.ProfileDataCard()
          }.layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        Column({ space: 20 }) {
          this.ProfileTargetCard()
          this.ProfilePreferenceCard()
          this.ProfileAppearanceCard()
          if (this.workspace) { this.ProfileDataCard() } else { this.ProfileActions() }
        }.width('100%')
      }
      Text('词萤 LexiGlow  2.0.0\n让单词一点一点亮起来').fontSize(12).lineHeight(21)
        .fontColor($r('app.color.text_secondary')).textAlign(TextAlign.Center).width('100%').margin({ top: 8 })
    }.width('100%')
  }
}
