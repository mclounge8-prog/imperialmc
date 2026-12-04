// Два разных остатка наличных.
//
// Счётчик смены — то, с чем открывают и закрывают смену. Открытие с нулём
// его не наполняет прошлыми деньгами. Инкассация среди дня его не уменьшает
// и на АТОЛ не уходит.
//
// Ящик — деньги, которые физически лежат, включая незабранный остаток
// прошлых смен. Инкассация вычитается только отсюда.

export function roundMoney(value) {
  return Math.round(Number(value) * 100) / 100;
}

export function shiftExpectedCash({ openingCash = 0, cashSales = 0, deposits = 0, shiftWithdrawals = 0 } = {}) {
  return roundMoney(
    Number(openingCash) + Number(cashSales) + Number(deposits) - Number(shiftWithdrawals)
  );
}

export function drawerBalance({ cashSales = 0, deposits = 0, drawerWithdrawals = 0 } = {}) {
  return roundMoney(Number(cashSales) + Number(deposits) - Number(drawerWithdrawals));
}
