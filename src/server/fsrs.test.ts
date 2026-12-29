import assert from 'node:assert/strict';
import test from 'node:test';
import { previewIntervals, review, scheduledDays, scheduleReview } from './fsrs.js';

test('overdue second review keeps the learned state but checks again within a month', () => {
  const state = review(null, 0, 4);
  const preview = previewIntervals(state, 89, 1091, 1);
  assert.deepEqual(preview, { again: 1, hard: 30, ok: 30, easy: 30 });
  const good = scheduleReview(state, 89, 3, 1091, 1);
  assert.equal(good.interval, preview.ok);
  assert.equal(Math.round(good.next.stability), 189);
  assert.ok(scheduleReview(state, 89, 2, 1091, 1).next.stability < good.next.stability);
});

test('caps apply after spreading, counting the current review', () => {
  for (const id of [1, 42, 1091]) {
    for (const [index, limit] of [30, 30, 90, 90, 180, 180, 365].entries()) {
      const days = scheduledDays(500, id, index + 1);
      assert.ok(days <= limit);
      if (limit < 365) assert.equal(days, limit);
      else assert.ok(days > 340);
    }
  }
});

test('short intervals stay short and mature previews include the saved spread', () => {
  assert.equal(previewIntervals(null, 0, 1, 0).ok, 3);
  const state = review(null, 0, 4);
  assert.equal(previewIntervals(state, 89, 1091, 7).ok, scheduleReview(state, 89, 3, 1091, 7).interval);
  assert.equal(scheduleReview(state, 89, 1, 1091, 7).interval, 1);
});
