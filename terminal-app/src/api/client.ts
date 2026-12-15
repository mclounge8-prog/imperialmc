import { emitStaffUnauthorized } from '../services/authSession';

// Домен реального сервера. Вынести в конфиг окружения, когда появится
// отдельный dev/staging контур — пока прод один, хардкодим осознанно.
export const API_BASE_URL = 'https://imperial-mc.online';

export type StaffLoginResponse = {
  token: string;
  staff: {
    id: number;
    name: string;
    role: string;
  };
};

type ApiErrorBody = {
  error?: string;
  code?: string;
  expectedCash?: number;
  countedCash?: number;
};

export class ApiRequestError extends Error {
  code?: string;
  expectedCash?: number;
  countedCash?: number;
  status: number;

  constructor(
    message: string,
    opts: { status: number; code?: string; expectedCash?: number; countedCash?: number } 
  ) {
    super(message);
    this.name = 'ApiRequestError';
    this.status = opts.status;
    this.code = opts.code;
    this.expectedCash = opts.expectedCash;
    this.countedCash = opts.countedCash;
  }
}

async function parseJsonResponse(response: Response): Promise<unknown> {
  const text = await response.text();
  try {
    return text ? JSON.parse(text) : {};
  } catch {
    throw new Error(
      `Сервер вернул не-JSON ответ (статус ${response.status}): ${text.slice(0, 200)}`
    );
  }
}

export async function loginWithPin(pin: string, deviceToken: string): Promise<StaffLoginResponse> {
  const response = await fetch(`${API_BASE_URL}/api/staff/login`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${deviceToken}`,
    },
    body: JSON.stringify({ pin }),
  });

  const data = await parseJsonResponse(response);

  if (!response.ok) {
    const message = (data as ApiErrorBody).error || 'Не удалось войти';
    throw new Error(message);
  }

  return data as StaffLoginResponse;
}

export type DeviceStatus = {
  active: boolean;
  kind?: 'staff' | 'kiosk';
  kitchenEnabled?: boolean;
  venue: {
    id: number;
    name: string;
    precheckEnabled?: boolean;
    tobaccoAccountingEnabled?: boolean;
    tobaccoToleranceG?: number;
    kioskEnabled?: boolean;
    cashlessDiscountPercent?: number;
    qrImageUrl?: string;
  } | null;
};

export async function registerDevice(
  code: string,
  kind: 'staff' | 'kiosk' = 'staff'
): Promise<{ token: string }> {
  const response = await fetch(`${API_BASE_URL}/api/devices/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ code, kind }),
  });

  const data = await parseJsonResponse(response);

  if (!response.ok) {
    const message = (data as ApiErrorBody).error || 'Не удалось зарегистрировать устройство';
    throw new Error(message);
  }

  return data as { token: string };
}

export async function fetchDeviceStatus(token: string): Promise<DeviceStatus> {
  const response = await fetch(`${API_BASE_URL}/api/devices/me`, {
    headers: { Authorization: `Bearer ${token}` },
  });

  const data = await parseJsonResponse(response);

  if (!response.ok) {
    const message = (data as ApiErrorBody).error || 'Не удалось получить статус устройства';
    const error = new Error(message) as Error & { status?: number };
    error.status = response.status;
    throw error;
  }

  return data as DeviceStatus;
}

export type VenueInfo = {
  id: number;
  name: string;
};

export type VenuesResponse = {
  venues: VenueInfo[];
};

export type TableStatus = 'free' | 'occupied' | 'dirty';

export type TableSize = 'small' | 'medium' | 'large';

export type TableInfo = {
  id: number;
  name: string;
  capacity: number;
  status: TableStatus;
  posX: number;
  posY: number;
  /** Preset tile size; terminal scales the whole floor plan to fit the screen. */
  size: TableSize;
  width: number;
  height: number;
};

export type Zone = {
  id: number;
  name: string;
  tables: TableInfo[];
};

export type TablesResponse = {
  zones: Zone[];
};

export type ModifierOption = {
  modifierId: number;
  name: string;
  price: number;
  isDefault: boolean;
  qty: number;
  unit: string | null;
  sortOrder?: number;
};

