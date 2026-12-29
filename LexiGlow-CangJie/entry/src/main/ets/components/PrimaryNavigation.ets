@ComponentV2
export struct PrimaryNavigation {
  @Param selectedIndex: number = 0;
  @Param selectedTool: string = '';
  @Param titleHeight: number = 76;
  @Param railWidth: number = 80;
  @Param bookName: string = '';
  @Param streak: number = 0;
  @Param reduceMotion: boolean = false;
  @Event onSelect: (index: number) => void = () => {};
  @Event onOpen: (route: string) => void = () => {};

  private expanded(): boolean { return this.railWidth > 80; }

  private isSelected(index: number, route: string): boolean {
    return this.selectedTool ? route === this.selectedTool : index === this.selectedIndex;
  }

  @Builder
  Item(icon: Resource, label: string, index: number, route: string = '') {
    Button({ type: ButtonType.Normal, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      Flex({ direction: this.expanded() ? FlexDirection.Row : FlexDirection.Column,
        justifyContent: this.expanded() ? FlexAlign.Start : FlexAlign.Center, alignItems: ItemAlign.Center }) {
        Image(icon).width(21).height(21)
          .fillColor(this.isSelected(index, route) ? $r('app.color.brand_ink') : $r('app.color.text_secondary'))
        Text(this.expanded() || label.length <= 3 ? label : label.slice(-2)).fontSize(this.expanded() ? 16 : 12).maxLines(1)
          .margin({ left: this.expanded() ? 14 : 0, top: this.expanded() ? 0 : 5 })
          .fontWeight(this.isSelected(index, route) ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.isSelected(index, route) ? $r('app.color.brand_ink') : $r('app.color.text_primary'))
      }.width('100%').height('100%')
    }.width('100%').height(this.expanded() ? 48 : 60).padding({ left: this.expanded() ? 16 : 0 })
      .backgroundColor(this.isSelected(index, route) ? $r('app.color.glow') : Color.Transparent)
      .animation(this.reduceMotion ? undefined : { duration: 180, curve: Curve.Sharp })
      .borderRadius(16).hoverEffect(HoverEffect.Highlight)
      .accessibilityText(this.isSelected(index, route) ? label + '，当前页面' : label)
      .onClick(() => { if (route) { this.onOpen(route); } else { this.onSelect(index); } })
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Image($r('app.media.ciying_icon')).width(36).height(36).borderRadius(10)
        if (this.expanded()) {
          Text('LexiGlow').fontSize(22).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        }
      }.height(this.titleHeight).width('100%').justifyContent(FlexAlign.Center)
      Scroll() {
        Column({ space: 6 }) {
          Column() { this.Item($r('app.media.dock_home'), '首页', 0) }.keyboardShortcut('1', [ModifierKey.CTRL], () => { this.onSelect(0); })
          Column() { this.Item($r('app.media.dock_books'), '词库', 1) }.keyboardShortcut('2', [ModifierKey.CTRL], () => { this.onSelect(1); })
          Column() { this.Item($r('app.media.dock_statistics'), '统计', 2) }.keyboardShortcut('3', [ModifierKey.CTRL], () => { this.onSelect(2); })
          Column() { this.Item($r('app.media.dock_profile'), '设置', 3) }.keyboardShortcut('4', [ModifierKey.CTRL], () => { this.onSelect(3); })
          Divider().color($r('app.color.divider')).width('84%').margin({ top: 14, bottom: 14 })
          if (this.expanded()) {
            Text('学习工具').fontSize(13).fontColor($r('app.color.text_secondary')).width('100%')
              .padding({ left: 16, bottom: 4 })
          }
          this.Item($r('app.media.workspace_practice'), '专项练习', -1, 'PracticeLibrary')
          this.Item($r('app.media.workspace_reading'), '文章阅读', -1, 'Articles')
          this.Item($r('app.media.workspace_notes'), '我的原句', -1, 'Sentences')
          this.Item($r('app.media.workspace_mistakes'), '错题本', -1, 'Mistakes')
        }.width('100%').padding({ top: 8, bottom: 20 })
      }.layoutWeight(1).width('100%').align(Alignment.Top).scrollBar(BarState.Auto)
      if (this.expanded() && this.bookName) {
        Button({ type: ButtonType.Normal }) {
          Column({ space: 6 }) {
            Text(this.bookName).fontSize(15).fontWeight(FontWeight.Medium).maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.text_primary'))
            Text('连续学习 ' + this.streak + ' 天').fontSize(13).fontColor($r('app.color.success'))
          }.width('100%').alignItems(HorizontalAlign.Start)
        }.width('100%').padding(16).borderRadius(18).backgroundColor($r('app.color.constellation_surface'))
          .hoverEffect(HoverEffect.Highlight).onClick(() => { this.onSelect(1); })
      }
    }.width(this.railWidth).height('100%').backgroundColor($r('app.color.surface'))
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
      .padding({ left: this.expanded() ? 14 : 8, right: this.expanded() ? 14 : 8, bottom: 16 })
      .border({ width: { right: 1 }, color: $r('app.color.divider') })
      .keyboardShortcut('K', [ModifierKey.CTRL], () => { this.onOpen('Search'); })
  }
}
