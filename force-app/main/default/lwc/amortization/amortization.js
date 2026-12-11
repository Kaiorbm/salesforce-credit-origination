/**
 * Pure amortization math shared by LWC components.
 * Mirrors the Apex class AmortizationCalculator; both test suites assert the
 * same reference values so client-side simulation and server-side installment
 * generation never disagree.
 *
 * Money is handled in integer cents to avoid floating point drift.
 */

export const METHOD_PRICE = "PRICE";
export const METHOD_SAC = "SAC";

const toCents = (value) => Math.round(value * 100);
const fromCents = (cents) => cents / 100;

/**
 * Validates calculation input.
 * @param {number} principal
 * @param {number} termMonths
 * @param {number} monthlyRatePercent
 * @param {string} method
 * @returns {string[]} error messages (empty when valid)
 */
export function validate(principal, termMonths, monthlyRatePercent, method) {
  const errors = [];
  if (!(principal > 0)) {
    errors.push("Principal must be greater than zero.");
  }
  if (!Number.isInteger(termMonths) || termMonths <= 0) {
    errors.push("Term must be a whole number of months greater than zero.");
  }
  if (!(monthlyRatePercent >= 0)) {
    errors.push("Interest rate cannot be negative.");
  }
  if (method !== METHOD_PRICE && method !== METHOD_SAC) {
    errors.push(`Unknown amortization method: ${method}`);
  }
  return errors;
}

/**
 * Builds an amortization schedule.
 * @param {number} principal amount financed
 * @param {number} termMonths number of monthly installments
 * @param {number} monthlyRatePercent monthly rate in percent (1.99 = 1.99%)
 * @param {string} method PRICE or SAC
 * @returns {{rows: Array<{installmentNumber:number,payment:number,principal:number,interest:number,balance:number}>, totalPaid:number, totalInterest:number}}
 */
export function calculateSchedule(
  principal,
  termMonths,
  monthlyRatePercent,
  method
) {
  const errors = validate(principal, termMonths, monthlyRatePercent, method);
  if (errors.length) {
    throw new Error(errors.join(" "));
  }
  const rate = monthlyRatePercent / 100;
  let balance = toCents(principal);
  const fixedPayment =
    method === METHOD_PRICE
      ? toCents(pricePaymentRaw(principal, termMonths, rate))
      : 0;
  const sacAmortization = toCents(principal / termMonths);

  const rows = [];
  let totalPaid = 0;
  let totalInterest = 0;
  for (let n = 1; n <= termMonths; n++) {
    const interest = Math.round(balance * rate);
    let amortization;
    if (n === termMonths) {
      amortization = balance;
    } else if (method === METHOD_PRICE) {
      amortization = fixedPayment - interest;
    } else {
      amortization = sacAmortization;
    }
    balance -= amortization;
    const payment = amortization + interest;
    totalPaid += payment;
    totalInterest += interest;
    rows.push({
      installmentNumber: n,
      payment: fromCents(payment),
      principal: fromCents(amortization),
      interest: fromCents(interest),
      balance: fromCents(balance)
    });
  }
  return {
    rows,
    totalPaid: fromCents(totalPaid),
    totalInterest: fromCents(totalInterest)
  };
}

function pricePaymentRaw(principal, termMonths, rate) {
  if (rate === 0) {
    return principal / termMonths;
  }
  const factor = Math.pow(1 + rate, termMonths);
  return (principal * rate * factor) / (factor - 1);
}