// Группа модификаторов позиции меню. id === null — синтетическая группа
// "Состав" (обычные ингредиенты без ограничения выбора); группы с id —
// настоящие ограничения (напр. "Лаваш" — ровно 1 вариант из maxSelect).
export type ModifierGroup = {
  id: number | null;
  name: string;
  minSelect: number;
  maxSelect: number | null;
  options: ModifierOption[];
};

export type MenuItem = {
  id: number;
  name: string;
  price: number;
  imageUrl: string | null;
  /** Бокал или стакан. Не модификатор: снять галочкой нельзя. */
  serveIn?: string | null;
  modifierGroups: ModifierGroup[];
};

export type MenuCategory = {
  id: number;
  name: string;
  icon: string | null;
  parentId?: number | null;
  items: MenuItem[];
  children?: MenuCategory[];
};

export type MenuResponse = {
  categories: MenuCategory[];
  uncategorized: MenuItem[];
};

// Снапшот одного выбранного модификатора КОНКРЕТНОЙ позиции заказа (что
// реально выбрано при добавлении — не общий каталог, не рецептура блюда)
export type OrderItemModifier = {
  modifierId: number | null;
  name: string;
  price: number;
  qty: number;
  unit: string | null;
};

export type OrderItem = {
  id: number;
  menuItemId: number | null;
  name: string;
  price: number;
  qty: number;
  lineTotal: number;
  serveIn?: string | null;
  /** Официант отметил, что позицию уже отдали. */
  served?: boolean;
  modifiers: OrderItemModifier[];
};

export type DiscountPercent = 0 | 10 | 15 | 20 | 25 | 100;

export type OrderGuest = {
  id: number;
  label: string;
  items: OrderItem[];
  /** Сумма позиций без скидки */
  subtotal?: number;
  discountPercent?: DiscountPercent | number;
  discountAmount?: number;
  /** К оплате с учётом скидки гостя */
  total: number;
  precheckPrintedAt?: string | null;
  precheckPrintedByName?: string | null;
};

export type OrderStatus = 'open' | 'paid' | 'cancelled';

export type Order = {
  id: number;
  status: OrderStatus;
  venueId?: number | null;
  precheckEnabled?: boolean;
  /** Включена ли у заведения отметка «отдано» в чеке. */
  servedMarksEnabled?: boolean;
  table: { id: number; name: string } | null;
  guests: OrderGuest[];
  total: number;
};

type OrderEnvelope = { order: Order };

let fiscalDeviceToken: string | null = null;

export function setFiscalDeviceToken(token: string | null): void {
  fiscalDeviceToken = token || null;
}

function fiscalDeviceHeaders(): Record<string, string> {
  return fiscalDeviceToken ? { 'X-Device-Token': fiscalDeviceToken } : {};
}

async function authorizedRequest<T>(
  path: string,
  token: string,
  options: { method?: string; body?: unknown; headers?: Record<string, string> } = {}
): Promise<T> {
  const response = await fetch(`${API_BASE_URL}${path}`, {
    method: options.method || 'GET',
    headers: {
      Authorization: `Bearer ${token}`,
      ...(options.headers || {}),
      ...(options.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
    },
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });

  const data = await parseJsonResponse(response);

  if (!response.ok) {
    const body = data as ApiErrorBody;
    const message = body.error || 'Ошибка запроса';
    if (response.status === 401) {
      emitStaffUnauthorized(message);
      throw new ApiRequestError(
        message === 'Не авторизован'
          ? 'Сессия истекла — войдите по PIN снова'
          : message,
        {
          status: response.status,
          code: body.code || 'UNAUTHORIZED',
          expectedCash: body.expectedCash,
          countedCash: body.countedCash,
        }
      );
    }
    throw new ApiRequestError(message, {
      status: response.status,
      code: body.code,
      expectedCash: body.expectedCash,
      countedCash: body.countedCash,
    });
  }

  return data as T;
}

export function fetchVenues(token: string): Promise<VenuesResponse> {
  return authorizedRequest<VenuesResponse>('/api/venues', token);
}

export function fetchTables(venueId: number, token: string): Promise<TablesResponse> {
  return authorizedRequest<TablesResponse>(`/api/tables?venueId=${venueId}`, token);
}

export function fetchMenu(venueId: number, token: string): Promise<MenuResponse> {
  return authorizedRequest<MenuResponse>(`/api/menu?venueId=${venueId}`, token);
}

export async function getOrCreateTableOrder(tableId: number, token: string): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(`/api/tables/${tableId}/order`, token);
  return order;
}

