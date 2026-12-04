import { pool } from '../db.js';
import { drawerBalance } from './cashDrawer.js';

let schemaReady = null;

/** Колонки, которыми инкассация отделена от счётчика смены. */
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
      // Возврат чужого чека уже убирает продажу из оплаченных. Повторно из ящика её не вычитаем.
      await pool.query(
        `UPDATE cash_movements
         SET affects_drawer = false
         WHERE type = 'withdrawal'
           AND affects_drawer = true
           AND comment LIKE 'Возврат чека #%'`
      );
    })().catch((err) => {
      schemaReady = null;
      throw err;
    });
  }
  return schemaReady;
}

const DRAWER_FROM = `
  FROM venues v
  LEFT JOIN (
    SELECT r.venue_id, SUM(rp.amount) AS sales
    FROM receipt_payments rp
    JOIN receipts r ON r.id = rp.receipt_id
    WHERE r.status = 'paid' AND rp.method = 'cash'
    GROUP BY r.venue_id
  ) cash ON cash.venue_id = v.id
  LEFT JOIN (
    SELECT venue_id, SUM(amount) AS deposits
    FROM cash_movements
    WHERE type = 'deposit'
    GROUP BY venue_id
  ) dep ON dep.venue_id = v.id
  LEFT JOIN (
    SELECT venue_id, SUM(amount) AS withdrawals
    FROM cash_movements
    WHERE type = 'withdrawal' AND affects_drawer
    GROUP BY venue_id
  ) wd ON wd.venue_id = v.id
`;

function mapDrawerRow(row) {
  const drawerCash = drawerBalance({
    cashSales: row.cash_sales,
    deposits: row.deposits,
    drawerWithdrawals: row.drawer_withdrawals,
  });
  return {
    venueId: row.venue_id,
    venueName: row.venue_name,
    drawerCash,
    // Поле, которое уже читает виджет «Наличка»: это деньги в ящике, не счётчик смены.
    expectedCash: drawerCash,
    hasOpenShift: Boolean(row.shift_id),
    shiftId: row.shift_id || null,
  };
}

/**
 * Деньги в ящике по заведениям, включая незабранный остаток закрытых смен.
 * Открытие смены с нулём этот остаток не обнуляет.
 */
export async function fetchCashOnHand(venueId = null) {
  await ensureCashDrawerSchema();
  const params = [];
  const venueFilter = venueId ? (params.push(venueId), 'WHERE v.id = $1') : '';
  const { rows } = await pool.query(
    `SELECT
       v.id AS venue_id,
       v.name AS venue_name,
       (
         SELECT s.id FROM shifts s
         WHERE s.venue_id = v.id AND s.status = 'open'
         LIMIT 1
       ) AS shift_id,
       COALESCE(cash.sales, 0) AS cash_sales,
       COALESCE(dep.deposits, 0) AS deposits,
       COALESCE(wd.withdrawals, 0) AS drawer_withdrawals
     ${DRAWER_FROM}
     ${venueFilter}
     ORDER BY v.name`,
    params
  );
  const venues = rows.map(mapDrawerRow);
  const total = drawerBalance({
    cashSales: venues.reduce((sum, v) => sum + v.drawerCash, 0),
    deposits: 0,
    drawerWithdrawals: 0,
  });
  return { total, venues };
}

export async function fetchVenueDrawerCash(venueId) {
  await ensureCashDrawerSchema();
  const { rows } = await pool.query(
    `SELECT
       COALESCE((
         SELECT SUM(rp.amount)
         FROM receipt_payments rp
         JOIN receipts r ON r.id = rp.receipt_id
         WHERE r.venue_id = $1 AND r.status = 'paid' AND rp.method = 'cash'
       ), 0) AS cash_sales,
       COALESCE((
         SELECT SUM(amount) FROM cash_movements
         WHERE venue_id = $1 AND type = 'deposit'
       ), 0) AS deposits,
       COALESCE((
         SELECT SUM(amount) FROM cash_movements
         WHERE venue_id = $1 AND type = 'withdrawal' AND affects_drawer
       ), 0) AS drawer_withdrawals`,
    [venueId]
  );
  const row = rows[0] || {};
  return drawerBalance({
    cashSales: row.cash_sales,
    deposits: row.deposits,
    drawerWithdrawals: row.drawer_withdrawals,
  });
}
