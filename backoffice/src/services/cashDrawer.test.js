import test from 'node:test';
import assert from 'node:assert/strict';
import { shiftExpectedCash } from './cashDrawer.js';

test('the morning amount is the cash left overnight, and a collection comes off that counter', () => {
  assert.equal(
    shiftExpectedCash({ openingCash: 2750, cashSales: 1710, deposits: 0, shiftWithdrawals: 0 }),
    4460
  );
  assert.equal(
    shiftExpectedCash({ openingCash: 2750, cashSales: 1710, deposits: 0, shiftWithdrawals: 2860 }),
    1600
  );
});

test('a deposit increases the same counter', () => {
  assert.equal(
    shiftExpectedCash({ openingCash: 1000, cashSales: 500, deposits: 200, shiftWithdrawals: 0 }),
    1700
  );
});
