import test from 'node:test';
import assert from 'node:assert/strict';
import { isFiscalPortBusy } from './fiscalPort.ts';

test('port busy is a handoff, not a cash failure', () => {
  assert.equal(isFiscalPortBusy('Порт занят'), true);
  assert.equal(isFiscalPortBusy('Ошибка: Порт занят другим приложением'), true);
  assert.equal(isFiscalPortBusy('The port is busy'), true);
});

test('an unreachable register stays a real error', () => {
  assert.equal(isFiscalPortBusy('Порт недоступен'), false);
  assert.equal(isFiscalPortBusy('Нет связи'), false);
  assert.equal(isFiscalPortBusy(''), false);
});
