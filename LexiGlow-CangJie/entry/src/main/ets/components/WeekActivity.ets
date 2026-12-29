import { DaySummary } from '../model/AppModels';

@ComponentV2
export struct WeekActivity {
  @Param days: DaySummary[] = [];
  @Param compact: boolean = false;

  @Computed
  get peak(): number {
    let result = 1;
    this.days.slice(-7).forEach((day: DaySummary) => { result = Math.max(result, day.totalCount); });
    return result;
  }

  build() {
    Row({ space: 6 }) {
      ForEach(this.days.slice(-7), (day: DaySummary) => {
        Column({ space: 7 }) {
          Text(day.totalCount.toString()).fontSize(12).fontColor($r('app.color.text_primary')).maxLines(1)
          Column() {}.width('80%').constraintSize({ maxWidth: 44 })
            .height(Math.max(5, day.totalCount / this.peak * (this.compact ? 62 : 92)))
            .backgroundColor(day.totalCount > 0 ? $r('app.color.success') : $r('app.color.soft_surface')).borderRadius(7)
          Text(day.date.slice(this.compact ? 8 : 5)).fontSize(10).fontColor($r('app.color.text_secondary'))
        }.layoutWeight(1).justifyContent(FlexAlign.End).height(this.compact ? 112 : 142)
          .accessibilityGroup(true).accessibilityText(day.date + '，学习与复习 ' + day.totalCount + ' 次')
      }, (day: DaySummary) => day.date + '-' + day.totalCount)
    }.width('100%')
  }
}
