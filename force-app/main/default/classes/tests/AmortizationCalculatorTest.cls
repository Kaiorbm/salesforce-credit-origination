/**
 * @description Reference values shared with the LWC `amortization` Jest tests.
 */
@IsTest
private class AmortizationCalculatorTest {
  @IsTest
  static void priceScheduleMatchesReference() {
    AmortizationCalculator.Schedule schedule = AmortizationCalculator.calculate(
      10000,
      12,
      2,
      'PRICE'
    );
    Assert.areEqual(12, schedule.rows.size(), 'One row per month');
    Assert.areEqual(945.60, schedule.firstPayment(), 'PMT');
    Assert.areEqual(
      945.55,
      schedule.rows[11].payment,
      'Last row absorbs rounding'
    );
    Assert.areEqual(0, schedule.rows[11].balance, 'Balance closes at zero');
    Assert.areEqual(11347.15, schedule.totalPaid, 'Total paid');
    Assert.areEqual(1347.15, schedule.totalInterest, 'Total interest');
  }

  @IsTest
  static void sacScheduleMatchesReference() {
    AmortizationCalculator.Schedule schedule = AmortizationCalculator.calculate(
      10000,
      12,
      2,
      'SAC'
    );
    Assert.areEqual(1033.33, schedule.rows[0].payment, 'First SAC installment');
    Assert.areEqual(850.04, schedule.rows[11].payment, 'Last SAC installment');
    Assert.areEqual(11300.00, schedule.totalPaid, 'Total paid');
    Assert.areEqual(1300.00, schedule.totalInterest, 'Total interest');
    Assert.isTrue(
      schedule.rows[0].payment > schedule.rows[1].payment,
      'SAC installments decrease'
    );
  }

  @IsTest
  static void zeroRateSplitsPrincipalEvenly() {
    Assert.areEqual(
      100,
      AmortizationCalculator.pricePayment(1200, 12, 0),
      'No interest'
    );
  }

  @IsTest
  static void rejectsInvalidInput() {
    List<List<Object>> invalidInputs = new List<List<Object>>{
      new List<Object>{ 0.0, 12, 1.0, 'PRICE' },
      new List<Object>{ 1000.0, 0, 1.0, 'PRICE' },
      new List<Object>{ 1000.0, 12, -1.0, 'PRICE' },
      new List<Object>{ 1000.0, 12, 1.0, 'GERMAN' }
    };
    for (List<Object> input : invalidInputs) {
      try {
        AmortizationCalculator.calculate(
          (Decimal) input[0],
          (Integer) input[1],
          (Decimal) input[2],
          (String) input[3]
        );
        Assert.fail('Expected CalculationException for ' + input);
      } catch (AmortizationCalculator.CalculationException e) {
        Assert.isNotNull(e.getMessage(), 'Has a message');
      }
    }
  }
}