export async function fetchOrderById(orderId: number, token: string): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(`/api/orders/${orderId}`, token);
  return order;
}

export type OpenOrderSummary = {
  id: number;
  tableId: number | null;
  tableName: string | null;
  total: number;
};

export type OpenOrdersResponse = {
  orders: OpenOrderSummary[];
};

export function fetchOpenOrders(venueId: number, token: string): Promise<OpenOrdersResponse> {
  return authorizedRequest<OpenOrdersResponse>(`/api/orders/open?venueId=${venueId}`, token);
}

export async function createQuickOrder(venueId: number, token: string): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>('/api/orders/quick', token, {
    method: 'POST',
    body: { venue_id: venueId },
  });
  return order;
}

export async function addGuest(orderId: number, token: string): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(`/api/orders/${orderId}/guests`, token, {
    method: 'POST',
    body: {},
  });
  return order;
}

export async function addOrderItem(
  orderId: number,
  menuItemId: number,
  guestId: number,
  token: string,
  modifierIds?: number[]
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(`/api/orders/${orderId}/items`, token, {
    method: 'POST',
    body: {
      menu_item_id: menuItemId,
      guest_id: guestId,
      ...(modifierIds !== undefined ? { modifier_ids: modifierIds } : {}),
    },
  });
  return order;
}

export async function updateOrderItemModifiers(
  orderId: number,
  itemId: number,
  modifierIds: number[],
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/items/${itemId}/modifiers`,
    token,
    { method: 'PUT', body: { modifier_ids: modifierIds } }
  );
  return order;
}

export async function moveOrderItem(
  orderId: number,
  itemId: number,
  guestId: number,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/items/${itemId}/guest`,
    token,
    { method: 'PUT', body: { guest_id: guestId } }
  );
  return order;
}

export async function removeOrderItem(
  orderId: number,
  itemId: number,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/items/${itemId}`,
    token,
    { method: 'DELETE' }
  );
  return order;
}

export type PaymentMethod = 'cash' | 'card' | 'qr';

export async function payGuest(
  orderId: number,
  guestId: number,
  method: PaymentMethod,
  amount: number,
  token: string
): Promise<Order> {
  const body: {
    payments: { method: PaymentMethod; amount: number }[];
  } = {
    payments: amount > 0.009 ? [{ method, amount }] : [],
  };
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/guests/${guestId}/pay`,
    token,
    { method: 'POST', body }
  );
  return order;
}

export async function setGuestDiscount(
  orderId: number,
  guestId: number,
  discountPercent: DiscountPercent,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/guests/${guestId}/discount`,
    token,
    { method: 'POST', body: { discount_percent: discountPercent } }
  );
  return order;
}

export async function cancelGuest(
  orderId: number,
  guestId: number,
  token: string,
  comment?: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/guests/${guestId}/cancel`,
    token,
    { method: 'POST', body: { comment: comment || undefined } }
  );
  return order;
}

export async function cancelGuestPrecheck(
  orderId: number,
  guestId: number,
  token: string,
  comment: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/guests/${guestId}/precheck-cancel`,
    token,
    { method: 'POST', body: { comment } }
  );
  return order;
}

export async function printGuestPrecheck(
  orderId: number,
  guestId: number,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/guests/${guestId}/precheck`,
    token,
    { method: 'POST', body: {} }
  );
  return order;
}

