import test from 'node:test';
import assert from 'node:assert/strict';
import { isFiscalPortBusy, isFiscalPortUnavailable } from './fiscalPort.ts';

test('port busy is a handoff, not a cash failure', () => {
  assert.equal(isFiscalPortBusy('Порт занят'), true);
  assert.equal(isFiscalPortBusy('Ошибка: Порт занят другим приложением'), true);
  assert.equal(isFiscalPortBusy('The port is busy'), true);
});

test('an unreachable register is not the same as a busy port', () => {
  assert.equal(isFiscalPortBusy('Порт недоступен'), false);
  assert.equal(isFiscalPortUnavailable('Порт недоступен'), true);
  assert.equal(isFiscalPortUnavailable('Порт занят'), false);
  assert.equal(isFiscalPortBusy('Нет связи'), false);
  assert.equal(isFiscalPortUnavailable(''), false);
});
