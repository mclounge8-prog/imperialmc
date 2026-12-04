import test from 'node:test';
import assert from 'node:assert/strict';
import { drawerBalance, shiftExpectedCash } from './cashDrawer.js';

test('uncollected cash from earlier shifts stays in the drawer when the shift opens at zero', () => {
  const counter = shiftExpectedCash({ openingCash: 0, cashSales: 1000, deposits: 0, shiftWithdrawals: 0 });
  const drawer = drawerBalance({ cashSales: 5000, deposits: 0, drawerWithdrawals: 0 });
  assert.equal(counter, 1000);
  assert.equal(drawer, 5000);
});

test('a collection reduces the drawer and leaves the shift counter', () => {
  const counter = shiftExpectedCash({ openingCash: 0, cashSales: 1000, deposits: 0, shiftWithdrawals: 0 });
  const drawer = drawerBalance({ cashSales: 5000, deposits: 0, drawerWithdrawals: 5000 });
  assert.equal(counter, 1000);
  assert.equal(drawer, 0);
});

test('a deposit still increases both the shift counter and the drawer', () => {
  assert.equal(
    shiftExpectedCash({ openingCash: 0, cashSales: 1000, deposits: 200, shiftWithdrawals: 0 }),
    1200
  );
  assert.equal(drawerBalance({ cashSales: 1000, deposits: 200, drawerWithdrawals: 0 }), 1200);
});

test('an older collection still reduces the shift counter it was posted against', () => {
  assert.equal(
    shiftExpectedCash({ openingCash: 0, cashSales: 1000, deposits: 0, shiftWithdrawals: 400 }),
    600
  );
});

test('a refund of another shift hits the counter once and is not taken from the drawer again', () => {
  const counter = shiftExpectedCash({ openingCash: 0, cashSales: 0, deposits: 0, shiftWithdrawals: 500 });
  const drawer = drawerBalance({ cashSales: 0, deposits: 0, drawerWithdrawals: 0 });
  assert.equal(counter, -500);
  assert.equal(drawer, 0);
});
