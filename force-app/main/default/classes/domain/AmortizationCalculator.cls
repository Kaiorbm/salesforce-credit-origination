/**
 * @description Pure, side-effect-free amortization math (no SOQL/DML), so it
 * is reused by triggers, services, Flow actions and the LWC controller and is
 * trivially testable. The `amortization` LWC module implements the same
 * algorithm in JavaScript; both test suites assert the same reference values.
 *
 * - PRICE (French system): fixed installment
 *   PMT = P * i * (1+i)^n / ((1+i)^n - 1)
 * - SAC (constant amortization): principal P/n every month, interest on the
 *   outstanding balance, so installments decrease.
 *
 * Rounding: every money value is rounded HALF_UP to cents; the last row
 * absorbs the residual so the balance closes at exactly zero.
 * @group Domain
 */
public inherited sharing class AmortizationCalculator {
  public static final String METHOD_PRICE = 'PRICE';
  public static final String METHOD_SAC = 'SAC';
  private static final Integer CALC_SCALE = 10;

  /** @description One installment of the schedule. */
  public class Row {
    @AuraEnabled
    public Integer installmentNumber;
    @AuraEnabled
    public Decimal payment;
    @AuraEnabled
    public Decimal principal;
    @AuraEnabled
    public Decimal interest;
    @AuraEnabled
    public Decimal balance;
  }

  /** @description Full schedule with totals. */
  public class Schedule {
    @AuraEnabled
    public List<Row> rows = new List<Row>();
    @AuraEnabled
    public Decimal totalPaid = 0;
    @AuraEnabled
    public Decimal totalInterest = 0;

    /** @description First installment amount. @return Amount. */
    public Decimal firstPayment() {
      return rows.isEmpty() ? 0 : rows[0].payment;
    }
  }

  /**
   * @description Builds an amortization schedule.
   * @param principal          Amount financed (> 0).
   * @param termMonths         Number of installments (> 0).
   * @param monthlyRatePercent Monthly rate in percent, e.g. 1.99 (>= 0).
   * @param method             PRICE or SAC.
   * @return Schedule.
   * @throws AmortizationCalculator.CalculationException on invalid input.
   */
  public static Schedule calculate(
    Decimal principal,
    Integer termMonths,
    Decimal monthlyRatePercent,
    String method
  ) {
    validate(principal, termMonths, monthlyRatePercent, method);
    Decimal rate = monthlyRatePercent.divide(
      100,
      CALC_SCALE,
      RoundingMode.HALF_UP
    );
    return method == METHOD_SAC
      ? sac(principal, termMonths, rate)
      : price(principal, termMonths, rate);
  }

  /**
   * @description Fixed PRICE installment, used for quick affordability checks.
   * @param principal          Amount financed.
   * @param termMonths         Number of installments.
   * @param monthlyRatePercent Monthly rate in percent.
   * @return Installment amount rounded to cents.
   */
  public static Decimal pricePayment(
    Decimal principal,
    Integer termMonths,
    Decimal monthlyRatePercent
  ) {
    validate(principal, termMonths, monthlyRatePercent, METHOD_PRICE);
    Decimal rate = monthlyRatePercent.divide(
      100,
      CALC_SCALE,
      RoundingMode.HALF_UP
    );
    return money(rawPricePayment(principal, termMonths, rate));
  }

  private static Schedule price(
    Decimal principal,
    Integer termMonths,
    Decimal rate
  ) {
    Decimal payment = money(rawPricePayment(principal, termMonths, rate));
    Schedule schedule = new Schedule();
    Decimal balance = principal;
    for (Integer n = 1; n <= termMonths; n++) {
      Decimal interest = money(balance * rate);
      Decimal amortization = n == termMonths ? balance : payment - interest;
      addRow(schedule, n, amortization, interest, balance - amortization);
      balance -= amortization;
    }
    return schedule;
  }

  private static Schedule sac(
    Decimal principal,
    Integer termMonths,
    Decimal rate
  ) {
    Decimal amortization = money(
      principal.divide(termMonths, CALC_SCALE, RoundingMode.HALF_UP)
    );
    Schedule schedule = new Schedule();
    Decimal balance = principal;
    for (Integer n = 1; n <= termMonths; n++) {
      Decimal interest = money(balance * rate);
      Decimal thisAmortization = n == termMonths ? balance : amortization;
      addRow(
        schedule,
        n,
        thisAmortization,
        interest,
        balance - thisAmortization
      );
      balance -= thisAmortization;
    }
    return schedule;
  }

  private static Decimal rawPricePayment(
    Decimal principal,
    Integer termMonths,
    Decimal rate
  ) {
    if (rate == 0) {
      return principal.divide(termMonths, CALC_SCALE, RoundingMode.HALF_UP);
    }
    Decimal factor = (1 + rate).pow(termMonths);
    return (principal *
      rate *
      factor)
      .divide(factor - 1, CALC_SCALE, RoundingMode.HALF_UP);
  }

  private static void addRow(
    Schedule schedule,
    Integer n,
    Decimal principalPart,
    Decimal interest,
    Decimal balance
  ) {
    Row row = new Row();
    row.installmentNumber = n;
    row.principal = money(principalPart);
    row.interest = interest;
    row.payment = money(principalPart + interest);
    row.balance = money(balance);
    schedule.rows.add(row);
    schedule.totalPaid += row.payment;
    schedule.totalInterest += row.interest;
  }

  private static Decimal money(Decimal value) {
    return value.setScale(2, RoundingMode.HALF_UP);
  }

  private static void validate(
    Decimal principal,
    Integer termMonths,
    Decimal rate,
    String method
  ) {
    if (principal == null || principal <= 0) {
      throw new CalculationException('Principal must be greater than zero.');
    }
    if (termMonths == null || termMonths <= 0) {
      throw new CalculationException('Term must be greater than zero.');
    }
    if (rate == null || rate < 0) {
      throw new CalculationException('Interest rate cannot be negative.');
    }
    if (method != METHOD_PRICE && method != METHOD_SAC) {
      throw new CalculationException('Unknown amortization method: ' + method);
    }
  }

  /** @description Invalid calculation input. */
  public class CalculationException extends Exception {
  }
}
