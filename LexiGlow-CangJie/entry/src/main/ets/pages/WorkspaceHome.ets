import { AppSnapshot } from '../model/AppModels';
import { PracticeRecommendation } from '../model/ExperienceModels';
import { ReadingRecommendation } from '../model/ArticleModels';
import { dailyPlanProgress } from '../utils/DailyPlanUtils';
import { HomeConstellationCard } from '../components/HomeConstellationCard';
import { WeekActivity } from '../components/WeekActivity';

interface PlanLineOptions { label: string; done: number; target: number; }
interface HomeLinkOptions { label: string; action: string; }

@ComponentV2
export struct WorkspaceHome {
  @Param snapshot: AppSnapshot = new AppSnapshot();
  @Param contentWidth: number = 0;
  @Param bookName: string = '';
  @Param actionLabel: string = '';
  @Param busy: boolean = false;
  @Param recommendation: PracticeRecommendation = new PracticeRecommendation();
  @Param reading: ReadingRecommendation = new ReadingRecommendation();
  @Param recallCount: number = 0;
  @Param experienceError: string = '';
  @Event onAction: (action: string) => void = () => {};

  @Builder
  Plan() {
    Column({ space: 18 }) {
      Row({ space: 16 }) {
        Text('今日计划').fontSize(20).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Text(this.bookName).fontSize(14).fontColor($r('app.color.glow_secondary')).layoutWeight(1)
          .textAlign(TextAlign.End).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }.width('100%')
      Row({ space: 24 }) {
        Stack() {
          Progress({ value: dailyPlanProgress(this.snapshot.plan), total: 100, type: ProgressType.Ring })
            .width(116).height(116).style({ strokeWidth: 9 })
            .backgroundColor($r('app.color.glow_track')).color($r('app.color.brand_ink'))
          Column({ space: 3 }) {
            Text(Math.floor(dailyPlanProgress(this.snapshot.plan)) + '%').fontSize(26).fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
            Text('已完成').fontSize(12).fontColor($r('app.color.glow_secondary'))
          }
        }
        Column({ space: 10 }) {
          this.PlanLine({ label: '学习新词', done: this.snapshot.plan.newDone, target: this.snapshot.plan.newTarget })
          this.PlanLine({ label: '复习旧词', done: this.snapshot.plan.reviewDone, target: this.snapshot.plan.reviewTarget })
          Text('预计 ' + this.snapshot.plan.estimatedMinutes + ' 分钟').fontSize(13).fontColor($r('app.color.glow_secondary'))
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
      }.width('100%')
      Row({ space: 12 }) {
        Button(this.actionLabel).height(48).fontSize(16).layoutWeight(1).constraintSize({ maxWidth: 284 })
          .backgroundColor($r('app.color.brand_ink')).fontColor($r('app.color.inverse_text'))
          .enabled(!this.busy).onClick(() => { this.onAction('Today'); })
        if (this.snapshot.dueCount > 0) {
          Button('复习 ' + this.snapshot.dueCount + ' 词').height(48).fontSize(14)
            .backgroundColor($r('app.color.surface')).fontColor($r('app.color.text_primary'))
            .enabled(!this.busy).onClick(() => { this.onAction('Review'); })
        }
      }.width('100%')
    }.width('100%').padding(24).backgroundColor($r('app.color.glow')).borderRadius(26)
  }

  @Builder
  PlanLine($$: PlanLineOptions) {
    Row() {
      Text($$.label).fontSize(15).fontColor($r('app.color.text_primary'))
      if (this.contentWidth >= 1024) {
        Progress({ value: $$.done, total: Math.max(1, $$.target), type: ProgressType.Linear })
          .color($r('app.color.brand_ink')).backgroundColor($r('app.color.glow_track')).style({ strokeWidth: 5 })
          .layoutWeight(1).margin({ left: 16, right: 16 })
      } else { Blank() }
      Text($$.done + ' / ' + $$.target).fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
    }.width('100%')
  }

  @Builder
  Link($$: HomeLinkOptions) {
    Button($$.label, { buttonStyle: ButtonStyleMode.TEXTUAL }).height(44).fontSize(14)
      .fontColor($r('app.color.success')).padding({ left: 8, right: 8 }).hoverEffect(HoverEffect.Highlight)
      .enabled(!this.busy).onClick(() => { this.onAction($$.action); })
  }

  @Builder
  DailyWord() {
    Column({ space: 10 }) {
      Row() {
        Text('每日一词').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        Button({ type: ButtonType.Circle }) {
          Image($r('app.media.workspace_audio')).width(21).height(21).fillColor($r('app.color.success'))
        }.width(44).height(44).padding(0).backgroundColor($r('app.color.constellation_cta'))
          .accessibilityText('播放每日一词发音').enabled(!!this.snapshot.dailyWord.word)
          .onClick(() => { this.onAction('Pronounce'); })
      }.width('100%')
      Text(this.snapshot.dailyWord.word || '—').fontFamily('serif').fontWeight(FontWeight.Medium)
        .maxFontSize(38).minFontSize(20).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor($r('app.color.text_primary')).width('100%')
      Text(this.snapshot.dailyWord.phonetic).fontSize(15).maxLines(1).fontColor($r('app.color.text_secondary'))
      Text(this.snapshot.dailyWord.meaning).fontSize(16).lineHeight(24).maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor($r('app.color.text_primary'))
      this.Link({ label: '查看释义与例句  →', action: 'Word' })
    }.width('100%').constraintSize({ minHeight: 272 }).justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Start).padding({ left: 24, right: 24, top: 14, bottom: 12 })
      .backgroundColor($r('app.color.surface')).borderRadius(26)
  }

