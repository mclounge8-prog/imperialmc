/** Касса уже открыта другим планшетом. Задание надо вернуть в очередь, а не в ошибку. */
export function isFiscalPortBusy(message: string): boolean {
  const text = message.toLowerCase();
  return text.includes('порт занят') || text.includes('port is busy') || text.includes('port busy');
}
