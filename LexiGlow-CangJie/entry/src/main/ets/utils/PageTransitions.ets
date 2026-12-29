import { primaryNavigationRailWidth, usesWorkspace } from './ResponsiveLayout';

export type DeviceMotionClass = 'phone' | 'tablet' | 'desktop';
export type DestinationTransitionKind = 'default';

export interface PrimaryTabEntrySpec {
  duration: number;
  offsetX: number;
  offsetY: number;
}

export interface StageTransitionSpec {
  enterDuration: number;
  exitDuration: number;
  stepDuration: number;
  stepOffsetX: number;
  revealDuration: number;
  sidebarHighlightDuration: number;
}

export function deviceMotionClass(windowWidth: number, deviceType: string): DeviceMotionClass {
  if (deviceType === '2in1' && usesWorkspace(windowWidth, deviceType)) {
    return 'desktop';
  }
  if (deviceType === 'tablet' && usesWorkspace(windowWidth, deviceType)) {
    return 'tablet';
  }
  return 'phone';
}

export function destinationTransitionKind(_routeName: string, _windowWidth: number,
  _deviceType: string): DestinationTransitionKind {
  return 'default';
}

export function primaryTabEntrySpec(windowWidth: number, deviceType: string,
  fromIndex: number, toIndex: number): PrimaryTabEntrySpec {
  const motionClass: DeviceMotionClass = deviceMotionClass(windowWidth, deviceType);
  if (motionClass === 'desktop') {
    return { duration: 200, offsetX: 0, offsetY: 8 };
  }
  if (motionClass === 'tablet' || primaryNavigationRailWidth(windowWidth, deviceType) > 0) {
    return { duration: 240, offsetX: 0, offsetY: 12 };
  }
  const direction: number = toIndex >= fromIndex ? 1 : -1;
  return { duration: 250, offsetX: direction * 20, offsetY: 0 };
}

export function stageTransitionSpec(windowWidth: number, deviceType: string): StageTransitionSpec {
  const motionClass: DeviceMotionClass = deviceMotionClass(windowWidth, deviceType);
  if (motionClass === 'desktop') {
    return {
      enterDuration: 200,
      exitDuration: 150,
      stepDuration: 200,
      stepOffsetX: 12,
      revealDuration: 180,
      sidebarHighlightDuration: 160
    };
  }
  if (motionClass === 'tablet') {
    return {
      enterDuration: 220,
      exitDuration: 160,
      stepDuration: 240,
      stepOffsetX: 20,
      revealDuration: 210,
      sidebarHighlightDuration: 180
    };
  }
  return {
    enterDuration: 220,
    exitDuration: 160,
    stepDuration: 240,
    stepOffsetX: 20,
    revealDuration: 220,
    sidebarHighlightDuration: 180
  };
}