export async function setOrderItemServed(
  orderId: number,
  itemId: number,
  served: boolean,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/items/${itemId}/served`,
    token,
    { method: 'PUT', body: { served } }
  );
  return order;
}

export async function deleteOrderItemFully(
  orderId: number,
  itemId: number,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(
    `/api/orders/${orderId}/items/${itemId}/full`,
    token,
    { method: 'DELETE' }
  );
  return order;
}

export async function transferOrderTable(
  orderId: number,
  tableId: number,
  token: string
): Promise<Order> {
  const { order } = await authorizedRequest<OrderEnvelope>(`/api/orders/${orderId}/table`, token, {
    method: 'PUT',
    body: { table_id: tableId },
  });
  return order;
}

/* ---------- Оплаченные чеки (переключатель на экране столов) ---------- */

export type PaidReceiptSummary = {
  id: number;
  tableName: string | null;
  guestLabel: string | null;
  staffName: string | null;
  total: number;
  closedAt: string;
  status?: 'paid' | 'refunded' | string;
};

export type ReceiptDetailItemModifier = {
  modifierId: number | null;
  name: string;
  price: number;
};

export type ReceiptDetailItem = {
  id: number;
  menuItemId: number | null;
  name: string;
  price: number;
  qty: number;
  lineTotal: number;
  modifiers: ReceiptDetailItemModifier[];
  // Сравнение с текущим составом позиции меню по умолчанию — что убрали,
  // что докупили сверху в этом конкретном чеке
  removed: string[];
  added: string[];
};

export type ReceiptPayment = {
  method: 'cash' | 'card' | 'other' | string;
  amount: number;
};

export type PaidReceiptDetail = {
  id: number;
  tableName: string | null;
  guestLabel: string | null;
  staffName: string | null;
  total: number;
  closedAt: string;
  status: string;
  refundedAt?: string | null;
  refundedByName?: string | null;
  fiscalStatus?: string | null;
  fiscalDocNumber?: number | null;
  payments: ReceiptPayment[];
  items: ReceiptDetailItem[];
};

export async function fetchPaidReceipts(venueId: number, token: string): Promise<PaidReceiptSummary[]> {
  const { receipts } = await authorizedRequest<{ receipts: PaidReceiptSummary[] }>(
    `/api/receipts?venueId=${venueId}`,
    token
  );
  return receipts;
}

export async function fetchPaidReceiptDetail(id: number, token: string): Promise<PaidReceiptDetail> {
  const { receipt } = await authorizedRequest<{ receipt: PaidReceiptDetail }>(`/api/receipts/${id}`, token);
  return receipt;
}

export async function refundPaidReceipt(id: number, token: string): Promise<PaidReceiptDetail> {
  const { receipt } = await authorizedRequest<{ receipt: PaidReceiptDetail }>(
    `/api/receipts/${id}/refund`,
    token,
    { method: 'POST' }
  );
  return receipt;
}

export async function printPaidReceiptCopy(
  id: number,
  token: string
): Promise<{ ok: boolean; jobId: number }> {
  return authorizedRequest<{ ok: boolean; jobId: number }>(`/api/receipts/${id}/print-copy`, token, {
    method: 'POST',
  });
}

/* ---------- Смены (открытие/закрытие, X-отчёт, чеки смены) ---------- */

export type PaymentBreakdown = {
  cash: number;
  card: number;
  other: number;
  qr?: number;
};

export type ShiftCash = {
  openingCash: number;
  cashSales: number;
  deposits: number;
  withdrawals: number;
  expectedCash: number;
  countedCash: number | null;
  difference: number | null;
};

export type Shift = {
  id: number;
  venueId: number;
  status: 'open' | 'closed';
  openedAt: string;
  openedByName: string | null;
  closedAt: string | null;
  closedByName: string | null;
  openingCash: number;
  closingCash: number | null;
  receiptsCount: number;
  guestsCount: number;
  revenueTotal: number;
  avgCheck: number;
  paymentBreakdown: PaymentBreakdown;
  cash: ShiftCash;
};

export type ShiftReceipt = {
  id: number;
  tableName: string | null;
  guestLabel: string | null;
  staffName: string | null;
  status: 'paid' | 'cancelled';
  total: number;
  closedAt: string;
  paymentMethods: string[];
};

export async function fetchCurrentShift(venueId: number, token: string): Promise<Shift | null> {
  const { shift } = await authorizedRequest<{ shift: Shift | null }>(
    `/api/shifts/current?venueId=${venueId}`,
    token
  );
  return shift;
}

export async function openShift(
  venueId: number,
  token: string,
  openingCash = 0
): Promise<Shift> {
  const { shift } = await authorizedRequest<{ shift: Shift }>('/api/shifts/open', token, {
    method: 'POST',
    body: { venue_id: venueId, opening_cash: openingCash },
  });
  return shift;
}

export async function closeShift(
  venueId: number,
  token: string,
  closingCash: number,
  options?: { forcePin?: string; skipTobaccoCount?: boolean }
): Promise<Shift> {
  const { shift } = await authorizedRequest<{ shift: Shift }>('/api/shifts/close', token, {
    method: 'POST',
    body: {
      venue_id: venueId,
      closing_cash: closingCash,
      ...(options?.forcePin ? { force_pin: options.forcePin } : {}),
      ...(options?.skipTobaccoCount ? { skip_tobacco_count: true } : {}),
    },
  });
  return shift;
}

export type TobaccoTare = {
  id: number;
  brand: string;
  label: string;
  netContentG: number | null;
  tareWeightG: number;
  qty: number;
};

export type TobaccoCountLine = {
  tobaccoTareId: number | null;
  tareLabel: string;
  brand: string | null;
  tareWeightG: number;
  canQty: number;
  grossWeightParts: number[];
  grossWeightG: number;
  netWeightG: number;
};

export type TobaccoCount = {
  id: number;
  shiftId: number;
  countedAt: string;
  countedByName: string | null;
  totalNetG: number;
  withinTolerance: boolean;
  skipped: boolean;
  lines: TobaccoCountLine[];
};

export type TobaccoState = {
  enabled: boolean;
  toleranceG: number;
  shiftId: number | null;
  tares: TobaccoTare[];
  count: TobaccoCount | null;
};

export async function fetchTobaccoState(venueId: number, token: string): Promise<TobaccoState> {
  return authorizedRequest<TobaccoState>(`/api/tobacco/state?venueId=${venueId}`, token);
}

export type TobaccoTareMovementType = 'receipt' | 'writeoff';

export type TobaccoTareMovementLine = {
  tobaccoTareId: number;
  tareLabel: string;
  qty: number;
};

export type TobaccoTareMovement = {
  id: number;
  type: TobaccoTareMovementType;
  comment: string | null;
  staffName: string | null;
  createdAt: string;
  lines: TobaccoTareMovementLine[];
};

/** Приход / списание тары несколькими позициями. */
export async function createTobaccoTareMovement(
  venueId: number,
  token: string,
  payload: {
    type: TobaccoTareMovementType;
    lines: Array<{ tobaccoTareId: number; qty: number }>;
    comment?: string;
  }
): Promise<{ movement: TobaccoTareMovement; tares: TobaccoTare[] }> {
  return authorizedRequest('/api/tobacco/tare-movements', token, {
    method: 'POST',
    body: {
      venue_id: venueId,
      type: payload.type,
      lines: payload.lines,
      comment: payload.comment || null,
    },
  });
}

export type TobaccoStockWriteoff = {
  id: number;
  amountG: number;
  comment: string | null;
  staffName: string | null;
  createdAt: string;
};

/** Списание остатка табака (меласса) в граммах со склада точки. */
export async function createTobaccoStockWriteoff(
  venueId: number,
  token: string,
  payload: { amountG: number; comment?: string }
): Promise<{ writeoff: TobaccoStockWriteoff }> {
  return authorizedRequest('/api/tobacco/stock-writeoffs', token, {
    method: 'POST',
    body: {
      venue_id: venueId,
      amount_g: payload.amountG,
      comment: payload.comment || null,
    },
  });
}

export async function saveTobaccoCount(
  venueId: number,
  token: string,
  payload: {
    lines: Array<{ tobaccoTareId: number; canQty: number; grossWeightParts: number[] }>;
  }
): Promise<{
  count: TobaccoCount;
  summary: { totalNetG: number; withinTolerance: boolean; toleranceG: number };
}> {
  return authorizedRequest('/api/tobacco/count', token, {
    method: 'POST',
    body: { venue_id: venueId, lines: payload.lines },
  });
}

export type CashMovementType = 'deposit' | 'withdrawal';

export type CashMovement = {
  id: number;
  type: CashMovementType;
  amount: number;
  comment: string | null;
  staffName: string | null;
  createdAt: string;
};

export async function createCashMovement(
  venueId: number,
  token: string,
  type: CashMovementType,
  amount: number,
  comment?: string,
  options?: { fromFn?: boolean; declaredAmount?: number }
): Promise<{ movement: CashMovement; shift: Shift }> {
  return authorizedRequest<{ movement: CashMovement; shift: Shift }>(
    '/api/shifts/cash-movements',
    token,
    {
      method: 'POST',
      body: {
        venue_id: venueId,
        type,
        amount,
        comment: comment || null,
        from_fn: options?.fromFn === true,
        declared_amount: options?.declaredAmount,
      },
    }
  );
}

export async function fetchCashMovements(
  venueId: number,
  token: string
): Promise<{ shiftId: number | null; movements: CashMovement[] }> {
  const { shift, movements } = await authorizedRequest<{
    shift: { id: number } | null;
    movements: CashMovement[];
  }>(`/api/shifts/cash-movements?venueId=${venueId}`, token);
  return { shiftId: shift ? shift.id : null, movements };
}

export async function fetchShiftReceipts(
  venueId: number,
  token: string
): Promise<{ shiftId: number | null; receipts: ShiftReceipt[] }> {
  const { shift, receipts } = await authorizedRequest<{ shift: { id: number } | null; receipts: ShiftReceipt[] }>(
    `/api/shifts/receipts?venueId=${venueId}`,
    token
  );
  return { shiftId: shift ? shift.id : null, receipts };
}

// --- Фискализация через кассу АТОЛ (выполняется этим же планшетом,
// см. src/native/atol.ts и src/services/fiscalWorker.ts) ---

export type AtolSettings = {
  enabled: boolean;
  ipAddress?: string;
  ipPort?: number;
  model?: number | null;
  operatorName?: string | null;
};

export async function fetchAtolSettings(venueId: number, token: string): Promise<AtolSettings> {
  return authorizedRequest<AtolSettings>(`/api/fiscal/settings?venueId=${venueId}`, token);
}

export type FiscalJobType =
  | 'open_shift'
  | 'close_shift'
  | 'receipt'
  | 'receipt_return'
  | 'x_report'
  | 'cash_in'
  | 'cash_out';

export type FiscalJob = {
  id: number;
  type: FiscalJobType;
  receiptId: number | null;
  shiftId: number | null;
  payload: unknown;
  attempts: number;
  venueLastFiscalDocNumber?: number | null;
};

export async function fetchNextFiscalJob(venueId: number, token: string): Promise<FiscalJob | null> {
  const { job } = await authorizedRequest<{ job: FiscalJob | null }>(
    `/api/fiscal/jobs/next?venueId=${venueId}`,
    token,
    { headers: fiscalDeviceHeaders() }
  );
  return job;
}

export type FiscalJobResult = {
  success: boolean;
  release?: boolean;
  keepAttempts?: boolean;
  fiscalDocNumber?: number | null;
  fiscalSign?: string | null;
  fiscalDatetime?: string | null;
  error?: string;
};

export async function reportFiscalJobResult(
  jobId: number,
  token: string,
  result: FiscalJobResult
): Promise<void> {
  await authorizedRequest(`/api/fiscal/jobs/${jobId}/result`, token, {
    method: 'POST',
    body: result,
    headers: fiscalDeviceHeaders(),
  });
}

export type FiscalJobStatus = 'pending' | 'in_progress' | 'done' | 'error';

export type FiscalJobListItem = {
  id: number;
  type: FiscalJobType;
  status: FiscalJobStatus;
  receiptId: number | null;
  shiftId: number | null;
  attempts: number;
  lastError: string | null;
  fiscalDocNumber: number | null;
  fiscalSign: string | null;
  fiscalDatetime: string | null;
  createdAt: string;
  updatedAt: string;
};

export async function fetchFiscalJobs(
  venueId: number,
  token: string,
  limit = 30
): Promise<{ jobs: FiscalJobListItem[]; errorCount: number; pendingCount: number }> {
  return authorizedRequest<{ jobs: FiscalJobListItem[]; errorCount: number; pendingCount: number }>(
    `/api/fiscal/jobs?venueId=${venueId}&limit=${limit}`,
    token
  );
}

export async function retryFiscalJob(jobId: number, venueId: number, token: string): Promise<void> {
  await authorizedRequest(`/api/fiscal/jobs/${jobId}/retry?venueId=${venueId}`, token, {
    method: 'POST',
    body: {},
  });
}

export async function retryAllFiscalJobs(
  venueId: number,
  token: string,
  options?: { includeStuck?: boolean }
): Promise<{ retried: number }> {
  return authorizedRequest<{ ok: boolean; retried: number }>(
    `/api/fiscal/jobs/retry-all?venueId=${venueId}`,
    token,
    {
      method: 'POST',
      body: { includeStuck: Boolean(options?.includeStuck) },
    }
  );
}

export async function clearFiscalErrors(
  venueId: number,
  token: string
): Promise<{ cleared: number }> {
  return authorizedRequest<{ ok: boolean; cleared: number }>(
    `/api/fiscal/jobs/clear-errors?venueId=${venueId}`,
    token,
    { method: 'POST', body: {} }
  );
}

export async function deleteFiscalJob(jobId: number, venueId: number, token: string): Promise<void> {
  await authorizedRequest(`/api/fiscal/jobs/${jobId}?venueId=${venueId}`, token, {
    method: 'DELETE',
  });
}

export type KioskTicketStatus = 'new' | 'payment' | 'cooking' | 'ready' | 'issued' | 'cancelled';

export type KioskTicketModifier = {
  name: string;
  price: number;
  qty: number;
  unit: string | null;
  unitLabel: string | null;
};

export type KioskTicketItem = {
  id: number;
  name: string;
  qty: number;
  price: number;
  modifiers: KioskTicketModifier[];
};

export type KioskPaymentMethod = 'cash' | 'card' | 'qr';

export type KioskTicket = {
  id: number;
  number: number;
  status: KioskTicketStatus;
  guestName: string | null;
  comment: string | null;
  paymentMethod?: KioskPaymentMethod | null;
  paymentStatus?: 'unpaid' | 'paid';
  discountPercent?: number;
  subtotal?: number;
  orderId?: number | null;
  guestId?: number | null;
  total: number;
  createdAt: string;
  cookingAt: string | null;
  readyAt: string | null;
  issuedAt: string | null;
  cancelledAt: string | null;
  items: KioskTicketItem[];
};

export async function fetchKioskTickets(
  venueId: number,
  token: string
): Promise<{ tickets: KioskTicket[]; shiftOpen: boolean }> {
  return authorizedRequest(`/api/kiosk/tickets?venueId=${venueId}`, token);
}

export async function setKioskTicketStatus(
  ticketId: number,
  status: KioskTicketStatus,
  token: string
): Promise<{ ticket: KioskTicket }> {
  return authorizedRequest(`/api/kiosk/tickets/${ticketId}/status`, token, {
    method: 'POST',
    body: { status },
  });
}

export type KioskBootstrap = {
  active: boolean;
  kind: 'staff' | 'kiosk';
  venue: {
    id: number;
    name: string;
    kioskEnabled: boolean;
    cashlessDiscountPercent?: number;
    qrImageUrl?: string;
  } | null;
  shiftOpen: boolean;
  ready: boolean;
};

async function deviceRequest<T>(
  path: string,
  deviceToken: string,
  options: { method?: string; body?: unknown } = {}
): Promise<T> {
  const response = await fetch(`${API_BASE_URL}${path}`, {
    method: options.method || 'GET',
    headers: {
      Authorization: `Bearer ${deviceToken}`,
      ...(options.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
    },
    body: options.body !== undefined ? JSON.stringify(options.body) : undefined,
  });
  const data = await parseJsonResponse(response);
  if (!response.ok) {
    const body = data as ApiErrorBody;
    throw new ApiRequestError(body.error || 'Ошибка запроса', {
      status: response.status,
      code: body.code,
    });
  }
  return data as T;
}

export async function fetchKioskBootstrap(deviceToken: string): Promise<KioskBootstrap> {
  return deviceRequest('/api/kiosk/bootstrap', deviceToken);
}

export async function fetchKioskMenu(deviceToken: string): Promise<MenuResponse> {
  return deviceRequest('/api/kiosk/menu', deviceToken);
}

export async function createKioskTicket(
  deviceToken: string,
  items: { menuItemId: number; qty: number; modifierIds: number[] }[],
  paymentMethod: KioskPaymentMethod
): Promise<{ ticket: KioskTicket }> {
  return deviceRequest('/api/kiosk/tickets', deviceToken, {
    method: 'POST',
    body: { items, paymentMethod },
  });
}

export async function closeKioskTicket(
  ticketId: number,
  token: string
): Promise<{ ticket: KioskTicket }> {
  return authorizedRequest(`/api/kiosk/tickets/${ticketId}/close`, token, {
    method: 'POST',
    body: {},
  });
}

export async function fetchKioskTicket(
  deviceToken: string,
  ticketId: number
): Promise<{ ticket: KioskTicket }> {
  return deviceRequest(`/api/kiosk/tickets/${ticketId}`, deviceToken);
}

export async function fetchMyKioskTickets(
  deviceToken: string
): Promise<{ tickets: KioskTicket[] }> {
  return deviceRequest('/api/kiosk/mine', deviceToken);
}

export async function setDeviceKitchen(
  deviceToken: string,
  enabled: boolean
): Promise<{ kitchenEnabled: boolean }> {
  const response = await fetch(`${API_BASE_URL}/api/devices/kitchen`, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${deviceToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ enabled }),
  });
  const data = await parseJsonResponse(response);
  if (!response.ok) {
    const body = data as ApiErrorBody;
    throw new ApiRequestError(body.error || 'Не удалось переключить кухню', {
      status: response.status,
      code: body.code,
    });
  }
  return data as { kitchenEnabled: boolean };
}

export type KitchenModifier = { name: string; qty: number; unit: string | null };

export type KitchenTicketItem = {
  id: number;
  name: string;
  qty: number;
  ready: boolean;
  readyAt: string | null;
  serveIn?: string | null;
  modifiers: KitchenModifier[];
};

export type KitchenTicket = {
  id: number;
  orderId: number;
  guestId: number;
  guestLabel: string;
  tableId: number | null;
  tableName: string;
  status: 'new' | 'ready';
  createdAt: string;
  readyAt: string | null;
  items: KitchenTicketItem[];
};

export type KitchenBoard = {
  venueId: number;
  venueName: string;
  shiftOpen: boolean;
  zones: Zone[];
  tickets: KitchenTicket[];
};

export type KitchenBoardResponse = {
  venues: { id: number; name: string; shiftOpen: boolean }[];
  board: KitchenBoard | null;
};

async function publicKitchenRequest<T>(path: string, options: { method?: string } = {}): Promise<T> {
  const response = await fetch(`${API_BASE_URL}${path}`, { method: options.method || 'GET' });
  const data = await parseJsonResponse(response);
  if (!response.ok) {
    const body = data as ApiErrorBody;
    throw new ApiRequestError(body.error || 'Ошибка запроса', {
      status: response.status,
      code: body.code,
    });
  }
  return data as T;
}

export async function fetchKitchenBoard(venueId?: number): Promise<KitchenBoardResponse> {
  const query = venueId ? `?venueId=${venueId}` : '';
  return publicKitchenRequest(`/api/kitchen/board${query}`);
}

export async function markKitchenTicketReady(ticketId: number): Promise<{ ticket: { id: number; status: string } }> {
  return publicKitchenRequest(`/api/kitchen/tickets/${ticketId}/ready`, { method: 'POST' });
}

export async function markKitchenItemReady(itemId: number): Promise<{ item: { id: number; ready: boolean } }> {
  return publicKitchenRequest(`/api/kitchen/items/${itemId}/ready`, { method: 'POST' });
}

export async function fetchKitchenReady(
  venueId: number,
  token: string
): Promise<{ orderIds: number[]; tableIds: number[] }> {
  return authorizedRequest(`/api/kitchen/ready?venueId=${venueId}`, token);
}

export async function acknowledgeKitchenReady(
  orderId: number,
  token: string
): Promise<{ acked: number }> {
  return authorizedRequest(`/api/kitchen/orders/${orderId}/ack`, token, { method: 'POST', body: {} });
}

export type KitchenSentState = {
  items: { orderItemId: number; sentQty: number; readyQty: number }[];
  readyGuestIds: number[];
};

export async function fetchKitchenSent(orderId: number, token: string): Promise<KitchenSentState> {
  return authorizedRequest(`/api/kitchen/orders/${orderId}`, token);
}

export async function sendGuestToKitchen(
  orderId: number,
  guestId: number,
  staffToken: string,
  deviceToken: string,
  itemIds: number[]
): Promise<{ ticket: { id: number; itemCount: number }; items: { orderItemId: number; sentQty: number }[] }> {
  const response = await fetch(
    `${API_BASE_URL}/api/orders/${orderId}/guests/${guestId}/kitchen`,
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${staffToken}`,
        'X-Device-Token': deviceToken,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ itemIds }),
    }
  );
  const data = await parseJsonResponse(response);
  if (!response.ok) {
    const body = data as ApiErrorBody;
    throw new ApiRequestError(body.error || 'Не удалось отправить на кухню', {
      status: response.status,
      code: body.code,
    });
  }
  return data as {
    ticket: { id: number; itemCount: number };
    items: { orderItemId: number; sentQty: number }[];
  };
}