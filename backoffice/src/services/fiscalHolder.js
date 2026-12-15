import { pool } from '../db.js';

/** Пока планшет опрашивает очередь, другие устройства этой точки кассу не открывают. */
export const FISCAL_HOLDER_TTL_SECONDS = 90;

let schemaReady = null;

export async function ensureFiscalHolderSchema() {
  if (!schemaReady) {
    schemaReady = pool.query(
      `CREATE TABLE IF NOT EXISTS venue_fiscal_holders (
         venue_id INTEGER PRIMARY KEY REFERENCES venues(id) ON DELETE CASCADE,
         device_id INTEGER NOT NULL REFERENCES devices(id) ON DELETE CASCADE,
         held_until TIMESTAMPTZ NOT NULL
       )`
    );
  }
  await schemaReady;
}

/**
 * Планшет становится тем, кто печатает на кассе, если место свободно
 * или его уже держит он сам. Чужое живое удержание не перебивается.
 * @returns {Promise<boolean>}
 */
export async function claimFiscalHolder(client, venueId, deviceId) {
  await ensureFiscalHolderSchema();
  const { rows } = await client.query(
    `INSERT INTO venue_fiscal_holders (venue_id, device_id, held_until)
     VALUES ($1, $2, now() + ($3 * interval '1 second'))
     ON CONFLICT (venue_id) DO UPDATE
       SET device_id = EXCLUDED.device_id,
           held_until = EXCLUDED.held_until
       WHERE venue_fiscal_holders.device_id = EXCLUDED.device_id
          OR venue_fiscal_holders.held_until < now()
     RETURNING device_id`,
    [venueId, deviceId, FISCAL_HOLDER_TTL_SECONDS]
  );
  return rows.length > 0;
}

export async function releaseFiscalHolder(venueId, deviceId) {
  await ensureFiscalHolderSchema();
  await pool.query(
    `DELETE FROM venue_fiscal_holders WHERE venue_id = $1 AND device_id = $2`,
    [venueId, deviceId]
  );
}
