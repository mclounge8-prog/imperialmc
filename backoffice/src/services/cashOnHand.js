import { pool } from '../db.js';
import { shiftExpectedCash } from './cashDrawer.js';

let schemaReady = null;

export function ensureCashDrawerSchema() {
  if (!schemaReady) {
    schemaReady = (async () => {
      await pool.query(
        `ALTER TABLE cash_movements
         ADD COLUMN IF NOT EXISTS affects_shift BOOLEAN NOT NULL DEFAULT true`
      );
      await pool.query(
        `ALTER TABLE cash_movements
         ADD COLUMN IF NOT EXISTS affects_drawer BOOLEAN NOT NULL DEFAULT true`
      );
    })().catch((err) => {
      schemaReady = null;
      throw err;
    });
  }
  return schemaReady;
}

/**
 * Наличка по открытой смене: утро (неизъятое с прошлого закрытия) + продажи
 * наличными + внесения − инкассации. Закрытая смена — 0.
 */
export async function fetchCashOnHand(venueId = null) {
  await ensureCashDrawerSchema();
  const params = [];
  const venueFilter = venueId ? (params.push(venueId), 'WHERE v.id = $1') : '';
  const { rows } = await pool.query(
    `SELECT
       v.id AS venue_id,
       v.name AS venue_name,
       s.id AS shift_id,
       COALESCE(s.opening_cash, 0) AS opening_cash,
       COALESCE((
         SELECT SUM(rp.amount)
         FROM receipt_payments rp
         JOIN receipts r ON r.id = rp.receipt_id
         WHERE r.shift_id = s.id AND r.status = 'paid' AND rp.method = 'cash'
       ), 0) AS cash_sales,
       COALESCE((
         SELECT SUM(amount) FROM cash_movements
         WHERE shift_id = s.id AND type = 'deposit'
       ), 0) AS deposits,
       COALESCE((
         SELECT SUM(amount) FROM cash_movements
         WHERE shift_id = s.id AND type = 'withdrawal'
       ), 0) AS withdrawals
     FROM venues v
     LEFT JOIN shifts s ON s.venue_id = v.id AND s.status = 'open'
     ${venueFilter}
     ORDER BY v.name`,
    params
  );

  const venues = rows.map((row) => {
    const hasOpenShift = Boolean(row.shift_id);
    const expectedCash = hasOpenShift
      ? shiftExpectedCash({
          openingCash: row.opening_cash,
          cashSales: row.cash_sales,
          deposits: row.deposits,
          shiftWithdrawals: row.withdrawals,
        })
      : 0;
    return {
      venueId: row.venue_id,
      venueName: row.venue_name,
      expectedCash,
      drawerCash: expectedCash,
      hasOpenShift,
      shiftId: row.shift_id || null,
    };
  });

  const total = shiftExpectedCash({
    openingCash: 0,
    cashSales: venues.reduce((sum, venue) => sum + venue.expectedCash, 0),
    deposits: 0,
    shiftWithdrawals: 0,
  });
  return { total, venues };
}
