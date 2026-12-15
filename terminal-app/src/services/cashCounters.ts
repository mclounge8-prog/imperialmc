export type ShiftCashParts = {
  cashSales?: number;
  deposits?: number;
  withdrawals?: number;
};

/** Наличка, появившаяся с открытия: продажи и внесения минус инкассации.
 *  Утренний остаток сюда не входит. Ниже нуля не показываем: лишняя
 *  инкассация списывается с «Сейчас в кассе», где лежит утро. */
export function cashSinceOpen(cash: ShiftCashParts): number {
  const net =
    Number(cash.cashSales || 0) + Number(cash.deposits || 0) - Number(cash.withdrawals || 0);
  return Math.max(0, Math.round(net * 100) / 100);
}
