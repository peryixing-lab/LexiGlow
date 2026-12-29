interface ActionOptions { busy: boolean; label: string; action: () => void; primary: boolean; }
interface ChipOptions { label: string; selected: boolean; action: () => void; }
interface HeadingOptions { compact: boolean; title: string; subtitle: string; id?: string; }
interface StatOptions { value: string; label: string; highlighted?: boolean; }

@Builder
export function PageAction($$: ActionOptions) {
  Button($$.label, { type: ButtonType.Normal })
    .fontSize(16).fontWeight(FontWeight.Medium).height(52).width('100%').borderRadius(18)
    .backgroundColor($$.primary ? $r('app.color.brand_ink') : $r('app.color.soft_surface'))
    .fontColor($$.primary ? $r('app.color.inverse_text') : $r('app.color.text_primary'))
    .enabled(!$$.busy).onClick($$.action)
}

@Builder
export function ChoiceChip($$: ChipOptions) {
  Button($$.label, { type: ButtonType.Normal }).fontSize(14).height(44).borderRadius(14).layoutWeight(1)
    .backgroundColor($$.selected ? $r('app.color.glow') : $r('app.color.surface'))
    .fontColor($r('app.color.text_primary')).onClick($$.action)
}

@Builder
export function PageHeading($$: HeadingOptions) {
  Column({ space: 7 }) {
    Text($$.title).fontSize($$.compact ? 24 : 28).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
    Text($$.subtitle).fontSize(14).fontColor($r('app.color.text_secondary')).lineHeight(22)
  }.width('100%').alignItems(HorizontalAlign.Start).margin({ bottom: $$.compact ? 4 : 12 }).id($$.id || '')
}

@Builder
export function SmallStat($$: StatOptions) {
  Column({ space: 6 }) {
    Text($$.value).fontSize(25).fontWeight(FontWeight.Bold).fontColor($r('app.color.text_primary'))
    Text($$.label).fontSize(12).fontColor($$.highlighted ? $r('app.color.glow_secondary') : $r('app.color.text_secondary'))
  }.layoutWeight(1).alignItems(HorizontalAlign.Start)
}
