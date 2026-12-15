import test from 'node:test';
import assert from 'node:assert/strict';
import { cashSinceOpen } from './cashCounters.ts';

test('morning cash stays out of the since-open counter', () => {
  assert.equal(cashSinceOpen({ cashSales: 0, deposits: 0, withdrawals: 0 }), 0);
  assert.equal(cashSinceOpen({ cashSales: 2000, deposits: 100, withdrawals: 1000 }), 1100);
});

test('a collection larger than this shift sales does not show a negative since-open figure', () => {
  assert.equal(cashSinceOpen({ cashSales: 0, deposits: 0, withdrawals: 1000 }), 0);
  assert.equal(cashSinceOpen({ cashSales: 500, deposits: 0, withdrawals: 1000 }), 0);
});
