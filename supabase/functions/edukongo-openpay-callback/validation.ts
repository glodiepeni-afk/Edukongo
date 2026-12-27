export function isValidTimestamp(timestamp: string, nowSeconds = Date.now() / 1000): boolean {
  if (!/^\d+$/.test(timestamp)) return false;
  const seconds = Number(timestamp);
  return Number.isSafeInteger(seconds) && Math.abs(nowSeconds - seconds) <= 300;
}

export function parseXafAmount(value: unknown): number | null {
  if (typeof value !== "string" && typeof value !== "number") return null;
  if (typeof value === "string" && value.trim() === "") return null;
  const amount = Number(value);
  return Number.isSafeInteger(amount) && amount > 0 ? amount : null;
}

export function isVerifiedPayment(value: unknown): value is {
  reference: string;
  type: "payment";
  currency: "XAF";
  provider: "MTN" | "AIRTEL";
  status: "pending" | "success" | "failed" | "cancelled";
  amount: string | number;
} {
  if (!value || typeof value !== "object") return false;
  const payment = value as Record<string, unknown>;
  return typeof payment.reference === "string" && payment.reference.length > 0 &&
    payment.type === "payment" && payment.currency === "XAF" &&
    (payment.provider === "MTN" || payment.provider === "AIRTEL") &&
    (payment.status === "pending" || payment.status === "success" ||
      payment.status === "failed" || payment.status === "cancelled") &&
    parseXafAmount(payment.amount) !== null;
}
