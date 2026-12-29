import * as core from 'liblexiglow.so';

export const MAX_ARTICLE_CHARACTERS: number = 60000;
export const MAX_ARTICLES: number = 20;
export class ArticleToken {
  text: string = '';
  spelling: string = '';
  start: number = 0;
  constructor(text: string, start: number, spelling: string = '') {
    this.text = text;
    this.start = start;
    this.spelling = spelling;
  }
}

export class ArticleParagraph {
  key: string = '';
  tokens: ArticleToken[] = [];
  constructor(key: string, tokens: ArticleToken[]) {
    this.key = key;
    this.tokens = tokens;
  }
}

/** Keep punctuation, Chinese text and whitespace verbatim; only English tokens are interactive. */
export function tokenizeArticleText(text: string): ArticleToken[] {
  const data = core.transform('tokens', [text]);
  const tokens: ArticleToken[] = [];
  for (let i = 0; i < data.length; i += 5) {
    tokens.push(tokenFromSpan(text, data, i));
  }
  return tokens;
}

function tokenFromSpan(line: string, data: string[], i: number): ArticleToken {
  const start = Number(data[i + 2]);
  return new ArticleToken(line.slice(start, start + Number(data[i + 3])), start, data[i + 4]);
}

/** Exact spelling always wins. These are candidates, not claims that a suffix is a valid inflection. */
export function articleWordCandidates(spelling: string): string[] {
  const word = spelling.trim().toLowerCase().replace(/’/g, "'");
  const matches = core.candidates(word);
  return matches.length === 0 ? [] : matches.split('\n');
}

export function normalizeArticleBody(body: string): string {
  return core.transform('articleBody', [body])[0];
}

export function articleParagraphs(body: string): ArticleParagraph[] {
  const data = core.transform('paragraphs', [body]);
  const paragraphs: ArticleParagraph[] = [];
  const lines = body.split('\n');
  for (let i = 0; i < data.length; i += 5) {
    const key = data[i] + ':' + data[i + 1];
    if (paragraphs.length === 0 || paragraphs[paragraphs.length - 1].key !== key) {
      paragraphs.push(new ArticleParagraph(key, []));
    }
    paragraphs[paragraphs.length - 1].tokens.push(tokenFromSpan(lines[Number(data[i])], data, i));
  }
  return paragraphs;
}
