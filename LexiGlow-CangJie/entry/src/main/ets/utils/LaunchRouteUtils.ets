import * as core from 'liblexiglow.so';
export const TODAY_PLAN_DEEP_LINK: string = 'lexiglow://study/plan';
export const MISTAKES_DEEP_LINK: string = 'lexiglow://study/mistakes';
export const SENTENCES_DEEP_LINK: string = 'lexiglow://study/sentences';

export class LaunchUriTarget {
  route: string = '';
  wordId: number = 0;
  articleId: number = 0;
  spelling: string = '';
}

export function parseLaunchUri(uri: string): LaunchUriTarget {
  const target = new LaunchUriTarget();
  let data = core.transform('launchTarget', [uri || '']);
  if (data[0] === 'decode') {
    try { data = core.transform('decodedTarget', [decodeURIComponent(data[3])]); }
    catch (_) { return target; }
  }
  target.route = data[0];
  target.wordId = Number(data[1]);
  target.articleId = Number(data[2]);
  target.spelling = data[3];
  return target;
}

/** External links can open supported destinations; existing internal Wants keep their route parameters. */
export function resolveLaunchRoute(uri: string, parameterRoute: string): string {
  if (uri.length > 0) {
    return parseLaunchUri(uri).route;
  }
  return parameterRoute;
}