  @Builder
  Exercise(mark: string, label: string, action: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 9 }) {
        Text(mark).width(32).height(32).textAlign(TextAlign.Center).borderRadius(10)
          .backgroundColor($r('app.color.constellation_cta')).fontColor($r('app.color.success'))
          .fontWeight(FontWeight.Bold).fontSize(16)
        Text(label).fontSize(15).fontColor($r('app.color.text_primary')).maxLines(1)
      }.width('100%')
    }.layoutWeight(1).height(60).padding({ left: 10, right: 6 }).borderRadius(16)
      .backgroundColor($r('app.color.background')).hoverEffect(HoverEffect.Highlight)
      .enabled(!this.busy).onClick(() => { this.onAction(action); })
  }

  @Builder
  Practice() {
    Column({ space: 10 }) {
      Row() {
        Text('专项练习').fontSize(19).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        this.Link({ label: '全部练习  →', action: 'PracticeLibrary' })
      }.width('100%')
      Row({ space: 10 }) {
        this.Exercise('Aa', '拼写速记', 'Spelling')
        this.Exercise('♪', '听音写词', 'Dictation')
      }.width('100%')
      Row({ space: 10 }) {
        this.Exercise('译', '释义挑战', 'MeaningChallenge')
        this.Exercise('句', '语境填空', 'Cloze')
      }.width('100%')
      if (this.recommendation.mode) {
        Divider().color($r('app.color.divider')).margin({ top: 6 })
        Text(this.recommendation.reason).fontSize(14).lineHeight(22).fontColor($r('app.color.text_secondary'))
        this.Link({ label: this.recommendation.title + '  →', action: 'Recommended' })
      }
      if (this.recallCount > 0) { this.Link({ label: '回忆收藏的 ' + this.recallCount + ' 条原句  →', action: 'Recall' }) }
      if (this.experienceError) { this.Link({ label: this.experienceError, action: 'Retry' }) }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(18)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  Reading() {
    Column({ space: 10 }) {
      Row() {
        Text('今日阅读').fontSize(19).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        this.Link({ label: this.reading.paragraphIndex > 0 && !this.reading.completed ? '继续阅读  →' : '开始阅读  →', action: 'Read' })
      }.width('100%')
      Text(this.reading.article.title || '把学过的词，放回生活里').fontSize(22).lineHeight(30)
        .fontColor($r('app.color.text_primary'))
      Text(this.reading.article.id !== 0 ? this.reading.article.level + ' · ' + this.reading.article.topic +
        ' · 约 ' + this.reading.article.readingMinutes + ' 分钟' : '离线短文 · 点词收藏原句 · 读后回忆')
        .fontSize(14).lineHeight(22).fontColor($r('app.color.text_secondary'))
      if (this.reading.reason) {
        Text(this.reading.reason).fontSize(13).lineHeight(22).fontColor($r('app.color.text_secondary'))
      }
    }.width('100%').alignItems(HorizontalAlign.Start).padding(22)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  Activity() {
    Column({ space: 12 }) {
      Row() {
        Text('近 7 天').fontSize(18).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
        Blank()
        Text('连续学习 ' + this.snapshot.stats.streak + ' 天').fontSize(13).fontColor($r('app.color.success'))
      }.width('100%')
      WeekActivity({ days: this.snapshot.stats.days, compact: true })
      Text('学习与复习次数 · 本周新掌握 ' + this.snapshot.stats.weekMastered + ' 词').fontSize(13)
        .fontColor($r('app.color.text_secondary'))
    }.width('100%').padding(20).alignItems(HorizontalAlign.Start)
      .backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  build() {
    Column({ space: 20 }) {
      if (this.contentWidth < 780) { this.Plan() }
      Row({ space: 20 }) {
        Column({ space: 20 }) {
          if (this.contentWidth >= 780) { this.Plan() } else { this.DailyWord() }
          if (this.contentWidth >= 780) { this.Practice() }
          this.Reading()
        }.layoutWeight(this.contentWidth >= 780 ? 1.25 : 1)
        Column({ space: 20 }) {
          if (this.contentWidth >= 780) { this.DailyWord() }
          this.Activity()
          HomeConstellationCard({ learnedCount: this.snapshot.stats.totalLearned,
            onOpen: () => { this.onAction('Constellation'); } })
        }.layoutWeight(1)
      }.width('100%').alignItems(VerticalAlign.Top)
      if (this.contentWidth < 780) { this.Practice() }
    }.width('100%')
  }
}
