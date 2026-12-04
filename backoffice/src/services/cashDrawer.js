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

// При закрытии на АТОЛ уходит только наличка, которая реально ушла в ФН:
// пробитые и стоящие в очереди чеки минус такие же возвраты.
// Утро, инкассации, внесения и удержанные чеки сюда не входят.
export function fnCashToWithdraw({ sentSalesCash = 0, sentReturnCash = 0 } = {}) {
  const net = roundMoney(Number(sentSalesCash) - Number(sentReturnCash));
  return net > 0.009 ? net : 0;
}

export async function loadFnCashToWithdraw(client, shiftId) {
  const { rows } = await client.query(
    `WITH shift AS (
       SELECT id, venue_id, opened_at FROM shifts WHERE id = $1
     ),
     latest AS (
       SELECT DISTINCT ON (j.receipt_id, j.type)
              j.receipt_id, j.type, j.status, j.created_at
       FROM fiscal_jobs j
       JOIN shift s ON s.venue_id = j.venue_id
       WHERE j.type IN ('receipt', 'receipt_return')
         AND j.receipt_id IS NOT NULL
       ORDER BY j.receipt_id, j.type, j.id DESC
     )
     SELECT
       COALESCE(SUM(pay.cash) FILTER (
         WHERE latest.type = 'receipt'
           AND r.shift_id = shift.id
           AND latest.status IN ('pending', 'in_progress', 'done')
       ), 0) AS sales_cash,
       COALESCE(SUM(pay.cash) FILTER (
         WHERE latest.type = 'receipt_return'
           AND latest.status IN ('pending', 'in_progress', 'done')
           AND (
             r.shift_id = shift.id
             OR latest.created_at >= shift.opened_at
           )
       ), 0) AS return_cash
     FROM latest
     JOIN shift ON true
     JOIN receipts r ON r.id = latest.receipt_id
     JOIN LATERAL (
       SELECT COALESCE(SUM(amount), 0) AS cash
       FROM receipt_payments
       WHERE receipt_id = r.id AND method = 'cash'
     ) pay ON true`,
    [shiftId]
  );
  return fnCashToWithdraw({
    sentSalesCash: rows[0]?.sales_cash,
    sentReturnCash: rows[0]?.return_cash,
  });
}
