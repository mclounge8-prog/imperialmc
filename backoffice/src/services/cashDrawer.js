// Наш счётчик наличных, не касса АТОЛ.
// Утром вводят сумму, которую не забрали в конце прошлой смены.
// Дальше: это утро + наличные продажи смены + внесения − инкассации.

export function roundMoney(value) {
  return Math.round(Number(value) * 100) / 100;
}

export function shiftExpectedCash({
  openingCash = 0,
  cashSales = 0,
  deposits = 0,
  shiftWithdrawals = 0,
} = {}) {
  return roundMoney(
    Number(openingCash) + Number(cashSales) + Number(deposits) - Number(shiftWithdrawals)
  );
}
