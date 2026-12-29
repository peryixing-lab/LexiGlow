import { BookImportTask } from './BookImportTask';
import * as core from 'liblexiglow.so';
import { LearnedDate, Word, WordBook } from '../model/AppModels';

export function filteredBooks(books: WordBook[], workspace: boolean, filter: number): WordBook[] {
  const fields = ['books', workspace ? '1' : '0', String(filter)];
  for (const book of books) { fields.push(book.category); }
  const rows = core.transform('libraryPage', fields);
  return rows[0] === 'all' ? books : rows.slice(1).map((row: string) => books[Number(row)]);
}

// Import and edit both publish a fresh array. Keep the preview with that
// snapshot so repeated ArkUI renders never rescan an entire word book.
const previews = new WeakMap<Word[], string[]>();

function previewFields(words: Word[], editIndex: number = -1): string[] {
  const fields = editIndex < 0 ? ['preview'] : ['editPreview', String(editIndex)];
  for (const word of words) {
    if (editIndex >= 0) { fields.push(word.word); }
    fields.push(word.meaning ?? '');
  }
  return fields;
}

export async function preparePreview(words: Word[], task?: BookImportTask, editIndex: number = -1): Promise<Word[]> {
  task?.progress('生成预览', 96);
  const rows = await BookImportTask.batch(previewFields(words, editIndex), task);
  task?.progress('生成预览', 100);
  previews.set(words, rows);
  return words;
}

export function previewRows(words: Word[]): string[] {
  return previews.get(words) ?? core.transform('libraryPage', previewFields(words));
}

export function dateSummary(dates: LearnedDate[], selected: string): string[] {
  const fields = ['dates', selected];
  for (const day of dates) { fields.push(day.date, String(day.count)); }
  return core.transform('libraryPage', fields);
}
