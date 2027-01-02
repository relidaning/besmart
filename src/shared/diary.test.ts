import test from 'node:test';
import assert from 'node:assert/strict';
import { dailyDiaryBody, dailyDiaryText, dailyDiaryLines, diaryBlockEnd } from './diary.js';

test('daily history isolates the selected day and keeps multiple submissions', () => {
  const note = [
    '### 2027-01-01', '- 09:00 **Diary**', '\t- yesterday',
    '### 2027-01-02', '', '- 10:03 **Diary**', '\t- first', '\t- 中文',
    '- 11:20 **Other**', '\t- unrelated', '- 13:00 **Diary**', '  - last',
    '### Weekly 2027-W01', '- 14:00 **Diary**', '\t- unrelated',
  ].join('\r\n');
  assert.equal(dailyDiaryText(note, '2027-01-02'), 'first\n中文\nlast');
  assert.equal(dailyDiaryText(note, '2027-01-03'), '');
});

test('daily diary preserves blank lines through append and reopen', () => {
  const note = ['### 2027-01-02', '- 08:00 **Diary**', '\t- first', '', '', '\t- second', '', '- Other'];
  const text = '\nthird\n\n\nfourth\n';
  assert.equal(diaryBlockEnd(note, 2), 6);
  const body = dailyDiaryBody(dailyDiaryLines(text));
  assert.deepEqual(body, ['\t', '\tthird', '\t', '\t', '\tfourth', '\t']);
  note.splice(6, 0, ...body);
  assert.equal(note[1], '- 08:00 **Diary**');
  assert.equal(dailyDiaryText(note.join('\r\n'), '2027-01-02'), 'first\n\n\nsecond\n' + text);
});
