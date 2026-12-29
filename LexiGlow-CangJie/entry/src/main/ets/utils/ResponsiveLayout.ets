/** Layout dimensions are viewport vp, never physical display pixels. */
export const PAGE_MAX_WIDTH: number = 1600;
export const DASHBOARD_MAX_WIDTH: number = PAGE_MAX_WIDTH;

export function primaryPageMaxWidth(_index: number): number {
  return DASHBOARD_MAX_WIDTH;
}

export function dashboardUsesColumns(contentWidth: number): boolean {
  return contentWidth >= 720;
}

export function usesWorkspace(windowWidth: number, deviceType: string): boolean {
  return windowWidth >= 720 && (deviceType === 'tablet' || deviceType === '2in1');
}

export function primaryNavigationRailWidth(windowWidth: number, deviceType: string): number {
  if (usesWorkspace(windowWidth, deviceType)) {
    return windowWidth >= 1280 ? 212 : windowWidth >= 1040 ? 192 : 80;
  }
  return windowWidth >= 840 ? 104 : 0;
}

// Study destinations occupy the whole window, including the space used by the primary rail.
export function usesSplitStudy(width: number, height: number, deviceType: string): boolean {
  return usesWorkspace(width, deviceType) && width >= 840 && height >= 460;
}

export function pageHorizontalPadding(width: number): number {
  return width >= 1200 ? 32 : width > 0 && width < 360 ? 16 : 24;
}

export function responsiveColumnCount(contentWidth: number, minimumCardWidth: number,
  maximumColumns: number, gap: number): number {
  return Math.max(1, Math.min(maximumColumns, Math.floor((contentWidth + gap) / (minimumCardWidth + gap))));
}

export function responsiveCardWidth(contentWidth: number, columns: number, gap: number): number {
  return Math.max(0, (contentWidth - (columns - 1) * gap) / columns);
}

/** Both word lists preserve readable cards as their windows shrink. */
export function wordListColumnCount(contentWidth: number, gap: number): number {
  return responsiveColumnCount(contentWidth, 320, 3, gap);
}
