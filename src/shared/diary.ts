// Where a diary entry goes in the vault's diary folder, by kind. Daily, weekly and
// monthly entries share the monthly note (YYYY/YYYY-MM.md); a yearly one goes to
// the year's note (YYYY/YYYY.md). Each period has its own heading in the note.
// Shared by the diary endpoint and the Check In dialog, which shows the target.
export const DIARY_TYPES = ['daily', 'weekly', 'monthly', 'yearly'] as const;
export type DiaryType = (typeof DIARY_TYPES)[number];

export const isDiaryType = (v: unknown): v is DiaryType => DIARY_TYPES.includes(v as DiaryType);

export interface DiaryPeriod {
  key: string;     // '2026-10-02' | '2026-W40' | '2026-10' | '2026'
  heading: string; // heading text in the note
  label: string;   // for the UI: 'Sep 28 – Oct 4', 'September 2026', '2026'
  note: string;    // path under the diary folder
}

const DAY = 86400000;
const MONTHS = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const pad = (n: number) => String(n).padStart(2, '0');
// Dates are 'YYYY-MM-DD' strings handled in UTC, so no time zone can shift them.
const parse = (day: string) => Date.UTC(+day.slice(0, 4), +day.slice(5, 7) - 1, +day.slice(8, 10));
const ymd = (t: number) => new Date(t).toISOString().slice(0, 10);
const monthNote = (day: string) => `${day.slice(0, 4)}/${day.slice(0, 7)}.md`;
const short = (day: string) => `${MONTHS[+day.slice(5, 7) - 1].slice(0, 3)} ${+day.slice(8, 10)}`;

// The period `today` falls in, or the one before it (`previous`): a weekly diary is
// often written on the Monday after, a monthly one on the 1st.
export function diaryPeriod(type: DiaryType, today: string, previous = false): DiaryPeriod {
  if (type === 'weekly') {
    const t = parse(today);
    // Weeks run Monday to Sunday and are numbered the ISO way (by their Thursday).
    const monday = t - ((new Date(t).getUTCDay() + 6) % 7) * DAY - (previous ? 7 * DAY : 0);
    const sunday = monday + 6 * DAY;
    const isoYear = new Date(monday + 3 * DAY).getUTCFullYear();
    const week = Math.floor((monday + 3 * DAY - Date.UTC(isoYear, 0, 1)) / (7 * DAY)) + 1;
    const key = `${isoYear}-W${pad(week)}`;
    const [from, to] = [ymd(monday), ymd(sunday)];
    return {
      key,
      heading: `Weekly ${key} (${from.slice(5)} – ${to.slice(5)})`,
      label: `${short(from)} – ${from.slice(5, 7) === to.slice(5, 7) ? +to.slice(8, 10) : short(to)}`,
      // The month the week ends in, but never a month that hasn't started yet.
      note: monthNote(to < today ? to : today),
    };
  }
  if (type === 'monthly') {
    let [y, m] = [+today.slice(0, 4), +today.slice(5, 7)];
    if (previous) [y, m] = m === 1 ? [y - 1, 12] : [y, m - 1];
    const key = `${y}-${pad(m)}`;
    return { key, heading: `Monthly ${key}`, label: `${MONTHS[m - 1]} ${y}`, note: `${y}/${key}.md` };
  }
  if (type === 'yearly') {
    const key = String(+today.slice(0, 4) - (previous ? 1 : 0));
    return { key, heading: `Yearly ${key}`, label: key, note: `${key}/${key}.md` };
  }
  return { key: today, heading: today, label: today, note: monthNote(today) };
}

// Early in a period the diary is most likely about the one that just ended.
export function defaultsToPrevious(type: DiaryType, today: string): boolean {
  if (type === 'weekly') return [1, 2].includes(new Date(parse(today)).getUTCDay()); // Mon, Tue
  if (type === 'monthly') return +today.slice(8, 10) <= 5;
  if (type === 'yearly') return today.slice(5, 7) === '01';
  return false;
}

// The period a note heading stands for, or null when it isn't a diary heading.
// Headings may be numbered by a heading-numbering plugin ("### ⁠5. 2026-09-22", with
// a word joiner before the number), so that prefix is skipped.
export function diaryHeadingKey(heading: string): string | null {
  heading = heading.replace(/^\u2060?\d+(?:\.\d+)*\.?\s+/, '');
  const period = heading.match(/^(?:Weekly (\d{4}-W\d{2})|Monthly (\d{4}-\d{2})|Yearly (\d{4}))(?!\S)/);
  if (period) return period[1] ?? period[2] ?? period[3];
  return heading.match(/(\d{4}-\d{2}-\d{2})$/)?.[1] ?? null;
}

// The last day a diary period covers ('YYYY-MM-DD'), so that headings can be kept
// in date order: a week ends on its Sunday, a month and a year on their last day.
export function diaryKeyEnd(key: string): string {
  const week = key.match(/^(\d{4})-W(\d{2})$/);
  if (week) {
    const jan4 = Date.UTC(+week[1], 0, 4); // always in ISO week 1
    const monday1 = jan4 - ((new Date(jan4).getUTCDay() + 6) % 7) * DAY;
    return ymd(monday1 + ((+week[2] - 1) * 7 + 6) * DAY);
  }
  if (/^\d{4}-\d{2}$/.test(key)) return ymd(Date.UTC(+key.slice(0, 4), +key.slice(5, 7), 0));
  if (/^\d{4}$/.test(key)) return `${key}-12-31`;
  return key;
}

export function dailyDiaryLines(text: string): string[] {
  return text ? text.split(/\r?\n/).map(line => line.trim().replace(/^[-*+]\s+/, '')) : [];
}

export function dailyDiaryBody(lines: string[]): string[] {
  return lines.map(line => '\t' + line);
}

// Include gaps between indented items, leaving section separators outside the block.
export function diaryBlockEnd(lines: string[], start: number): number {
  let end = start;
  for (let i = start; i < lines.length; i++) {
    // A tab alone is a saved blank line, including at the end of the entry.
    if (lines[i] === '\t') {
      end = i + 1;
      continue;
    }
    if (!lines[i].trim()) continue;
    if (!/^\s+\S/.test(lines[i])) break;
    end = i + 1;
  }
  return end;
}

export function dailyDiaryText(markdown: string, day: string): string {
  const items: string[] = [];
  const lines = markdown.split(/\r?\n/);
  let level = 0;
  for (let i = 0; i < lines.length; i++) {
    const heading = lines[i].match(/^(#{1,6})\s+(.*?)\s*$/);
    if (heading) {
      if (diaryHeadingKey(heading[2]) === day) level = heading[1].length;
      else if (heading[1].length <= level) level = 0;
    } else if (level && /^- \d{1,2}:\d{2} \*\*Diary\*\*\s*$/.test(lines[i])) {
      const end = diaryBlockEnd(lines, i + 1);
      // Older entries used a bullet on every line.
      while (i + 1 < end) items.push(lines[++i].trimStart().replace(/^[-*+](?:\s+|$)/, '').trimEnd());
    }
  }
  return items.join('\n');
}
