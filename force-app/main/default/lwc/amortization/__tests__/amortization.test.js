import {
  calculateSchedule,
  validate,
  METHOD_PRICE,
  METHOD_SAC
} from "c/amortization";

// Same reference values as AmortizationCalculatorTest.cls
describe("c-amortization", () => {
  it("computes a PRICE schedule with fixed installments", () => {
    const schedule = calculateSchedule(10000, 12, 2, METHOD_PRICE);
    expect(schedule.rows).toHaveLength(12);
    expect(schedule.rows[0].payment).toBe(945.6);
    expect(schedule.rows[11].payment).toBe(945.55);
    expect(schedule.rows[11].balance).toBe(0);
    expect(schedule.totalPaid).toBe(11347.15);
    expect(schedule.totalInterest).toBe(1347.15);
  });

  it("computes a SAC schedule with decreasing installments", () => {
    const schedule = calculateSchedule(10000, 12, 2, METHOD_SAC);
    expect(schedule.rows[0].payment).toBe(1033.33);
    expect(schedule.rows[11].payment).toBe(850.04);
    expect(schedule.totalPaid).toBe(11300);
    expect(schedule.totalInterest).toBe(1300);
    expect(schedule.rows[0].payment).toBeGreaterThan(schedule.rows[1].payment);
  });

  it("splits principal evenly when the rate is zero", () => {
    const schedule = calculateSchedule(1200, 12, 0, METHOD_PRICE);
    expect(schedule.rows.every((row) => row.payment === 100)).toBe(true);
    expect(schedule.totalInterest).toBe(0);
  });

  it("rejects invalid input with all messages", () => {
    expect(validate(0, 1.5, -1, "GERMAN")).toHaveLength(4);
    expect(() => calculateSchedule(-1, 12, 1, METHOD_PRICE)).toThrow(
      "Principal must be greater than zero."
    );
  });
});
