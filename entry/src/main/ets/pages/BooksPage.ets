import { LengthMetrics, uiMaterial } from '@kit.ArkUI';
import { AppSnapshot, WordBook } from '../model/AppModels';
import { ChoiceChip, PageAction, PageHeading } from '../components/PageControls';

interface CollectionOptions { label: string; count: number; filter: string; }
interface BookCardOptions { book: WordBook; }

@ComponentV2
export struct BooksPage {
  @Param snapshot: AppSnapshot = new AppSnapshot();
  @Local filterIndex: number = 0;
  @Param busy: boolean = false;
  @Param workspace: boolean = false;
  @Param compact: boolean = false;
  @Event onOpen: (route: string) => void = () => {};
  @Param twoColumns: boolean = false;
  @Param bookWidth: number | string = '100%';
  @Param searchWidth: number | string = '100%';
  @Event onSelectBook: (bookId: string) => void = () => {};
  @Event onOpenList: (title: string, bookId: string, filter: string) => void = () => {};

  @Builder
  BookCard($$: BookCardOptions) {
    Column({ space: 14 }) {
      Row() {
        Column({ space: 5 }) {
          Text($$.book.name).maxLines(this.workspace ? 1 : 3).textOverflow({ overflow: TextOverflow.Ellipsis }).fontSize(20).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
          Text(`${$$.book.learnedCount} / ${$$.book.totalCount} 词已学习`).fontSize(13)
            .fontColor($$.book.id === this.snapshot.settings.currentBookId ? $r('app.color.glow_secondary') : $r('app.color.text_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        if ($$.book.id === this.snapshot.settings.currentBookId) {
          Text('学习中').fontSize(12).fontColor($r('app.color.success'))
        } else {
          Button('选用').fontSize(13).height(40).backgroundColor($r('app.color.soft_surface'))
            .fontColor($r('app.color.text_primary')).onClick(() => { this.onSelectBook($$.book.id); })
        }
      }.width('100%')
      Progress({ value: $$.book.learnedCount, total: Math.max(1, $$.book.totalCount), type: ProgressType.Linear })
        .color($r('app.color.success')).backgroundColor($r('app.color.soft_surface')).style({ strokeWidth: 4 })
      Text($$.book.description).fontSize(12)
        .fontColor($$.book.id === this.snapshot.settings.currentBookId ? $r('app.color.glow_secondary') : $r('app.color.text_secondary'))
        .lineHeight(20).width('100%').maxLines(this.workspace ? 2 : 3)
        .constraintSize({ minHeight: this.workspace ? 40 : 0 }).textOverflow({ overflow: TextOverflow.Ellipsis })
      Button('浏览单词  →', { type: ButtonType.Normal, buttonStyle: ButtonStyleMode.TEXTUAL })
        .fontSize(14).height(40).backgroundColor(Color.Transparent)
        .fontColor($r('app.color.text_primary')).systemMaterial(uiMaterial.Material.empty)
        .onClick(() => { this.onOpenList($$.book.name, $$.book.id, 'all'); })
    }.width(this.bookWidth).padding(22)
      .backgroundColor($$.book.id === this.snapshot.settings.currentBookId ?
        $r('app.color.glow') : $r('app.color.surface')).borderRadius(24)
  }

  @Computed
  get visibleBooks(): WordBook[] {
    if (!this.workspace || this.filterIndex === 0) { return this.snapshot.books; }
    return this.snapshot.books.filter((book: WordBook) => (book.category === 'custom') === (this.filterIndex === 2));
  }

  @Builder
  Collection($$: CollectionOptions) {
    Button({ type: ButtonType.Normal }) {
      Row() {
        Column({ space: 6 }) {
          Text($$.label).fontSize(14).fontColor($r('app.color.text_secondary'))
          Text($$.count.toString()).fontSize(26).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        }.alignItems(HorizontalAlign.Start)
        Blank()
        Text('→').fontSize(21).fontColor($r('app.color.success'))
      }.width('100%')
    }.padding(20).layoutWeight(1).backgroundColor($r('app.color.surface')).borderRadius(20)
      .hoverEffect(HoverEffect.Highlight).enabled(!this.busy).onClick(() => {
        if ($$.filter === 'learned') { this.onOpen('LearnedWords'); }
        else { this.onOpenList('我的' + $$.label, '', $$.filter); }
      })
  }

  @Builder
  ShelfHeader() {
    Row({ space: 12 }) {
      this.Collection({ label: '已学单词', count: this.snapshot.stats.totalLearned, filter: 'learned' })
      this.Collection({ label: '生词本', count: this.snapshot.newWordCount, filter: 'new' })
      this.Collection({ label: '收藏', count: this.snapshot.favoriteCount, filter: 'favorites' })
    }.width('100%')
    Row({ space: 8 }) {
      Text('我的书架').fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
      Blank()
      ForEach(['全部', '内置词书', '我的导入'], (label: string, index: number) => {
        Button(label).height(44).fontSize(14).fontColor($r('app.color.text_primary'))
          .backgroundColor(this.filterIndex === index ? $r('app.color.glow') : $r('app.color.surface'))
          .hoverEffect(HoverEffect.Highlight).onClick(() => { this.filterIndex = index; })
      }, (label: string) => label)
    }.width('100%').margin({ top: 6 })
    if (this.visibleBooks.length === 0) {
      Column({ space: 14 }) {
        Text('还没有符合条件的词书').fontSize(16).fontColor($r('app.color.text_secondary'))
        Button('导入自己的词书').height(46).backgroundColor($r('app.color.brand_ink'))
          .fontColor($r('app.color.inverse_text')).enabled(!this.busy).onClick(() => { this.onOpen('Import'); })
      }.width('100%').padding(36).backgroundColor($r('app.color.surface')).borderRadius(24)
    }
  }

  build() {
    Column({ space: 18 }) {
      if (this.workspace) { this.ShelfHeader() } else {
        PageHeading({ compact: this.compact, id: 'tab-heading-1', title: '每一本，都慢慢读。', subtitle: '词书可以切换，记忆不会重新归零。' })
        PageAction({ busy: this.busy, label: '今日读得懂 · 精选短文与我的文章', action: () => { this.onOpen('Articles'); }, primary: false })
        PageAction({ busy: this.busy, label: '我的原句 · 留下遇见单词的时刻', action: () => { this.onOpen('Sentences'); }, primary: false })
        Flex({ direction: this.twoColumns ? FlexDirection.Row : FlexDirection.Column,
          space: { main: LengthMetrics.vp(this.twoColumns ? 12 : 18) } }) {
          Column() {
            PageAction({ busy: this.busy, label: '⌕  搜索单词或中文释义', action: () => { this.onOpenList('搜索词典', '', 'all'); }, primary: false })
          }.width(this.twoColumns ? this.searchWidth : '100%')
          Column() {
            PageAction({ busy: this.busy, label: `已学单词 ${this.snapshot.stats.totalLearned} · 按日期查看  →`, action: () => {
              this.onOpen('LearnedWords');
            }, primary: false })
          }.width(this.twoColumns ? this.searchWidth : '100%')
        }.width('100%')
        Text('正在学习').fontSize(13).fontColor($r('app.color.text_secondary')).width('100%')
      }
      Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start,
        space: { main: LengthMetrics.vp(12), cross: LengthMetrics.vp(14) } }) {
        ForEach(this.visibleBooks, (book: WordBook) => {
          this.BookCard({ book: book })
        }, (book: WordBook) => JSON.stringify(book))
      }.width('100%')
      if (!this.workspace) {
        Row({ space: 12 }) {
          ChoiceChip({ label: `生词本 ${this.snapshot.newWordCount}`, selected: false, action: () => { this.onOpenList('我的生词本', '', 'new'); } })
          ChoiceChip({ label: `收藏 ${this.snapshot.favoriteCount}`, selected: false, action: () => { this.onOpenList('我的收藏', '', 'favorites'); } })
        }.width('100%')
        PageAction({ busy: this.busy, label: '+  导入自己的词书', action: () => { this.onOpen('Import'); }, primary: false })
      }
      Text('内置考试标签词库以来源说明为准，也可导入自己的词书。').fontSize(12)
        .fontColor($r('app.color.text_secondary')).lineHeight(20).width('100%')
    }.width('100%')
  }
}
