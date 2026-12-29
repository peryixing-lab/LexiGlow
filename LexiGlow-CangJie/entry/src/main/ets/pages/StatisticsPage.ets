import { WeekActivity } from '../components/WeekActivity';
import { AppSnapshot, DaySummary } from '../model/AppModels';
import { dateKey } from '../utils/TimeUtils';
import { DailyStudyCard } from '../components/DailyStudyCard';
import { PageAction, PageHeading, SmallStat } from '../components/PageControls';

@ComponentV2
export struct StatisticsPage {
  @Param snapshot: AppSnapshot = new AppSnapshot();
  @Param busy: boolean = false;
  @Param workspace: boolean = false;
  @Param compact: boolean = false;
  @Event onOpen: (route: string) => void = () => {};
  @Param twoColumns: boolean = false;

  @Builder
  StatTodayCard() {
    Column({ space: 18 }) {
      Text('今天的一点光').fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Row() {
        SmallStat({ value: `${this.snapshot.plan.newDone}`, label: '新词' })
        SmallStat({ value: `${this.snapshot.plan.reviewDone}`, label: '复习次数' })
        SmallStat({ value: `${Math.round(this.snapshot.stats.successRate)}%`, label: '本周复习成功率' })
      }.width('100%')
    }.alignItems(HorizontalAlign.Start).padding(24)
      .width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  StatStrengthCard() {
    Column({ space: 18 }) {
      Row() {
        Text('记忆强度').fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
        Blank()
        Text('回忆越稳定，光越亮').fontSize(12).fontColor($r('app.color.text_secondary'))
      }.width('100%')
      ForEach([0, 1, 2, 3], (index: number) => {
        Row({ space: 12 }) {
          Text(['陌生', '模糊', '熟悉', '掌握'][index]).fontSize(14).fontColor($r('app.color.text_secondary')).width(42)
          Progress({ value: this.snapshot.stats.strengthCounts[index] || 0,
            total: Math.max(1, this.snapshot.stats.totalLearned), type: ProgressType.Linear })
            .color([$r('app.color.strength_low'), $r('app.color.strength_mid'), $r('app.color.glow_deep'), $r('app.color.success')][index])
            .backgroundColor($r('app.color.soft_surface')).style({ strokeWidth: 10 }).layoutWeight(1)
          Text(`${this.snapshot.stats.strengthCounts[index] || 0}`).fontSize(14).fontColor($r('app.color.text_primary')).width(48).textAlign(TextAlign.End)
        }.width('100%')
      }, (index: number) => `${index}`)
    }.padding(24).width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  StatWeekCard() {
    Column({ space: 18 }) {
      Text('最近 7 天 · 学习与复习').fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      WeekActivity({ days: this.snapshot.stats.days })
      Text('完成 5 个复习词，也是一个轻学习日。').fontSize(12).fontColor($r('app.color.text_secondary'))
    }.alignItems(HorizontalAlign.Start).padding(24)
      .width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  @Builder
  StatCalendarCard() {
    Column({ space: 14 }) {
      Text('学习日历 · 最近 28 天').fontSize(19).fontWeight(FontWeight.Medium).fontColor($r('app.color.text_primary'))
      Grid() {
        ForEach(this.snapshot.stats.days.slice(-28), (day: DaySummary) => {
          GridItem() {
            Text(day.date.slice(8)).fontSize(12).width('100%').height(36).textAlign(TextAlign.Center)
              .fontColor(day.newCount > 0 || day.reviewCount > 0 ? $r('app.color.inverse_text') : $r('app.color.text_secondary'))
              .backgroundColor(day.newCount > 0 || day.reviewCount > 0 ? $r('app.color.success') :
                day.glowing ? $r('app.color.glow') : $r('app.color.soft_surface')).borderRadius(8)
              .accessibilityText(`${day.date} 新词 ${day.newCount} 个，复习 ${day.reviewCount} 次${day.glowing ? '，已补光' : day.totalCount === 0 ? '，等待重新点亮' : ''}`)
          }
        }, (day: DaySummary) => JSON.stringify(day))
      }.columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr').columnsGap(6).rowsGap(6).height(164)
      Text('暗下的光，等待重新点亮。补光日以淡金色显示。').fontSize(12).lineHeight(22).fontColor($r('app.color.text_secondary'))
    }.alignItems(HorizontalAlign.Start).padding(24)
      .width('100%').backgroundColor($r('app.color.surface')).borderRadius(24)
  }

  private todaySummary(): DaySummary {
    const key = dateKey(Date.now());
    return this.snapshot.stats.days.find((day: DaySummary) => day.date === key) || new DaySummary();
  }

  @Builder
  TodayShareCard() {
    DailyStudyCard({ date: dateKey(Date.now()), newCount: this.todaySummary().newCount, reviewCount: this.todaySummary().reviewCount,
        minutes: Math.round(this.todaySummary().durationMs / 60000) })
  }

  build() {
    Column({ space: 20 }) {
      if (!this.workspace) {
        PageHeading({ compact: this.compact, id: 'tab-heading-2', title: '记住的，正在变多。', subtitle: '每一次认真回忆，都算数。' })
        PageAction({ busy: this.busy, label: `错题本 · ${this.snapshot.mistakeCount}  →`, action: () => { this.onOpen('Mistakes'); }, primary: false })
      }
      Row({ space: 16 }) {
        SmallStat({ value: `${this.snapshot.stats.totalLearned}`, label: '已学习', highlighted: true })
        SmallStat({ value: `${this.snapshot.stats.mastered}`, label: '已掌握', highlighted: true })
        SmallStat({ value: `${this.snapshot.stats.streak}`, label: '连续学习天', highlighted: true })
        if (this.workspace) {
          Button('错题本  ' + this.snapshot.mistakeCount + '  →').height(46).fontSize(15)
            .backgroundColor($r('app.color.brand_ink')).fontColor($r('app.color.inverse_text'))
            .enabled(!this.busy).onClick(() => { this.onOpen('Mistakes'); })
        }
      }.width('100%').padding(24).backgroundColor($r('app.color.glow')).borderRadius(24)
      if (this.workspace && this.twoColumns) {
        Row({ space: 20 }) {
          Column({ space: 20 }) {
            this.StatWeekCard()
            this.StatTodayCard()
            this.StatStrengthCard()
          }.layoutWeight(1)
          Column({ space: 20 }) {
            this.StatCalendarCard()
            this.TodayShareCard()
          }.layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else if (this.twoColumns) {
        Row({ space: 20 }) {
          Column({ space: 20 }) {
            this.StatTodayCard()
            this.StatCalendarCard()
          }.layoutWeight(1)
          Column({ space: 20 }) {
            this.StatStrengthCard()
            this.StatWeekCard()
          }.layoutWeight(1)
        }.width('100%').alignItems(VerticalAlign.Top)
      } else {
        Column({ space: 20 }) {
          this.StatTodayCard()
          this.StatStrengthCard()
          this.StatWeekCard()
          this.StatCalendarCard()
        }.width('100%')
      }
      if (!this.workspace || !this.twoColumns) { this.TodayShareCard() }
      if (this.snapshot.stats.glowDays.length > 0) {
        Text('用今天的光，温暖了昨天遗漏的记忆。').fontSize(14).fontColor($r('app.color.success')).width('100%')
      }
      Text(this.snapshot.stats.totalLearned === 0 ? '先点亮 3 个词，这里就会留下你的第一份记录。' :
        `这周，有 ${this.snapshot.stats.weekMastered} 个词进入掌握阶段。`)
        .fontSize(14).fontColor($r('app.color.success')).lineHeight(22).width('100%')
    }.width('100%')
  }
}
